<?php

namespace Tests\Feature;

use App\Models\AppSetting;
use App\Models\Entitlement;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class SubscriptionApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }


    private function authHeaders(?User $user = null): array
    {
        $user ??= User::factory()->create(['is_admin' => false]);

        return ['Authorization' => 'Bearer '.$user->issueToken('test')];
    }

    public function test_config_returns_trial_days_and_the_play_plans(): void
    {
        $this->getJson('/api/v1/config')
            ->assertOk()
            ->assertJsonPath('trial_days', 7)
            ->assertJsonMissingPath('razorpay_key_id')
            ->assertJsonStructure(['plans' => [['id', 'product_id', 'price']]]);
    }

    public function test_razorpay_and_coupon_endpoints_are_gone(): void
    {
        $headers = $this->authHeaders();
        foreach (['coupon/validate', 'order/create', 'payment/verify', 'payment/return', 'pay/complete'] as $path) {
            $this->postJson('/api/v1/'.$path, [], $headers)->assertNotFound();
        }
        $this->get('/api/v1/pay/order_123')->assertNotFound();
    }

    public function test_config_normalises_support_whatsapp_number(): void
    {
        $this->getJson('/api/v1/config')->assertJsonPath('support_whatsapp', '');

        foreach (['+91 98765 43210', '09876543210', '9876543210', '919876543210'] as $raw) {
            AppSetting::put('support_whatsapp', $raw);
            $this->getJson('/api/v1/config')->assertJsonPath('support_whatsapp', '919876543210');
        }
    }




    public function test_trial_register_sets_seven_day_window(): void
    {
        $headers = $this->authHeaders();

        $res = $this->postJson('/api/v1/device/trial', ['device_id' => 'dev-trial'], $headers)
            ->assertOk()
            ->assertJsonPath('is_trial_active', true)
            ->assertJsonPath('days_left', 7);

        $ent = Entitlement::where('device_id', 'dev-trial')->firstOrFail();
        $this->assertNotNull($ent->trial_started_at);
        $this->assertNotNull($ent->trial_ends_at);
        $this->assertSame('trial', $ent->source);
        $this->assertEqualsWithDelta(7, $ent->trial_started_at->diffInDays($ent->trial_ends_at), 0.01);
    }

    public function test_trial_register_is_idempotent(): void
    {
        $user = User::factory()->create(['is_admin' => false]);
        $headers = $this->authHeaders($user);

        $first = $this->postJson('/api/v1/device/trial', ['device_id' => 'dev-idem'], $headers)->json('trial_ends_at');
        $second = $this->postJson('/api/v1/device/trial', ['device_id' => 'dev-idem'], $headers)->json('trial_ends_at');
        $this->assertSame($first, $second);
        $this->assertSame(1, Entitlement::where('user_id', $user->id)->count());
    }

    public function test_entitlement_shows_premium_during_trial(): void
    {
        $headers = $this->authHeaders();
        $this->postJson('/api/v1/device/trial', ['device_id' => 'dev-ent'], $headers);

        $this->getJson('/api/v1/entitlement?device_id=dev-ent', $headers)
            ->assertOk()
            ->assertJsonPath('premium', true)
            ->assertJsonPath('source', 'trial')
            ->assertJsonPath('status', 'active');
    }









    public function test_a_plan_given_in_the_admin_panel_counts_as_paid(): void
    {
        $user = User::factory()->create(['is_admin' => false]);
        $headers = $this->authHeaders($user);
        $this->postJson('/api/v1/device/trial', ['device_id' => 'phone'], $headers)->assertOk();

        // The admin sets an expiry on the user's (trial) entitlement.
        Entitlement::where('user_id', $user->id)->firstOrFail()
            ->forceFill(['expiry_time' => now()->addMonth(), 'status' => 'active', 'is_premium' => true])->save();

        $this->getJson('/api/v1/entitlement', $headers)
            ->assertOk()
            ->assertJsonPath('premium', true)
            ->assertJsonPath('source', 'manual');
    }
}
