<?php

namespace Tests\Feature;

use App\Models\Entitlement;
use App\Models\Plan;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * Buying a plan while one is still running (renewing early, or moving from
 * Monthly to Yearly) adds the new period after the current one ends, so the
 * days already paid for are not lost.
 */
class RenewalKeepsPaidDaysTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
        $this->user = User::factory()->create(['is_admin' => false]);
        config(['services.razorpay.key_id' => 'rzp_live_x', 'services.razorpay.key_secret' => 'sekret']);
        Http::fake(['api.razorpay.com/*' => Http::sequence()
            ->push(['id' => 'order_A', 'amount' => 9900, 'currency' => 'INR'])
            ->push(['id' => 'order_B', 'amount' => 99900, 'currency' => 'INR'])
            ->push(['id' => 'order_C', 'amount' => 9900, 'currency' => 'INR'])]);
    }

    private function buy(string $productId, string $paymentId): void
    {
        $token = $this->user->issueToken('t');
        $plan = Plan::where('product_id', $productId)->firstOrFail();
        $order = $this->withToken($token)
            ->postJson('/api/v1/order/create', ['plan_id' => $plan->id])
            ->assertOk()->json('order_id');
        $this->withToken($token)->postJson('/api/v1/payment/verify', [
            'razorpay_order_id' => $order,
            'razorpay_payment_id' => $paymentId,
            'razorpay_signature' => hash_hmac('sha256', $order.'|'.$paymentId, 'sekret'),
        ])->assertOk()->assertJsonPath('premium', true);
    }

    private function entitlement(): Entitlement
    {
        return Entitlement::where('user_id', $this->user->id)->firstOrFail();
    }

    public function test_upgrading_mid_month_keeps_the_unused_days(): void
    {
        $this->buy('premium_monthly', 'pay_1');
        $monthEnds = $this->entitlement()->expiry_time->copy();

        $this->travel(10)->days();
        $this->buy('premium_yearly', 'pay_2');

        $ent = $this->entitlement();
        $this->assertSame($monthEnds->copy()->addYear()->toIso8601String(), $ent->expiry_time->toIso8601String());
        $this->assertSame('premium_yearly', $ent->product_id);
    }

    public function test_buying_after_the_plan_ended_starts_from_today(): void
    {
        $this->buy('premium_monthly', 'pay_1');

        $this->travel(40)->days();
        $this->buy('premium_monthly', 'pay_3');

        $this->assertSame(now()->addMonth()->toIso8601String(), $this->entitlement()->expiry_time->toIso8601String());
    }
}
