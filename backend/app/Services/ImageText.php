<?php

namespace App\Services;

use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Process;
use Imagick;
use Throwable;

/**
 * The printed text of a photographed (or scanned) invoice page, read with
 * Tesseract OCR, line by line with the columns spaced out.
 *
 * The vision model sees a phone photo shrunk to ~1000 px, where a bill's
 * small print is a few pixels tall, so it guessed batch numbers and rates.
 * OCR reads the photo at full size and never makes up a character; the text
 * model then only sorts the text into columns, as for a PDF with text.
 *
 * Before reading: EXIF rotation applied, small photos enlarged (OCR wants
 * ~30 px letters), grey, the page turned upright (a bill photographed
 * sideways is common) and straightened.
 *
 * Needs `tesseract` (tesseract-ocr, with the eng and osd data) and
 * php-imagick; without them (available() false) the reader sends photos to
 * the vision model as before. extract() returns null for a photo with no
 * readable text.
 */
class ImageText
{
    /** Fewer letters and digits than this is not a bill (or not readable). */
    private const MIN_CHARS = 200;

    /** Long side the photo is enlarged to: the app sends up to 2576 px, WhatsApp copies 1280. */
    private const MIN_LONG_SIDE = 2600;

    /** Tesseract's own direction check is trusted from this confidence; below it, the page is read each way. */
    private const SURE_ORIENTATION = 2.0;

    private ?bool $available = null;

    public function available(): bool
    {
        return $this->available ??= extension_loaded('imagick')
            && Process::timeout(10)->run(['tesseract', '--version'])->successful();
    }

    public function extract(string $image): ?string
    {
        $dir = sys_get_temp_dir().'/invoice-ocr-'.bin2hex(random_bytes(6));
        @mkdir($dir);
        try {
            $page = $this->prepare($image);
            $path = "$dir/page.pgm";
            $page->writeImage($path);

            $turn = $this->uprightTurn($page, $path, $dir);
            if ($turn !== 0) {
                $page->rotateImage('white', $turn);
            }
            // Straighten a slightly tilted photo so each printed row stays one
            // line, corners filled white. On some photos Tesseract then finds
            // no text at all (a dim, shadowed one did): read it as it was.
            $straight = clone $page;
            $straight->setImageBackgroundColor('white');
            $straight->deskewImage(0.4 * Imagick::getQuantum());
            foreach ([$straight, $page] as $candidate) {
                $candidate->writeImage($path);
                $text = $this->read($path);
                if ($text !== null) {
                    return $text;
                }
            }

            return null;
        } catch (Throwable $e) {
            Log::warning('Invoice scan: could not OCR the photo: '.$e->getMessage());

            return null;
        } finally {
            array_map('unlink', glob("$dir/*") ?: []);
            @rmdir($dir);
        }
    }

    /** The page's text, columns spaced out; null when it has too little to be a bill. */
    private function read(string $path): ?string
    {
        $result = Process::timeout(120)->run(['tesseract', $path, '-', '--psm', '6', '-c', 'preserve_interword_spaces=1']);
        if ($result->failed()) {
            Log::warning('Invoice scan: tesseract failed: '.trim($result->errorOutput()));

            return null;
        }

        return preg_match_all('/[\p{L}\p{N}]/u', $result->output()) >= self::MIN_CHARS ? $result->output() : null;
    }

    private function prepare(string $image): Imagick
    {
        $page = new Imagick;
        $page->readImageBlob($image);
        $page->setIteratorIndex(0);
        $page->autoOrient();
        $page->setImagePage(0, 0, 0, 0);
        $long = max($page->getImageWidth(), $page->getImageHeight());
        if ($long < self::MIN_LONG_SIDE) {
            $scale = self::MIN_LONG_SIDE / $long;
            $page->resizeImage((int) round($page->getImageWidth() * $scale), (int) round($page->getImageHeight() * $scale), Imagick::FILTER_LANCZOS, 1);
        }
        $page->transformImageColorspace(Imagick::COLORSPACE_GRAY);
        // Uncompressed: a PNG of a 6 MP photo takes seconds to write.
        $page->setImageFormat('pgm');

        return $page;
    }

    /**
     * Degrees to turn the page clockwise so its text reads upright. Tesseract's
     * direction check when it is sure; else a square from the middle is read
     * each way round and the way with the most confidently read words wins.
     */
    private function uprightTurn(Imagick $page, string $path, string $dir): int
    {
        $osd = Process::timeout(60)->run(['tesseract', $path, '-', '--psm', '0'])->output();
        if (preg_match('/Rotate: (\d+)/', $osd, $turn) && preg_match('/Orientation confidence: ([\d.]+)/', $osd, $sure)
            && (float) $sure[1] >= self::SURE_ORIENTATION) {
            return (int) $turn[1];
        }

        $side = (int) (min($page->getImageWidth(), $page->getImageHeight()) * 0.6);
        $square = clone $page;
        $square->cropImage($side, $side, (int) (($page->getImageWidth() - $side) / 2), (int) (($page->getImageHeight() - $side) / 2));
        $square->setImagePage(0, 0, 0, 0);

        $best = [0, -1.0];
        foreach ([0, 90, 180, 270] as $degrees) {
            $try = clone $square;
            if ($degrees !== 0) {
                $try->rotateImage('white', $degrees);
            }
            $try->writeImage("$dir/turn$degrees.pgm");
            $score = $this->wordScore(Process::timeout(60)->run(['tesseract', "$dir/turn$degrees.pgm", '-', '--psm', '6', 'tsv'])->output());
            if ($score > $best[1]) {
                $best = [$degrees, $score];
            }
        }

        return $best[0];
    }

    /** Sum of Tesseract's confidence over the words of 3+ characters in its TSV output. */
    public function wordScore(string $tsv): float
    {
        $score = 0.0;
        foreach (explode("\n", $tsv) as $line) {
            $col = explode("\t", $line);
            if (count($col) === 12 && is_numeric($col[10]) && (float) $col[10] > 0 && mb_strlen(trim($col[11])) >= 3) {
                $score += (float) $col[10];
            }
        }

        return $score;
    }
}
