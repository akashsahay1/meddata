<?php

use App\Models\Shop;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Each stock entry (batch) can name the supplier it was bought from, and
 * parties sync down to devices (read-only) so the supplier list works
 * offline. Existing parties get new versions above each shop's counter, so
 * devices that have already synced still pull them. Safe to run twice.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('batches', 'party_id')) {
            Schema::table('batches', function (Blueprint $table) {
                $table->uuid('party_id')->nullable()->after('product_id');
            });
        }
        if (! Schema::hasColumn('parties', 'version')) {
            Schema::table('parties', function (Blueprint $table) {
                $table->unsignedBigInteger('version')->default(0)->after('shop_id');
                $table->index(['shop_id', 'version']);
            });
        }

        DB::transaction(function () {
            $parties = DB::table('parties')->where('version', 0)->orderBy('created_at')->get(['id', 'shop_id']);
            foreach ($parties as $party) {
                $version = Shop::findOrFail($party->shop_id)->nextVersion();
                DB::table('parties')->where('id', $party->id)->update(['version' => $version]);
            }
        });
    }

    public function down(): void
    {
        Schema::table('batches', fn (Blueprint $table) => $table->dropColumn('party_id'));
        Schema::table('parties', function (Blueprint $table) {
            $table->dropIndex(['shop_id', 'version']);
            $table->dropColumn('version');
        });
    }
};
