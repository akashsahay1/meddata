<?php

namespace Tests\Feature;

use App\Filament\Resources\Entitlements\Pages\EditEntitlement;
use App\Models\Entitlement;
use App\Models\User;
use App\Services\EntitlementService;
use App\Services\GooglePlayVerifier;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Factory;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * Google Play Billing: the server checks every purchase with Google (faked
 * here, with a real RSA key so the service-account JWT is really signed).
 */
class GooglePlayBillingTest extends TestCase
{
    use RefreshDatabase;

    private const PKG = 'com.medikabiz.app';

    private const API = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.medikabiz.app/';

    private string $keyFile;

    private string $publicKey;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
        Carbon::setTestNow('2026-11-13 10:00:00');
        Cache::flush();

        // A throwaway RSA key made only for these tests; it unlocks nothing.
        $private = file_get_contents(base_path('tests/Fixtures/google-play-test-key.pem'));
        $this->publicKey = openssl_pkey_get_details(openssl_pkey_get_private($private))['key'];
        $this->keyFile = tempnam(sys_get_temp_dir(), 'play');
        file_put_contents($this->keyFile, json_encode([
            'type' => 'service_account',
            'client_email' => 'billing@medikabiz.iam.gserviceaccount.com',
            'private_key' => $private,
            'token_uri' => 'https://oauth2.googleapis.com/token',
        ]));
        config([
            'services.google_play.credentials' => $this->keyFile,
            'services.google_play.package_name' => self::PKG,
            'services.google_play.rtdn_token' => 'rtdn-secret',
        ]);

        $this->user = User::factory()->create(['is_admin' => false]);
        app(EntitlementService::class)->ensureTrial($this->user);
    }

    protected function tearDown(): void
    {
        @unlink($this->keyFile);
        Carbon::setTestNow();
        parent::tearDown();
    }

    /** Google answers: the token endpoint, then $responses by URL. */
    private function google(array $responses): void
    {
        Http::swap(new Factory);
        Http::fake($responses + [
            'oauth2.googleapis.com/token' => Http::response(['access_token' => 'ya29.test', 'expires_in' => 3599]),
            '*:acknowledge' => Http::response([], 200),
        ]);
    }

    private function subscription(string $state, string $expiry, array $extra = []): array
    {
        return $extra + [
            'subscriptionState' => $state,
            'acknowledgementState' => 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
            'lineItems' => [['productId' => 'premium_monthly', 'expiryTime' => $expiry]],
            'externalAccountIdentifiers' => ['obfuscatedExternalAccountId' => GooglePlayVerifier::accountId($this->user->id)],
        ];
    }

    private function verify(string $product = 'premium_monthly', string $token = 'tok-1')
    {
        return $this->withToken($this->user->issueToken('t'))->postJson('/api/v1/purchase/verify', [
            'product_id' => $product,
            'purchase_token' => $token,
            'device_id' => 'phone',
        ]);
    }

    private function paid(): bool
    {
        $ent = Entitlement::where('user_id', $this->user->id)->first();
        $ent->refreshStatus();

        return $ent->isActivePaid();
    }

    public function test_a_subscription_google_confirms_unlocks_the_plan_until_its_expiry(): void
    {
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response(
            $this->subscription('SUBSCRIPTION_STATE_ACTIVE', '2026-12-13T10:00:00Z', ['acknowledgementState' => 'ACKNOWLEDGEMENT_STATE_PENDING'])
        )]);

        $this->verify()->assertOk()
            ->assertJsonPath('premium', true)
            ->assertJsonPath('source', 'google_play')
            ->assertJsonPath('product_id', 'premium_monthly')
            ->assertJsonPath('expiry_time', fn (string $t) => Carbon::parse($t)->equalTo(Carbon::parse('2026-12-13T10:00:00Z')));
        // Stored as the same moment, not 5:30 off (the app runs in IST).
        $this->assertTrue(Entitlement::where('user_id', $this->user->id)->first()->expiry_time->equalTo(Carbon::parse('2026-12-13T10:00:00Z')));

        $this->assertTrue($this->paid());
        // Signed in as the service account with an RS256 JWT for the Play scope.
        Http::assertSent(function (Request $r): bool {
            if ($r->url() !== 'https://oauth2.googleapis.com/token') {
                return false;
            }
            [$h, $c, $sig] = explode('.', $r['assertion']);
            $claims = json_decode(base64_decode(strtr($c, '-_', '+/')), true);
            $ok = openssl_verify("$h.$c", base64_decode(strtr($sig, '-_', '+/')), $this->publicKey, OPENSSL_ALGO_SHA256);

            return $ok === 1 && $claims['scope'] === 'https://www.googleapis.com/auth/androidpublisher'
                && $claims['iss'] === 'billing@medikabiz.iam.gserviceaccount.com';
        });
        Http::assertSent(fn (Request $r) => $r->hasHeader('Authorization', 'Bearer ya29.test')
            && $r->url() === self::API.'purchases/subscriptions/premium_monthly/tokens/tok-1:acknowledge');
    }

    public function test_another_accounts_purchase_unlocks_nothing(): void
    {
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response(
            $this->subscription('SUBSCRIPTION_STATE_ACTIVE', '2026-12-13T10:00:00Z', [
                'externalAccountIdentifiers' => ['obfuscatedExternalAccountId' => GooglePlayVerifier::accountId(999)],
            ])
        )]);

        $this->verify()->assertForbidden()->assertJsonPath('status', 'other_account');
        $this->assertFalse($this->paid());
    }

    public function test_a_token_for_another_product_or_one_google_does_not_know_is_refused(): void
    {
        $this->google([
            self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response($this->subscription('SUBSCRIPTION_STATE_ACTIVE', '2026-12-13T10:00:00Z')),
            self::API.'purchases/subscriptionsv2/tokens/made-up' => Http::response(['error' => ['code' => 400]], 400),
        ]);

        // tok-1 is a monthly plan, sent as the yearly one.
        $this->verify('premium_yearly')->assertStatus(422)->assertJsonPath('status', 'invalid');
        $this->verify('premium_monthly', 'made-up')->assertStatus(422);
        $this->verify('no_such_plan')->assertStatus(422)->assertJsonPath('status', 'unknown_product');
        $this->assertFalse($this->paid());
    }

    public function test_a_pending_payment_waits_and_an_expired_one_gives_nothing(): void
    {
        $this->google([
            self::API.'purchases/subscriptionsv2/tokens/pending' => Http::response($this->subscription('SUBSCRIPTION_STATE_PENDING', '2026-12-13T10:00:00Z')),
            self::API.'purchases/subscriptionsv2/tokens/old' => Http::response($this->subscription('SUBSCRIPTION_STATE_EXPIRED', '2026-10-01T10:00:00Z')),
            self::API.'purchases/subscriptionsv2/tokens/held' => Http::response($this->subscription('SUBSCRIPTION_STATE_ON_HOLD', '2026-12-13T10:00:00Z')),
        ]);

        $this->verify('premium_monthly', 'pending')->assertStatus(202)->assertJsonPath('status', 'pending');
        $this->assertFalse($this->paid());
        $this->verify('premium_monthly', 'old')->assertOk()->assertJsonPath('premium', true); // still in the trial
        $this->assertFalse($this->paid());
        $this->verify('premium_monthly', 'held')->assertOk();
        $this->assertFalse($this->paid());
    }

    public function test_a_cancelled_subscription_keeps_access_until_it_runs_out(): void
    {
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response(
            $this->subscription('SUBSCRIPTION_STATE_CANCELED', '2026-11-20T10:00:00Z')
        )]);

        $this->verify()->assertOk();
        $this->assertTrue($this->paid());
        Carbon::setTestNow('2026-11-21 10:00:00');
        $this->assertFalse($this->paid());
    }

    public function test_the_lifetime_plan_is_a_one_time_product_with_no_expiry(): void
    {
        $this->google([self::API.'purchases/products/premium_lifetime/tokens/life' => Http::response([
            'purchaseState' => 0,
            'acknowledgementState' => 0,
            'obfuscatedExternalAccountId' => GooglePlayVerifier::accountId($this->user->id),
        ])]);

        $this->verify('premium_lifetime', 'life')->assertOk()->assertJsonPath('expiry_time', null);
        Carbon::setTestNow('2036-01-01 00:00:00');
        $this->assertTrue($this->paid());
        Http::assertSent(fn (Request $r) => str_ends_with($r->url(), 'purchases/products/premium_lifetime/tokens/life:acknowledge'));
    }

    public function test_google_unreachable_is_a_502_and_unlocks_nothing(): void
    {
        $this->google([self::API.'*' => Http::response([], 500)]);

        $this->verify()->assertStatus(502)->assertJsonPath('status', 'store_unreachable');
        $this->assertFalse($this->paid());
    }

    public function test_without_credentials_nothing_is_verified(): void
    {
        config(['services.google_play.credentials' => null]);
        Http::fake();

        $this->verify()->assertStatus(422);
        $this->assertFalse($this->paid());
        Http::assertNothingSent();
    }

    private function rtdn(array $notification, string $token = 'rtdn-secret')
    {
        return $this->postJson('/api/v1/rtdn?token='.$token, [
            'message' => ['data' => base64_encode(json_encode(['packageName' => self::PKG] + $notification)), 'messageId' => '1'],
            'subscription' => 'projects/x/subscriptions/play',
        ]);
    }

    private function subscribed(string $token = 'tok-1', string $expiry = '2026-12-13T10:00:00Z'): void
    {
        $this->google([self::API.'purchases/subscriptionsv2/tokens/'.$token => Http::response($this->subscription('SUBSCRIPTION_STATE_ACTIVE', $expiry))]);
        $this->verify('premium_monthly', $token)->assertOk();
    }

    public function test_notifications_need_the_secret(): void
    {
        $note = ['subscriptionNotification' => ['notificationType' => 2, 'purchaseToken' => 'tok-1', 'subscriptionId' => 'premium_monthly']];
        $this->rtdn($note, 'wrong')->assertForbidden();
        config(['services.google_play.rtdn_token' => '']);
        $this->rtdn($note, '')->assertForbidden();
    }

    public function test_a_renewal_notification_moves_the_expiry_from_google_not_the_message(): void
    {
        $this->subscribed();
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response($this->subscription('SUBSCRIPTION_STATE_ACTIVE', '2027-01-13T10:00:00Z'))]);

        $this->rtdn(['subscriptionNotification' => ['notificationType' => 2, 'purchaseToken' => 'tok-1', 'subscriptionId' => 'premium_monthly']])->assertOk();

        $this->assertTrue(Entitlement::where('user_id', $this->user->id)->first()->expiry_time->equalTo(Carbon::parse('2027-01-13T10:00:00Z')));
    }

    public function test_an_expired_or_revoked_subscription_ends_the_plan(): void
    {
        $this->subscribed();
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response($this->subscription('SUBSCRIPTION_STATE_EXPIRED', '2026-12-13T10:00:00Z'))]);

        $this->rtdn(['subscriptionNotification' => ['notificationType' => 12, 'purchaseToken' => 'tok-1', 'subscriptionId' => 'premium_monthly']])->assertOk();

        $this->assertFalse($this->paid());
    }

    // A shop whose Play plan lapsed and then paid on the PC by Razorpay: a
    // later Google notice for the old Play token (expired, refunded) must
    // not end the plan they paid for.
    public function test_a_notice_for_an_old_play_plan_leaves_a_razorpay_plan_alone(): void
    {
        $this->subscribed();
        Entitlement::where('user_id', $this->user->id)->update(['source' => 'razorpay', 'expiry_time' => now()->addYear()]);
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-1' => Http::response($this->subscription('SUBSCRIPTION_STATE_EXPIRED', '2026-12-13T10:00:00Z'))]);

        $this->rtdn(['subscriptionNotification' => ['notificationType' => 13, 'purchaseToken' => 'tok-1', 'subscriptionId' => 'premium_monthly']])->assertOk();
        $this->rtdn(['voidedPurchaseNotification' => ['purchaseToken' => 'tok-1', 'orderId' => 'GPA.2', 'productType' => 1]])->assertOk();

        $this->assertTrue($this->paid());
        $this->assertTrue(Entitlement::where('user_id', $this->user->id)->first()->expiry_time->isAfter(now()->addMonths(11)));
    }

    public function test_a_refund_ends_even_a_lifetime_plan(): void
    {
        $this->google([self::API.'purchases/products/premium_lifetime/tokens/life' => Http::response([
            'purchaseState' => 0, 'acknowledgementState' => 1,
            'obfuscatedExternalAccountId' => GooglePlayVerifier::accountId($this->user->id),
        ])]);
        $this->verify('premium_lifetime', 'life')->assertOk();
        $this->assertTrue($this->paid());

        $this->rtdn(['voidedPurchaseNotification' => ['purchaseToken' => 'life', 'orderId' => 'GPA.1', 'productType' => 2]])->assertOk();

        $this->assertFalse($this->paid());
    }

    public function test_an_upgrade_carries_the_plan_over_to_the_new_token(): void
    {
        $this->subscribed('tok-1');
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-2' => Http::response($this->subscription(
            'SUBSCRIPTION_STATE_ACTIVE', '2027-11-13T10:00:00Z', [
                'linkedPurchaseToken' => 'tok-1',
                'lineItems' => [['productId' => 'premium_yearly', 'expiryTime' => '2027-11-13T10:00:00Z']],
            ]))]);

        $this->rtdn(['subscriptionNotification' => ['notificationType' => 4, 'purchaseToken' => 'tok-2', 'subscriptionId' => 'premium_yearly']])->assertOk();

        $ent = Entitlement::where('user_id', $this->user->id)->first();
        $this->assertSame('tok-2', $ent->purchase_token);
        $this->assertSame('premium_yearly', $ent->product_id);
        $this->assertTrue($this->paid());
    }

    public function test_buying_lifetime_stops_the_running_subscription_so_nobody_pays_twice(): void
    {
        $this->subscribed('tok-1');
        $this->google([
            self::API.'purchases/products/premium_lifetime/tokens/life' => Http::response([
                'purchaseState' => 0, 'acknowledgementState' => 1,
                'obfuscatedExternalAccountId' => GooglePlayVerifier::accountId($this->user->id),
            ]),
            '*:cancel' => Http::response([], 200),
        ]);

        $this->verify('premium_lifetime', 'life')->assertOk()->assertJsonPath('product_id', 'premium_lifetime');
        Http::assertSent(fn (Request $r) => $r->url() === self::API.'purchases/subscriptions/premium_monthly/tokens/tok-1:cancel');
    }

    public function test_a_plan_change_google_already_made_cancels_nothing(): void
    {
        $this->subscribed('tok-1');
        $this->google([self::API.'purchases/subscriptionsv2/tokens/tok-2' => Http::response($this->subscription(
            'SUBSCRIPTION_STATE_ACTIVE', '2027-11-13T10:00:00Z', [
                'linkedPurchaseToken' => 'tok-1',
                'lineItems' => [['productId' => 'premium_yearly', 'expiryTime' => '2027-11-13T10:00:00Z']],
            ]))]);

        $this->verify('premium_yearly', 'tok-2')->assertOk()->assertJsonPath('product_id', 'premium_yearly');
        Http::assertNotSent(fn (Request $r) => str_ends_with($r->url(), ':cancel'));
    }

    public function test_the_admin_stops_a_play_renewal(): void
    {
        $this->subscribed('tok-1');
        $this->google(['*:cancel' => Http::response([], 200)]);
        $this->actingAs(User::where('is_admin', true)->firstOrFail());
        $ent = Entitlement::where('user_id', $this->user->id)->first();

        Livewire::test(EditEntitlement::class, ['record' => $ent->getRouteKey()])
            ->callAction('cancelPlayRenewal')->assertHasNoActionErrors();

        Http::assertSent(fn (Request $r) => $r->url() === self::API.'purchases/subscriptions/premium_monthly/tokens/tok-1:cancel');
        // The paid days stay; only the renewal stops.
        $this->assertTrue($this->paid());
    }

    public function test_google_down_during_a_notification_asks_pub_sub_to_retry(): void
    {
        $this->subscribed();
        $this->google([self::API.'*' => Http::response([], 503)]);

        $this->rtdn(['subscriptionNotification' => ['notificationType' => 2, 'purchaseToken' => 'tok-1', 'subscriptionId' => 'premium_monthly']])
            ->assertStatus(503);
        $this->assertTrue($this->paid());
    }
}
