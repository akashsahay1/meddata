<?php

namespace App\Services;

use App\Exceptions\BillRefused;
use App\Models\Batch;
use App\Models\Bill;
use App\Models\BillItem;
use App\Models\Party;
use App\Models\PartyPayment;
use App\Models\Product;
use App\Models\SaleReturn;
use App\Models\Shop;
use App\Models\StockMovement;
use App\Models\User;
use App\Support\GstMath;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Online GST billing. A bill is created in one transaction that holds the
 * shop row lock (the same lock every synced change takes for its version),
 * so prices, stock and the invoice counter can't move underneath it:
 *
 * 1. Same bill id as an earlier request -> that bill again (safe retries).
 * 2. Every batch must be this shop's, not deleted and not expired.
 * 3. Price check: the MRP and batch edit_version the device showed must be
 *    the current ones, else 409 with the current price per line.
 * 4. Stock check: enough units in each batch, else 422 with what's left.
 * 5. Tax from the server's product GST rates (GstMath), the next number in
 *    the shop's financial-year series, and a 'sale' stock movement per line,
 *    which devices receive through the normal sync pull.
 *
 * Any refusal throws before anything is written, so no number is used up.
 */
class BillingService
{
    /** Invoice dates and financial years are Indian time, whatever the server's timezone. */
    public const TIMEZONE = 'Asia/Kolkata';

    /**
     * Create a bill from validated POST /bills input. Returns the bill,
     * whether it was created now (false = a retry got the earlier one),
     * and the new stock of the batches sold.
     *
     * @return array{0: Bill, 1: bool, 2: list<array{batch_id: string, qty_units: int}>}
     */
    public function create(Shop $shop, User $user, array $data): array
    {
        try {
            return DB::transaction(fn () => $this->createLocked($shop, $user, $data));
        } catch (UniqueConstraintViolationException $e) {
            // Belt and braces for the retry race: the shop lock should make
            // the id check above it, but never create a second bill.
            $existing = Bill::with('items')->where('shop_id', $shop->id)->find($data['id']);
            if ($existing) {
                return [$existing, false, []];
            }
            throw $e;
        }
    }

    /**
     * Cancel a bill: its stock goes back (a 'sale_cancel' movement per line)
     * and its number stays used. Cancelling again changes nothing.
     *
     * @return array{0: Bill, 1: list<array{batch_id: string, qty_units: int}>}
     */
    public function cancel(Shop $shop, User $user, Bill $bill, ?string $reason, ?string $deviceId): array
    {
        return DB::transaction(function () use ($shop, $user, $bill, $reason, $deviceId) {
            $shop = Shop::whereKey($shop->id)->lockForUpdate()->firstOrFail();
            /** @var Bill $bill */
            $bill = Bill::with('items')->whereKey($bill->id)->lockForUpdate()->firstOrFail();
            if ($bill->isCancelled()) {
                return [$bill, []];
            }
            // A credit note or a payment refers to this bill; undo those first.
            if (SaleReturn::where('bill_id', $bill->id)->exists()) {
                throw new BillRefused(422, [
                    'message' => 'This bill has a sale return (credit note), so it can’t be cancelled.',
                    'error' => 'has_returns',
                ]);
            }
            // Money collected later must be cancelled (or refunded) first; what
            // was taken at the counter goes with the bill.
            $payments = PartyPayment::where('bill_id', $bill->id)->where('status', PartyPayment::STATUS_ACTIVE);
            if ((clone $payments)->where('at_billing', false)->exists()) {
                throw new BillRefused(422, [
                    'message' => 'Cancel the payments received against this bill first.',
                    'error' => 'has_payments',
                ]);
            }
            $payments->update([
                'status' => PartyPayment::STATUS_CANCELLED,
                'cancelled_at' => now(),
                'cancel_reason' => 'Bill cancelled',
                'updated_at' => now(),
            ]);

            foreach ($bill->items as $item) {
                $this->move($shop, $user, $deviceId, $item->batch_id, $item->product_id,
                    (int) $item->qty_units, 'sale_cancel', $bill->id);
            }
            $stock = $this->refreshBatches($shop, $bill->items->pluck('batch_id')->unique()->values());

            $bill->forceFill([
                'status' => Bill::STATUS_CANCELLED,
                'cancelled_at' => now(),
                'cancelled_by' => $user->id,
                'cancel_reason' => $reason,
            ])->save();

            return [$bill, $stock];
        });
    }

    /**
     * Edit a bill in place (same id, number, date and seller details) from
     * the same input as create: its old lines' stock goes back ('sale_edit'
     * movements), the new lines are checked and priced exactly like a new
     * bill (current MRP, FEFO batches, stock), tax and totals are worked
     * out again, and the payment taken at the counter follows the new
     * amount received. Refused for a cancelled bill, a bill with a credit
     * note, or when payments collected later would be more than the new
     * total (or the bill would no longer be on that customer's account).
     *
     * @return array{0: Bill, 1: list<array{batch_id: string, qty_units: int}>}
     */
    public function update(Shop $shop, User $user, Bill $bill, array $data): array
    {
        return DB::transaction(function () use ($shop, $user, $bill, $data) {
            $shop = Shop::whereKey($shop->id)->lockForUpdate()->firstOrFail();
            /** @var Bill $bill */
            $bill = Bill::with('items')->whereKey($bill->id)->lockForUpdate()->firstOrFail();
            if ($bill->isCancelled()) {
                throw new BillRefused(422, ['message' => 'This bill is cancelled, so it can’t be edited.', 'error' => 'bill_cancelled']);
            }
            if (SaleReturn::where('bill_id', $bill->id)->exists()) {
                throw new BillRefused(422, [
                    'message' => 'This bill has a sale return (credit note), so it can’t be edited.',
                    'error' => 'has_returns',
                ]);
            }

            $lines = array_values($data['lines']);
            $freed = [];
            foreach ($bill->items as $item) {
                $freed[$item->batch_id] = ($freed[$item->batch_id] ?? 0) + (int) $item->qty_units;
            }
            $batches = Batch::withTrashed()
                ->where('shop_id', $shop->id)
                ->whereIn('id', array_unique([...array_column($lines, 'batch_id'), ...array_keys($freed)]))
                ->lockForUpdate()
                ->get()
                ->keyBy('id');
            $products = Product::withTrashed()
                ->where('shop_id', $shop->id)
                ->whereIn('id', $batches->pluck('product_id')->unique()->values())
                ->get()
                ->keyBy('id');

            $this->checkAvailable($lines, $batches, $products);
            $this->checkPrices($lines, $batches, $products);
            $this->checkStock($lines, $batches, $products, $freed);

            [$party, $data, $customer, $items, $totals] = $this->build($shop, $data, $lines, $batches, $products);
            [$mode, $received] = $this->payment($data, (int) $totals['total_paise'], $party);

            // Money collected after billing stays against this bill and this customer.
            $later = PartyPayment::where('bill_id', $bill->id)->where('status', PartyPayment::STATUS_ACTIVE)
                ->where('at_billing', false);
            $collected = (int) (clone $later)->sum('amount_paise');
            if ($collected > 0) {
                if ($mode !== 'credit' || $party?->id !== $bill->party_id) {
                    throw new BillRefused(422, [
                        'message' => 'Payments were collected against this bill later, so it must stay on the same customer’s account.',
                        'error' => 'has_payments',
                    ]);
                }
                if ($received + $collected > (int) $totals['total_paise']) {
                    throw new BillRefused(422, [
                        'message' => 'The new total is less than what has been paid on this bill ('.number_format(($received + $collected) / 100, 2).').',
                        'error' => 'payments_exceed_total',
                        'paid_paise' => $received + $collected,
                    ]);
                }
            }

            $deviceId = $data['device_id'] ?? null;
            foreach ($bill->items as $item) {
                $this->move($shop, $user, $deviceId, $item->batch_id, $item->product_id,
                    (int) $item->qty_units, 'sale_edit', $bill->id);
            }
            BillItem::where('bill_id', $bill->id)->delete();
            foreach ($items as $item) {
                BillItem::create(['bill_id' => $bill->id] + $item);
                $this->move($shop, $user, $deviceId, $item['batch_id'], $item['product_id'],
                    -$item['qty_units'], 'sale', $bill->id);
            }

            $bill->forceFill([
                ...$customer,
                'payment_mode' => $mode,
                'edited_at' => now(),
                'edited_by' => $user->id,
            ] + $totals)->save();

            // The counter payment follows the new amount received.
            $counter = PartyPayment::where('bill_id', $bill->id)->where('status', PartyPayment::STATUS_ACTIVE)
                ->where('at_billing', true)->first();
            if ($mode === 'credit' && $received > 0) {
                if ($counter) {
                    $counter->forceFill(['amount_paise' => $received, 'mode' => $data['payment_mode'], 'party_id' => $bill->party_id])->save();
                } else {
                    $this->recordCounterPayment($bill, $user, $data['payment_mode'], $received, $deviceId);
                }
            } elseif ($counter) {
                $counter->forceFill([
                    'status' => PartyPayment::STATUS_CANCELLED,
                    'cancelled_at' => now(),
                    'cancel_reason' => 'Bill edited',
                ])->save();
            }

            $stock = $this->refreshBatches($shop, $batches->keys());

            return [$bill->fresh('items'), $stock];
        });
    }

    // ---------------------------------------------------------------------

    private function createLocked(Shop $shop, User $user, array $data): array
    {
        $shop = Shop::whereKey($shop->id)->lockForUpdate()->firstOrFail();

        $existing = Bill::with('items')->find($data['id']);
        if ($existing) {
            if ((int) $existing->shop_id !== (int) $shop->id) {
                throw new BillRefused(422, [
                    'message' => 'This bill id is already in use.',
                    'error' => 'id_conflict',
                ]);
            }

            return [$existing, false, []];
        }

        $lines = array_values($data['lines']);
        $batches = Batch::withTrashed()
            ->where('shop_id', $shop->id)
            ->whereIn('id', array_unique(array_column($lines, 'batch_id')))
            ->lockForUpdate()
            ->get()
            ->keyBy('id');
        $products = Product::withTrashed()
            ->where('shop_id', $shop->id)
            ->whereIn('id', $batches->pluck('product_id')->unique()->values())
            ->get()
            ->keyBy('id');

        $this->checkAvailable($lines, $batches, $products);
        $this->checkPrices($lines, $batches, $products);
        $this->checkStock($lines, $batches, $products);

        [$party, $data, $customer, $items, $totals] = $this->build($shop, $data, $lines, $batches, $products);
        [$mode, $received] = $this->payment($data, (int) $totals['total_paise'], $party);

        $now = now(self::TIMEZONE);
        $fy = GstMath::financialYear($now);
        $seq = $this->nextInvoiceSeq($shop, $fy);

        $bill = new Bill;
        $bill->id = $data['id'];
        $bill->forceFill([
            'shop_id' => $shop->id,
            'user_id' => $user->id,
            'device_id' => $data['device_id'] ?? null,
            'invoice_no' => sprintf('%s/%s/%06d', $shop->invoicePrefix(), $fy, $seq),
            'fy' => $fy,
            'seq' => $seq,
            'bill_date' => $now->toDateString(),
            ...$customer,
            'seller' => $shop->invoiceDetails(),
            'payment_mode' => $mode,
            'status' => Bill::STATUS_FINAL,
        ] + $totals)->save();

        foreach ($items as $item) {
            BillItem::create(['bill_id' => $bill->id] + $item);
            $this->move($shop, $user, $data['device_id'] ?? null, $item['batch_id'], $item['product_id'],
                -$item['qty_units'], 'sale', $bill->id);
        }
        if ($mode === 'credit' && $received > 0) {
            $this->recordCounterPayment($bill, $user, $data['payment_mode'], $received, $data['device_id'] ?? null);
        }
        $stock = $this->refreshBatches($shop, $batches->keys());

        return [$bill->load('items'), true, $stock];
    }

    /**
     * The bill's customer (a chosen account fills in what the bill doesn't
     * say), place of supply, items with tax, and totals.
     *
     * @return array{0: ?Party, 1: array, 2: array<string, mixed>, 3: list<array<string, mixed>>, 4: array<string, int>}
     */
    private function build(Shop $shop, array $data, array $lines, Collection $batches, Collection $products): array
    {
        // A chosen customer account fills in what the bill doesn't say.
        $party = $this->party($shop, $data['party_id'] ?? null);
        if ($party) {
            foreach (['name' => 'customer_name', 'phone' => 'customer_phone', 'gstin' => 'customer_gstin',
                'state_code' => 'customer_state_code', 'address' => 'customer_address'] as $from => $to) {
                if (($data[$to] ?? null) === null && $party->{$from} !== null) {
                    $data[$to] = $party->{$from};
                }
            }
        }

        $customerGstin = $data['customer_gstin'] ?? null;
        $placeOfSupply = ($data['customer_state_code'] ?? null)
            ?: ($customerGstin ? substr($customerGstin, 0, 2) : null)
            ?: $shop->state_code;
        $interState = $shop->state_code !== null && $placeOfSupply !== null
            && $placeOfSupply !== $shop->state_code;

        $items = [];
        $calcs = [];
        $tooMuchOff = [];
        $scheduled = [];
        foreach ($lines as $i => $line) {
            $batch = $batches[$line['batch_id']];
            $product = $products[$batch->product_id];
            $gstRate = (int) ($product->gst_rate_bp ?? $shop->default_gst_rate_bp);
            $discountBp = (int) ($line['discount_bp'] ?? 0);
            $discountPaise = isset($line['discount_paise']) ? (int) $line['discount_paise'] : null;
            $calc = GstMath::line((int) $batch->mrp_paise, (int) $line['qty_units'], $discountBp, $gstRate, $interState,
                $product->pricePack(), $discountPaise);
            if ($discountPaise !== null && $discountPaise > $calc['gross_paise']) {
                $tooMuchOff[] = $this->lineRef($i, $line, $batch, $product) + ['amount_paise' => $calc['gross_paise']];
            }
            $items[] = [
                'line_no' => $i + 1,
                'product_id' => $product->id,
                'batch_id' => $batch->id,
                'name' => $product->name,
                'hsn' => $product->hsn,
                'unit' => $product->unit,
                'pack_size' => max(1, (int) $product->pack_size),
                'batch_no' => $batch->batch_no,
                'expiry_date' => $batch->expiry_date?->format('Y-m-d'),
                'qty_units' => (int) $line['qty_units'],
                'mrp_paise' => (int) $batch->mrp_paise,
                'discount_bp' => $discountBp,
                'gst_rate_bp' => $gstRate,
                'schedule' => $product->schedule,
            ] + array_diff_key($calc, ['gross_paise' => true]);
            if ($product->schedule !== null) {
                $scheduled[] = $this->lineRef($i, $line, $batch, $product) + ['schedule' => $product->schedule];
            }
            $calcs[] = $calc;
        }
        if ($tooMuchOff) {
            throw new BillRefused(422, [
                'message' => 'A discount is more than the price of its line.',
                'error' => 'discount_exceeds_amount',
                'lines' => $tooMuchOff,
            ]);
        }
        $rx = $this->prescription($data, $scheduled);
        $totals = GstMath::totals($calcs);
        $customer = $rx + [
            'party_id' => $party?->id,
            'customer_name' => $data['customer_name'] ?? null,
            'customer_phone' => $data['customer_phone'] ?? null,
            'customer_gstin' => $customerGstin,
            'customer_state_code' => $data['customer_state_code'] ?? ($customerGstin ? substr($customerGstin, 0, 2) : null),
            'customer_address' => $data['customer_address'] ?? null,
            'place_of_supply' => $placeOfSupply,
            'is_inter_state' => $interState,
        ];

        return [$party, $data, $customer, $items, $totals];
    }

    /**
     * The bill's stored payment mode and the money taken at the counter.
     * Less than the total (or Credit) makes it a credit bill on the
     * customer's account; the part received is an at-billing payment.
     *
     * @return array{0: string, 1: int}
     */
    private function payment(array $data, int $total, ?Party $party): array
    {
        $asked = $data['payment_mode'];
        $received = $asked === 'credit' ? 0 : (int) ($data['received_paise'] ?? $total);
        if ($received > $total) {
            throw new BillRefused(422, [
                'message' => 'The amount received is more than the bill total ('.number_format($total / 100, 2).').',
                'error' => 'received_exceeds_total',
                'total_paise' => $total,
            ]);
        }
        if ($received === $total && $asked !== 'credit') {
            return [$asked, $received];
        }
        if ($party === null) {
            throw new BillRefused(422, [
                'message' => 'Choose the customer’s account for the amount still to be paid.',
                'error' => 'party_required',
            ]);
        }

        return ['credit', $received];
    }

    private function recordCounterPayment(Bill $bill, User $user, string $mode, int $amount, ?string $deviceId): void
    {
        $payment = new PartyPayment;
        $payment->id = (string) Str::uuid();
        $payment->forceFill([
            'shop_id' => $bill->shop_id,
            'party_id' => $bill->party_id,
            'user_id' => $user->id,
            'device_id' => $deviceId,
            'direction' => 'in',
            'amount_paise' => $amount,
            'mode' => $mode,
            'reference' => $bill->invoice_no,
            'payment_date' => $bill->billDate(),
            'notes' => 'Paid at billing',
            'bill_id' => $bill->id,
            'at_billing' => true,
            'status' => PartyPayment::STATUS_ACTIVE,
        ])->save();
    }

    /** The bill's customer account: the shop's, not deleted, a customer. */
    private function party(Shop $shop, ?string $id): ?Party
    {
        if ($id === null) {
            return null;
        }
        $party = Party::where('shop_id', $shop->id)->find(strtolower($id));
        if (! $party || ! $party->isCustomer()) {
            throw new BillRefused(422, [
                'message' => 'The customer account was not found. Choose the customer again.',
                'error' => 'party_not_found',
            ]);
        }

        return $party;
    }

    /** Next number in the shop's series for this financial year (caller holds the shop lock). */
    private function nextInvoiceSeq(Shop $shop, string $fy): int
    {
        $row = DB::table('invoice_series')
            ->where('shop_id', $shop->id)
            ->where('fy', $fy)
            ->lockForUpdate()
            ->first();
        $seq = ($row ? (int) $row->last_seq : 0) + 1;

        if ($row) {
            DB::table('invoice_series')->where('id', $row->id)
                ->update(['last_seq' => $seq, 'updated_at' => now()]);
        } else {
            DB::table('invoice_series')->insert([
                'shop_id' => $shop->id,
                'fy' => $fy,
                'last_seq' => $seq,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        return $seq;
    }

    private function move(Shop $shop, User $user, ?string $deviceId, string $batchId, string $productId,
        int $delta, string $reason, string $billId): void
    {
        $movement = new StockMovement;
        $movement->id = (string) Str::uuid();
        $movement->fill([
            'shop_id' => $shop->id,
            'batch_id' => $batchId,
            'product_id' => $productId,
            'delta_units' => $delta,
            'reason' => $reason,
            'ref_type' => 'bill',
            'ref_id' => $billId,
            'occurred_at' => now(),
            'created_by' => $user->id,
            'device_id' => $deviceId,
        ]);
        $movement->version = $shop->nextVersion();
        $movement->save();
    }

    /**
     * Recompute each batch's qty from its movements and give it a new
     * version so devices pull the new stock.
     *
     * @return list<array{batch_id: string, qty_units: int}>
     */
    private function refreshBatches(Shop $shop, Collection $batchIds): array
    {
        $out = [];
        foreach (Batch::withTrashed()->whereIn('id', $batchIds->all())->get() as $batch) {
            $batch->qty_units = (int) StockMovement::where('batch_id', $batch->id)->sum('delta_units');
            $batch->version = $shop->nextVersion();
            $batch->save();
            $out[] = ['batch_id' => $batch->id, 'qty_units' => (int) $batch->qty_units];
        }

        return $out;
    }

    // ---- checks (throw BillRefused) --------------------------------------

    private function checkAvailable(array $lines, Collection $batches, Collection $products): void
    {
        $today = now(self::TIMEZONE)->toDateString();
        $bad = [];
        foreach ($lines as $i => $line) {
            $batch = $batches[$line['batch_id']] ?? null;
            $product = $batch ? ($products[$batch->product_id] ?? null) : null;
            $reason = match (true) {
                ! $batch || ! $product => 'not_found',
                $batch->trashed() || $product->trashed() => 'deleted',
                $batch->expiry_date !== null && $batch->expiry_date->format('Y-m-d') < $today => 'expired',
                default => null,
            };
            if ($reason) {
                $bad[] = $this->lineRef($i, $line, $batch, $product) + [
                    'reason' => $reason,
                    'expiry_date' => $batch?->expiry_date?->format('Y-m-d'),
                ];
            }
        }
        if ($bad) {
            throw new BillRefused(422, [
                'message' => 'Some items can no longer be sold.',
                'error' => 'batch_unavailable',
                'lines' => $bad,
            ]);
        }
    }

    private function checkPrices(array $lines, Collection $batches, Collection $products): void
    {
        $stale = [];
        foreach ($lines as $i => $line) {
            $batch = $batches[$line['batch_id']];
            $priceChanged = (int) $batch->mrp_paise !== (int) $line['mrp_paise'];
            if ($priceChanged || (int) $batch->edit_version !== (int) $line['batch_version']) {
                $stale[] = $this->lineRef($i, $line, $batch, $products[$batch->product_id]) + [
                    'sent_mrp_paise' => (int) $line['mrp_paise'],
                    'mrp_paise' => (int) $batch->mrp_paise,
                    'batch_version' => (int) $batch->edit_version,
                    'price_changed' => $priceChanged,
                    'expiry_date' => $batch->expiry_date?->format('Y-m-d'),
                ];
            }
        }
        if ($stale) {
            throw new BillRefused(409, [
                'message' => 'Prices changed since this bill was started.',
                'error' => 'price_changed',
                'lines' => $stale,
            ]);
        }
    }

    /** @param  array<string, int>  $freed  units this bill already holds per batch (an edit gives them back) */
    private function checkStock(array $lines, Collection $batches, Collection $products, array $freed = []): void
    {
        $wanted = [];
        foreach ($lines as $line) {
            $wanted[$line['batch_id']] = ($wanted[$line['batch_id']] ?? 0) + (int) $line['qty_units'];
        }
        $short = [];
        foreach ($lines as $i => $line) {
            $batch = $batches[$line['batch_id']];
            $available = max(0, (int) $batch->qty_units + ($freed[$batch->id] ?? 0));
            if ($wanted[$batch->id] > $available) {
                $short[] = $this->lineRef($i, $line, $batch, $products[$batch->product_id]) + [
                    'requested_units' => $wanted[$batch->id],
                    'available_units' => $available,
                ];
            }
        }
        if ($short) {
            throw new BillRefused(422, [
                'message' => 'Not enough stock for some items.',
                'error' => 'insufficient_stock',
                'lines' => $short,
            ]);
        }
    }

    /**
     * The bill's prescription: required (patient name and address, doctor
     * and registration no.) when a line is a scheduled medicine, else none.
     */
    private function prescription(array $data, array $scheduled): array
    {
        $fields = ['rx_patient_name', 'rx_patient_address', 'rx_doctor_name', 'rx_doctor_reg_no', 'rx_number'];
        $rx = [];
        foreach ($fields as $f) {
            $v = trim((string) ($data[$f] ?? ''));
            $rx[$f] = $scheduled && $v !== '' ? $v : null;
        }
        if (! $scheduled) {
            return $rx;
        }
        $missing = array_values(array_filter(array_slice($fields, 0, 4), fn ($f) => $rx[$f] === null));
        if ($missing) {
            throw new BillRefused(422, [
                'message' => 'This bill has a prescription medicine. Fill in the patient and doctor details.',
                'error' => 'prescription_required',
                'missing' => $missing,
                'lines' => $scheduled,
            ]);
        }

        return $rx;
    }

    private function lineRef(int $index, array $line, ?Batch $batch, ?Product $product): array
    {
        return [
            'index' => $index,
            'batch_id' => $line['batch_id'],
            'name' => $product?->name,
            'batch_no' => $batch?->batch_no,
        ];
    }
}
