<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * The live database was set up while Razorpay was removed (13 Nov - 2 Dec
 * 2026), so its `entitlements` table has no razorpay_payment_id or
 * razorpay_order_id. Every Razorpay payment then failed to switch its plan
 * on ("Unknown column"). 2026_12_01_000001 only repaired coupon_id. Adds the
 * two columns only where they are missing; a fresh database has them already.
 */
return new class extends Migration
{
    public function up(): void
    {
        foreach (['razorpay_payment_id', 'razorpay_order_id'] as $column) {
            if (! Schema::hasColumn('entitlements', $column)) {
                Schema::table('entitlements', function (Blueprint $table) use ($column) {
                    $table->string($column)->nullable();
                });
            }
        }
    }

    /** Nothing to undo: on a fresh database this migration added nothing. */
    public function down(): void {}
};
