<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Which device each sign-in is (so a lost phone can be found in the list
 * and signed out). Only adds what is missing: safe on the live database.
 */
return new class extends Migration
{
    public function up(): void
    {
        foreach (['device_id' => 255, 'platform' => 32] as $column => $length) {
            if (! Schema::hasColumn('api_tokens', $column)) {
                Schema::table('api_tokens', fn (Blueprint $t) => $t->string($column, $length)->nullable());
            }
        }
    }

    public function down(): void
    {
        Schema::table('api_tokens', fn (Blueprint $t) => $t->dropColumn(['device_id', 'platform']));
    }
};
