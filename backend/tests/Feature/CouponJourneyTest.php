<?php

namespace Tests\Feature;

use App\Filament\Resources\Coupons\Pages\CreateCoupon;
use App\Models\Coupon;
use App\Models\Payment;
use App\Models\Plan;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Livewire;
use Tests\TestCase;

/**
 * One coupon from the admin panel to a paid plan in the Windows/Mac app:
 * applied, price lowered, use counted; then used up, wrong plan, expired.
 */
class CouponJourneyTest extends TestCase
{
    use RefreshDatabase;

    private function as(User $user): array
    {
        return ['Authorization' => 'Bearer '.$user->issueToken('app')];
    }

    public function test_a_coupon_made_in_the_admin_panel_lowers_the_price_once(): void
    {
        $this->seed(DatabaseSeeder::class);
        $yearly = Plan::where('product_id', 'premium_yearly')->firstOrFail();
        $monthly = Plan::where('product_id', 'premium_monthly')->firstOrFail();

        $this->actingAs(User::where('is_admin', true)->firstOrFail());
        Livewire::test(CreateCoupon::class)->fillForm([
            'code' => 'ALOK50', 'type' => 'percentage', 'value' => 50, 'max_uses' => 1,
            'plan_id' => $yearly->id, 'is_active' => true,
        ])->call('create')->assertHasNoFormErrors();
        $half = round((float) $yearly->price / 2, 2);

        // The PC applies it to the yearly plan, pays the lowered price.
        $owner = $this->as(User::factory()->create(['is_admin' => false]));
        $this->postJson('/api/v1/coupon/validate', ['code' => 'ALOK50', 'plan_id' => $yearly->id], $owner)
            ->assertOk()->assertJsonPath('valid', true)->assertJsonPath('final_amount', $half);
        // Not for the monthly plan.
        $this->postJson('/api/v1/coupon/validate', ['code' => 'ALOK50', 'plan_id' => $monthly->id], $owner)
            ->assertJsonPath('valid', false)->assertJsonPath('message', 'This coupon does not apply to the selected plan.');

        $order = $this->postJson('/api/v1/order/create', ['device_id' => 'pc-1', 'plan_id' => $yearly->id,
            'coupon_code' => 'ALOK50'], $owner)->assertOk()->assertJsonPath('amount', (int) round($half * 100))->json();
        $this->postJson('/api/v1/payment/verify', ['device_id' => 'pc-1', 'razorpay_order_id' => $order['order_id'],
            'razorpay_payment_id' => 'pay_1', 'razorpay_signature' => 'x', 'plan_id' => $yearly->id,
            'coupon_code' => 'ALOK50'], $owner)->assertOk()->assertJsonPath('premium', true);
        $this->assertSame(1, Coupon::where('code', 'ALOK50')->value('used_count'));

        // Used up: the next shop is told, and is not quietly charged full price.
        $next = $this->as(User::factory()->create(['is_admin' => false]));
        $this->postJson('/api/v1/coupon/validate', ['code' => 'ALOK50', 'plan_id' => $yearly->id], $next)
            ->assertJsonPath('valid', false)->assertJsonPath('message', 'This coupon has reached its usage limit.');
        $this->postJson('/api/v1/order/create', ['device_id' => 'pc-2', 'plan_id' => $yearly->id,
            'coupon_code' => 'ALOK50'], $next)
            ->assertStatus(422)->assertJsonPath('error', 'coupon_invalid')
            ->assertJsonPath('message', 'This coupon has reached its usage limit.');
        $this->assertSame(0, Payment::where('device_id', 'pc-2')->count());

        // Expired.
        Coupon::where('code', 'ALOK50')->update(['max_uses' => null, 'valid_until' => now()->subDay()]);
        $this->postJson('/api/v1/coupon/validate', ['code' => 'ALOK50', 'plan_id' => $yearly->id], $next)
            ->assertJsonPath('message', 'This coupon has expired.');
        $this->postJson('/api/v1/order/create', ['device_id' => 'pc-2', 'plan_id' => $yearly->id,
            'coupon_code' => 'NOSUCH'], $next)->assertStatus(422)->assertJsonPath('message', 'Invalid coupon code.');
    }
}
