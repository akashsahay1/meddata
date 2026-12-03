<?php

namespace Tests\Feature;

use App\Models\Batch;
use App\Models\Party;
use App\Models\Shop;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Tests\Feature\Concerns\AccountingHelpers;
use Tests\TestCase;

/** Each stock entry (batch) can say which supplier it was bought from. */
class BatchSupplierTest extends TestCase
{
    use AccountingHelpers;
    use RefreshDatabase;

    private function pull(string $token, int $since = 0): array
    {
        return $this->withToken($token)->getJson("/api/v1/sync/pull?since={$since}&device_id=phone")
            ->assertOk()->json();
    }

    public function test_parties_come_down_with_the_stock_so_devices_have_them_offline(): void
    {
        $token = $this->token();
        $this->shop($token);
        $supplier = $this->supplier($token);

        $parties = $this->pull($token)['changes']['parties'];
        $this->assertSame([[$supplier, 'supplier', 'Pune Pharma Distributors', null]],
            array_map(fn ($p) => [$p['id'], $p['type'], $p['name'], $p['deleted_at']], $parties));
        $this->assertArrayNotHasKey('opening_balance_paise', $parties[0], 'only what a picker needs');

        // A rename and a delete come down again, after the cursor.
        $since = $this->pull($token)['next'];
        $this->withToken($token)->patchJson("/api/v1/parties/{$supplier}", ['name' => 'Pune Pharma'])->assertOk();
        $this->assertSame(['Pune Pharma'], array_column($this->pull($token, $since)['changes']['parties'], 'name'));
        $since = $this->pull($token)['next'];
        $this->withToken($token)->deleteJson("/api/v1/parties/{$supplier}")->assertSuccessful();
        $this->assertNotNull($this->pull($token, $since)['changes']['parties'][0]['deleted_at']);
    }

    public function test_a_batch_takes_one_of_the_shops_own_parties(): void
    {
        $token = $this->token();
        $this->shop($token);
        $supplier = $this->supplier($token);

        $stock = $this->stock($token, [], ['party_id' => $supplier]);
        $this->assertSame($supplier, Batch::find($stock['batch'])->party_id);
        $batches = $this->pull($token)['changes']['batches'];
        $this->assertSame($supplier, $batches[0]['party_id']);

        // Another shop's party: refused.
        $bob = $this->token();
        $this->shop($bob);
        $theirs = $this->supplier($bob);
        $res = $this->push($token, [['table' => 'batches', 'id' => (string) Str::uuid(), 'data' => [
            'product_id' => $stock['product'], 'expiry_date' => '2027-10-31', 'party_id' => $theirs,
        ]]]);
        $this->assertSame('rejected', $res->json('results.0.status'));

        // Cleared again: no supplier.
        $res = $this->push($token, [['table' => 'batches', 'id' => $stock['batch'], 'base_version' => (int) Batch::find($stock['batch'])->edit_version,
            'data' => ['party_id' => null]]]);
        $this->assertSame('ok', $res->json('results.0.status'));
        $this->assertNull(Batch::find($stock['batch'])->party_id);
    }

    public function test_stock_from_a_supplier_bill_is_marked_with_that_supplier(): void
    {
        $token = $this->token();
        $this->shop($token);
        $supplier = $this->supplier($token);
        $product = (string) Str::uuid();

        $this->withToken($token)->postJson('/api/v1/purchases', [
            'id' => (string) Str::uuid(), 'device_id' => 'phone', 'party_id' => $supplier,
            'supplier_invoice_no' => 'PPD/1', 'invoice_date' => '2026-10-03',
            'lines' => [[
                'product_id' => $product, 'product' => ['name' => 'Azithral 500', 'unit' => 'Strips'],
                'batch_no' => 'AZ9', 'expiry_date' => '2028-03-31', 'qty' => 10, 'rate_paise' => 5000, 'mrp_paise' => 11200,
            ]],
        ])->assertCreated();

        $this->assertSame([$supplier], Batch::where('product_id', $product)->pluck('party_id')->all());
    }

    public function test_the_upgrade_gives_existing_parties_versions_devices_have_not_seen(): void
    {
        $token = $this->token();
        $this->shop($token);
        $supplier = $this->supplier($token);
        $this->stock($token);

        // The live database before this change: no batches.party_id, no
        // parties.version.
        Schema::table('batches', fn ($t) => $t->dropColumn('party_id'));
        Schema::table('parties', function ($t) {
            $t->dropIndex(['shop_id', 'version']);
            $t->dropColumn('version');
        });
        $seen = (int) Shop::first()->seq; // a phone that has synced everything

        (require database_path('migrations/2026_12_03_000001_add_supplier_to_batches.php'))->up();

        $this->assertTrue(Schema::hasColumn('batches', 'party_id'));
        $this->assertGreaterThan($seen, (int) DB::table('parties')->where('id', $supplier)->value('version'));
        $this->assertSame([$supplier], array_column($this->pull($token, $seen)['changes']['parties'], 'id'));
        $this->assertSame(1, Party::count());
    }
}
