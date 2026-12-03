<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\ProfitReportService;
use App\Services\ShopService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use App\Models\Product;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

/** Reports computed from the shop's server data (bills). */
class ReportController extends Controller
{
    public function __construct(
        private readonly ShopService $shops,
        private readonly ProfitReportService $profit,
    ) {}

    /**
     * GET /reports/profit?from=Y-m-d&to=Y-m-d
     * Gross profit and margin by day, product and category, from the final
     * bills of the user's shop. See ProfitReportService for the basis.
     */
    public function profit(Request $request): JsonResponse
    {
        $data = $request->validate([
            'from' => ['required', 'date_format:Y-m-d'],
            'to' => ['required', 'date_format:Y-m-d', 'after_or_equal:from'],
        ]);
        $days = (int) Carbon::parse($data['from'])->diffInDays(Carbon::parse($data['to'])) + 1;
        if ($days > ProfitReportService::MAX_DAYS) {
            $message = 'Choose a range of at most '.ProfitReportService::MAX_DAYS.' days.';

            return response()->json(['message' => $message, 'errors' => ['to' => [$message]]], 422);
        }
        $shop = $this->shops->forUser($request->user());

        return response()->json($this->profit->build($shop, $data['from'], $data['to']));
    }

    /**
     * GET /prescription-register?from=Y-m-d&to=Y-m-d[&schedule=H1]
     * Every Schedule H / H1 / X / NRx line sold in the range, oldest first,
     * with the patient and doctor from the bill, units returned since, and
     * whether the bill was cancelled. The schedule is the one at the sale.
     */
    public function prescriptionRegister(Request $request): JsonResponse
    {
        $data = $request->validate([
            'from' => ['required', 'date_format:Y-m-d'],
            'to' => ['required', 'date_format:Y-m-d', 'after_or_equal:from'],
            'schedule' => ['nullable', Rule::in(Product::SCHEDULES)],
        ]);
        $shop = $this->shops->forUser($request->user());

        $returned = DB::table('sale_return_items')
            ->selectRaw('bill_item_id, SUM(qty_units) AS units')
            ->groupBy('bill_item_id');
        $rows = DB::table('bill_items AS i')
            ->join('bills AS b', 'b.id', '=', 'i.bill_id')
            ->leftJoinSub($returned, 'r', 'r.bill_item_id', '=', 'i.id')
            ->where('b.shop_id', $shop->id)
            ->whereNotNull('i.schedule')
            ->when($data['schedule'] ?? null, fn ($q, $s) => $q->where('i.schedule', $s))
            ->whereBetween('b.bill_date', [$data['from'], $data['to']])
            ->orderBy('b.bill_date')->orderBy('b.fy')->orderBy('b.seq')->orderBy('i.line_no')
            ->get([
                'b.id AS bill_id', 'b.bill_date', 'b.invoice_no', 'b.status',
                'i.name', 'i.schedule', 'i.batch_no', 'i.expiry_date', 'i.unit', 'i.pack_size', 'i.qty_units',
                'r.units AS returned_units',
                'b.rx_patient_name AS patient_name', 'b.rx_patient_address AS patient_address',
                'b.rx_doctor_name AS doctor_name', 'b.rx_doctor_reg_no AS doctor_reg_no', 'b.rx_number',
            ]);

        return response()->json(['rows' => $rows->map(fn ($r) => [
            'bill_id' => $r->bill_id,
            'bill_date' => substr((string) $r->bill_date, 0, 10),
            'invoice_no' => $r->invoice_no,
            'status' => $r->status,
            'name' => $r->name,
            'schedule' => $r->schedule,
            'batch_no' => $r->batch_no,
            'expiry_date' => $r->expiry_date === null ? null : substr((string) $r->expiry_date, 0, 10),
            'unit' => $r->unit,
            'pack_size' => (int) $r->pack_size,
            'qty_units' => (int) $r->qty_units,
            'returned_units' => (int) ($r->returned_units ?? 0),
            'patient_name' => $r->patient_name,
            'patient_address' => $r->patient_address,
            'doctor_name' => $r->doctor_name,
            'doctor_reg_no' => $r->doctor_reg_no,
            'rx_number' => $r->rx_number,
        ])->all()]);
    }
}
