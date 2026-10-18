<?php

namespace App\Console\Commands;

use App\Services\GroqInvoiceReader;
use App\Services\InvoiceReadException;
use Illuminate\Console\Command;

/**
 * Reads real supplier bills with the live reader and scores every field
 * against what is printed, so a change to the reading can be measured on
 * the photos shops actually send (dim, tilted, sideways, WhatsApp copies).
 *
 * Each bill is a photo or PDF with a NAME.truth.json beside it:
 *   {"supplier_gstin": "...", "invoice_no": "...", "invoice_date": "YYYY-MM-DD",
 *    "items": [[name, batch, "YYYY-MM" expiry, qty, mrp, rate, discount %, GST %, hsn], ...]}
 * The bills are shops' documents: keep them in storage/app/invoice-samples
 * (git-ignored), not in the repository. Calls the AI service for real.
 */
class EvaluateInvoiceReading extends Command
{
    protected $signature = 'invoices:evaluate {dir=storage/app/invoice-samples : Folder of bills with NAME.truth.json files}';

    protected $description = 'Read sample supplier bills and score each field against the printed values.';

    private const FIELDS = ['name', 'batch', 'expiry', 'qty', 'mrp', 'rate', 'discount', 'gst', 'hsn'];

    private const MIME = ['jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp', 'pdf' => 'application/pdf'];

    public function handle(GroqInvoiceReader $reader): int
    {
        $dir = rtrim((string) $this->argument('dir'), '/');
        $bills = glob("$dir/*.truth.json") ?: [];
        if ($bills === []) {
            $this->error("No NAME.truth.json files in $dir.");

            return self::FAILURE;
        }

        [$right, $all] = [0, 0];
        foreach ($bills as $truthFile) {
            $name = basename($truthFile, '.truth.json');
            $file = collect(array_keys(self::MIME))->map(fn ($ext) => "$dir/$name.$ext")->first(fn ($f) => is_file($f));
            if ($file === null) {
                $this->warn("$name: no photo or PDF beside the truth file.");

                continue;
            }
            $truth = json_decode((string) file_get_contents($truthFile), true);
            $started = microtime(true);
            try {
                $read = $reader->read((string) file_get_contents($file), self::MIME[strtolower(pathinfo($file, PATHINFO_EXTENSION))]);
            } catch (InvoiceReadException $e) {
                $this->error("$name: {$e->getMessage()}");
                $all += count($truth['items']) * count(self::FIELDS);

                continue;
            }
            [$ok, $wrong] = $this->score($truth, $read['data']);
            $right += array_sum($ok);
            $all += count($truth['items']) * count(self::FIELDS);

            $this->line(sprintf('%s: %d/%d lines, %d%% of fields right (%s, %.0fs)  %s', $name, count($read['data']['items']),
                count($truth['items']), 100 * array_sum($ok) / (count($truth['items']) * count(self::FIELDS)), $read['model'],
                microtime(true) - $started, collect($ok)->map(fn ($n, $f) => "$f $n")->implode(', ')));
            foreach ($wrong as $line) {
                $this->line("    $line");
            }
        }

        $this->info(sprintf('All bills: %d%% of fields right.', $all ? 100 * $right / $all : 0));

        return self::SUCCESS;
    }

    /** @return array{array<string,int>, list<string>} right count per field, and each wrong value */
    private function score(array $truth, array $data): array
    {
        $key = fn ($s) => strtoupper((string) preg_replace('/[^A-Za-z0-9]/', '', (string) $s));
        $same = fn ($want, $got) => $got !== null && abs((float) $want - (float) $got) < 0.011;
        $ok = array_fill_keys(self::FIELDS, 0);
        $wrong = [];

        foreach ($truth['items'] as [$name, $batch, $expiry, $qty, $mrp, $rate, $discount, $gst, $hsn]) {
            // The read line most like this one by name, so a missed line doesn't shift the rest.
            $line = collect($data['items'])->sortByDesc(function ($i) use ($key, $name) {
                similar_text($key($name), $key($i['product_name']), $percent);

                return $percent;
            })->first() ?? [];
            similar_text($key($name), $key($line['product_name'] ?? ''), $match);
            $got = [
                'name' => [$match >= 80, $line['product_name'] ?? null],
                'batch' => [$key($batch) === $key($line['batch_no'] ?? ''), $line['batch_no'] ?? null],
                'expiry' => [substr((string) ($line['expiry_date'] ?? ''), 0, 7) === $expiry, $line['expiry_date'] ?? null],
                'qty' => [$same($qty, $line['quantity'] ?? null), $line['quantity'] ?? null],
                'mrp' => [$same($mrp, $line['mrp'] ?? null) || ($mrp == 0 && ($line['mrp'] ?? null) === null), $line['mrp'] ?? null],
                'rate' => [$same($rate, $line['purchase_rate'] ?? null), $line['purchase_rate'] ?? null],
                'discount' => [$same($discount, $line['discount_percent'] ?? null) || ($discount == 0 && ($line['discount_percent'] ?? null) === null), $line['discount_percent'] ?? null],
                'gst' => [$same($gst, $line['gst_percent'] ?? null), $line['gst_percent'] ?? null],
                'hsn' => [$key($hsn) === $key($line['hsn'] ?? ''), $line['hsn'] ?? null],
            ];
            foreach ($got as $field => [$right, $value]) {
                $right ? $ok[$field]++ : $wrong[] = "$name: $field read as ".json_encode($value);
            }
        }

        return [$ok, $wrong];
    }
}
