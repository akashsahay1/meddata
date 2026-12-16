<?php

namespace Tests\Feature;

use App\Models\Coupon;
use App\Models\Payment;
use App\Models\Plan;
use App\Models\User;
use App\Services\OrderPaymentService;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class RepairMigrationTest extends TestCase
{
    use RefreshDatabase;

    private function repair(): void
    {
        (require database_path('migrations/2026_12_01_000001_repair_missing_coupons.php'))->up();
    }

    public function test_it_adds_the_coupons_table_when_the_live_database_has_none(): void
    {
        Schema::disableForeignKeyConstraints();
        Schema::drop('coupons');
        Schema::enableForeignKeyConstraints();
        $this->assertFalse(Schema::hasTable('coupons'));

        $this->repair();

        $this->assertTrue(Schema::hasTable('coupons'));
        $coupon = Coupon::create(['code' => 'WELCOME10', 'type' => 'percentage', 'value' => 10]);
        $this->assertSame('WELCOME10', $coupon->fresh()->code);
    }

    public function test_it_changes_nothing_on_a_database_that_is_up_to_date(): void
    {
        Coupon::create(['code' => 'KEEP', 'type' => 'flat', 'value' => 50]);

        $this->repair();

        $this->assertSame(['KEEP'], Coupon::pluck('code')->all());
        $this->assertTrue(Schema::hasColumn('entitlements', 'coupon_id'));
        $this->assertTrue(Schema::hasColumn('payments', 'coupon_id'));
    }

    /** A paid yearly plan stayed "Trial ended" on the live server (11 Dec 2026). */
    public function test_a_razorpay_payment_switches_the_plan_on_after_the_missing_columns_are_added(): void
    {
        $this->seed(DatabaseSeeder::class);
        Schema::dropColumns('entitlements', ['razorpay_payment_id', 'razorpay_order_id']);
        $user = User::factory()->create();
        $order = Payment::create([
            'device_id' => 'pc-1', 'user_id' => $user->id,
            'plan_id' => Plan::where('product_id', 'premium_yearly')->firstOrFail()->id,
            'amount' => 299.70, 'currency' => 'INR', 'razorpay_order_id' => 'order_1', 'status' => 'created',
        ]);

        try {
            app(OrderPaymentService::class)->markPaid($order, 'pay_1');
            $this->fail('The plan cannot be saved without the columns.');
        } catch (QueryException) {
            // The order stays open, so it can still be activated later.
            $this->assertSame('created', $order->fresh()->status);
        }

        // Run twice: the second run must change nothing.
        $repair = database_path('migrations/2026_12_16_000001_repair_missing_entitlement_razorpay_columns.php');
        (require $repair)->up();
        (require $repair)->up();

        $ent = app(OrderPaymentService::class)->markPaid($order, 'pay_1')->fresh();
        $this->assertTrue($ent->isActivePaid());
        $this->assertSame('pay_1', $ent->razorpay_payment_id);
        $this->assertSame('order_1', $ent->razorpay_order_id);
        $this->assertSame('paid', $order->fresh()->status);
    }
}
