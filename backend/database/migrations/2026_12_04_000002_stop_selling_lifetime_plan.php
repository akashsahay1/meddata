<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

// Owner's decision (4 Dec 2026): no Lifetime plan for sale. The row stays,
// turned off, so anyone who bought it can still restore it.
return new class extends Migration
{
    public function up(): void
    {
        DB::table('plans')->where('product_id', 'premium_lifetime')->update(['is_active' => false]);
    }

    public function down(): void
    {
        DB::table('plans')->where('product_id', 'premium_lifetime')->update(['is_active' => true]);
    }
};
