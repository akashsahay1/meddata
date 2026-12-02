<?php

namespace Tests\Feature;

use App\Models\Coupon;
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
}
