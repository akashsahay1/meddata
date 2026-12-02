<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * The live database (with real shops on it) has no `coupons` table: its
 * create migration was renamed on 3 Oct 2026 (2026_07_09_000201 ->
 * 2026_07_04_000002) after the server was first set up. This adds the
 * table, and the coupon_id columns that point at it, only where they are
 * missing, so it is safe on any database and changes nothing on a fresh one.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('coupons')) {
            Schema::create('coupons', function (Blueprint $table) {
                $table->id();
                $table->string('code')->unique();
                $table->enum('type', ['percentage', 'flat'])->default('percentage');
                $table->decimal('value', 10, 2)->default(0);
                $table->integer('max_uses')->nullable();
                $table->integer('used_count')->default(0);
                $table->decimal('min_amount', 10, 2)->nullable();
                $table->foreignId('plan_id')->nullable()->constrained()->nullOnDelete();
                $table->dateTime('valid_from')->nullable();
                $table->dateTime('valid_until')->nullable();
                $table->boolean('is_active')->default(true);
                $table->timestamps();
                $table->softDeletes();
            });
        }

        foreach (['entitlements', 'payments'] as $name) {
            if (Schema::hasTable($name) && ! Schema::hasColumn($name, 'coupon_id')) {
                Schema::table($name, function (Blueprint $table) {
                    $table->foreignId('coupon_id')->nullable()->constrained()->nullOnDelete();
                });
            }
        }
    }

    /** Nothing to undo: on a fresh database this migration added nothing. */
    public function down(): void {}
};
