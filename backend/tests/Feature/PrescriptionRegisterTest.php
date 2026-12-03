<?php

namespace Tests\Feature;

use App\Models\Batch;
use App\Models\Product;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Tests\Feature\Concerns\AccountingHelpers;
use Tests\TestCase;

/**
 * Schedule H, H1, X and NRx medicines are sold only against a doctor's
 * prescription; the bill records the patient and doctor, and the register
 * lists every such sale to show an inspector.
 */
class PrescriptionRegisterTest extends TestCase
{
    use AccountingHelpers;
    use RefreshDatabase;

    private const RX = [
        'rx_patient_name' => 'Sunita Devi',
        'rx_patient_address' => 'Ward 4, Unnao',
        'rx_doctor_name' => 'Dr. R. K. Verma',
        'rx_doctor_reg_no' => 'UPMC 45821',
        'rx_number' => 'OPD-118',
    ];

    public function test_a_medicine_takes_a_schedule(): void
    {
        $token = $this->token();
        $this->shop($token);
        $alprax = $this->stock($token, ['name' => 'Alprax 0.25', 'schedule' => 'H1']);
        $this->assertSame('H1', Product::find($alprax['product'])->schedule);

        $res = $this->push($token, [['table' => 'products', 'id' => (string) Str::uuid(),
            'data' => ['name' => 'Odd', 'schedule' => 'Z']]]);
        $this->assertSame('rejected', $res->json('results.0.status'));
    }

    public function test_a_scheduled_medicine_needs_the_patient_and_doctor(): void
    {
        $token = $this->token();
        $this->shop($token);
        $alprax = $this->stock($token, ['name' => 'Alprax 0.25', 'schedule' => 'H1']);
        $dolo = $this->stock($token);

        // Without the prescription: refused, nothing sold, says what is missing.
        $this->bill($token, [$this->line($alprax, 2), $this->line($dolo)], ['rx_doctor_name' => 'Dr. Verma'])
            ->assertStatus(422)->assertJsonPath('error', 'prescription_required')
            ->assertJsonPath('missing', ['rx_patient_name', 'rx_patient_address', 'rx_doctor_reg_no'])
            ->assertJsonPath('lines.0.name', 'Alprax 0.25')->assertJsonPath('lines.0.schedule', 'H1');
        $this->assertSame(20, $this->qty($alprax['batch']));

        // With it: the bill keeps the prescription and each line its schedule.
        $bill = $this->bill($token, [$this->line($alprax, 2), $this->line($dolo)], self::RX)->assertCreated()->json('bill');
        $this->assertSame(['Sunita Devi', 'Ward 4, Unnao', 'Dr. R. K. Verma', 'UPMC 45821', 'OPD-118'],
            array_values($bill['prescription']));
        $this->assertSame(['H1', null], array_column($bill['items'], 'schedule'));

        // An ordinary bill needs none and records none.
        $plain = $this->bill($token, [$this->line($dolo)])->assertCreated()->json('bill');
        $this->assertNull($plain['prescription']);

        // Editing a bill to add a scheduled medicine asks for it too.
        $this->withToken($token)->patchJson("/api/v1/bills/{$plain['id']}", [
            'payment_mode' => 'cash', 'lines' => [$this->line($dolo), $this->line($alprax)],
        ])->assertStatus(422)->assertJsonPath('error', 'prescription_required');
    }

    public function test_the_register_lists_every_scheduled_sale_with_returns_and_cancellations(): void
    {
        $token = $this->token();
        $this->shop($token);
        $alprax = $this->stock($token, ['name' => 'Alprax 0.25', 'schedule' => 'H1']);
        $codeine = $this->stock($token, ['name' => 'Corex', 'unit' => 'Bottles', 'schedule' => 'H']);
        $dolo = $this->stock($token);

        $first = $this->bill($token, [$this->line($alprax, 3), $this->line($dolo)], self::RX)->assertCreated()->json('bill');
        $second = $this->bill($token, [$this->line($codeine)], ['rx_patient_name' => 'Mohan Lal', 'rx_patient_address' => 'Station Rd',
            'rx_doctor_name' => 'Dr. A. Khan', 'rx_doctor_reg_no' => 'UPMC 1102'])->assertCreated()->json('bill');
        // One strip of Alprax comes back; the Corex bill is cancelled.
        $this->withToken($token)->postJson('/api/v1/sale-returns', ['id' => (string) Str::uuid(), 'device_id' => 'phone',
            'bill_id' => $first['id'], 'lines' => [['bill_item_id' => $first['items'][0]['id'], 'qty_units' => 1]]])->assertCreated();
        $this->withToken($token)->postJson("/api/v1/bills/{$second['id']}/cancel", ['reason' => 'Wrong patient'])->assertOk();
        // The medicine's schedule changes later: the register keeps what it was when sold.
        Product::whereKey($alprax['product'])->update(['schedule' => null]);

        $rows = $this->withToken($token)->getJson('/api/v1/prescription-register?from=2026-10-01&to=2026-10-31')
            ->assertOk()->json('rows');
        $this->assertSame([
            ['2026-10-05', $first['invoice_no'], 'Alprax 0.25', 'H1', 3, 1, 'final', 'Sunita Devi', 'Ward 4, Unnao', 'Dr. R. K. Verma', 'UPMC 45821', 'OPD-118'],
            ['2026-10-05', $second['invoice_no'], 'Corex', 'H', 1, 0, 'cancelled', 'Mohan Lal', 'Station Rd', 'Dr. A. Khan', 'UPMC 1102', null],
        ], array_map(fn ($r) => [$r['bill_date'], $r['invoice_no'], $r['name'], $r['schedule'], $r['qty_units'], $r['returned_units'],
            $r['status'], $r['patient_name'], $r['patient_address'], $r['doctor_name'], $r['doctor_reg_no'], $r['rx_number']], $rows));
        $this->assertSame('B1', $rows[0]['batch_no']);

        // Only one schedule; another shop sees nothing; the range is checked.
        $this->assertSame(['Corex'], array_column($this->withToken($token)
            ->getJson('/api/v1/prescription-register?from=2026-10-01&to=2026-10-31&schedule=H')->json('rows'), 'name'));
        $bob = $this->token();
        $this->shop($bob);
        $this->assertSame([], $this->withToken($bob)->getJson('/api/v1/prescription-register?from=2026-10-01&to=2026-10-31')->json('rows'));
        $this->withToken($token)->getJson('/api/v1/prescription-register?from=2026-10-31&to=2026-10-01')->assertStatus(422);
    }

    public function test_the_upgrade_adds_the_columns_to_a_live_database(): void
    {
        Schema::table('products', fn ($t) => $t->dropColumn('schedule'));
        Schema::table('bill_items', fn ($t) => $t->dropColumn('schedule'));
        Schema::table('bills', fn ($t) => $t->dropColumn(['rx_patient_name', 'rx_patient_address', 'rx_doctor_name', 'rx_doctor_reg_no', 'rx_number']));

        $migration = require database_path('migrations/2026_12_03_000002_add_prescriptions.php');
        $migration->up();
        $migration->up(); // safe to run twice

        $this->assertTrue(Schema::hasColumns('bills', ['rx_patient_name', 'rx_doctor_reg_no', 'rx_number']));
        $this->assertTrue(Schema::hasColumn('products', 'schedule'));
        $this->assertTrue(Schema::hasColumn('bill_items', 'schedule'));
        $this->assertSame(0, DB::table('bills')->count());
    }
}
