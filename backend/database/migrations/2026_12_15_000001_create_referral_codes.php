<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Referral codes given to MRs, and the code each user signed up with.
 * Only adds a table and an empty column: safe on the live database.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('referral_codes')) {
            Schema::create('referral_codes', function (Blueprint $t) {
                $t->id();
                $t->string('code', 20)->unique();
                $t->boolean('is_active')->default(true);
                $t->timestamps();
            });
        }
        if (! Schema::hasColumn('users', 'referral_code_id')) {
            Schema::table('users', fn (Blueprint $t) => $t->foreignId('referral_code_id')->nullable()->constrained()->nullOnDelete());
        }
    }

    public function down(): void
    {
        Schema::table('users', fn (Blueprint $t) => $t->dropConstrainedForeignId('referral_code_id'));
        Schema::dropIfExists('referral_codes');
    }
};
