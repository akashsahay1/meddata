<?php

namespace Tests\Feature;

use App\Services\ImageText;
use Tests\TestCase;

/** Real OCR (needs tesseract and php-imagick; CI installs both). */
class ImageTextTest extends TestCase
{
    private const LINES = [
        'SHREE BALAJI PHARMA  GSTIN 09AUFPT6092C1ZC  INVOICE A001303',
        'SN  PRODUCT              BATCH      EXP    QTY  MRP     RATE',
        '1   DOLO 650 TAB         B21265     07/28  10   33.60   22.40',
        '2   ZEN RETARD 300 INTAS K2601216   04/29  20   51.00   38.60',
        '3   PREGA NEWS           B8HTZ151   05/29  10   60.00   14.50',
        '4   MANFORCE 100         CU2Z067    04/29  10   265.00  22.00',
        '5   HIMALAYA BABY OIL    15260036   05/29  3    150.00  108.00',
    ];

    protected function setUp(): void
    {
        parent::setUp();
        if (! app(ImageText::class)->available()) {
            $this->markTestSkipped('tesseract or php-imagick is not installed');
        }
    }

    /** A bill printed in GD's built-in font, enlarged like a phone photo, then turned [$degrees] clockwise. */
    private function photo(int $degrees): string
    {
        $img = imagecreatetruecolor(620, 190);
        imagefill($img, 0, 0, imagecolorallocate($img, 255, 255, 255));
        foreach (self::LINES as $i => $line) {
            imagestring($img, 5, 12, 12 + $i * 24, $line, imagecolorallocate($img, 20, 20, 20));
        }
        $img = imagescale($img, 620 * 3, 190 * 3, IMG_BICUBIC);
        if ($degrees !== 0) {
            $img = imagerotate($img, -$degrees, imagecolorallocate($img, 255, 255, 255));
        }
        ob_start();
        imagejpeg($img, null, 80);

        return (string) ob_get_clean();
    }

    public function test_a_bill_photographed_sideways_or_upside_down_is_read_upright(): void
    {
        foreach ([0, 90, 180, 270] as $degrees) {
            $text = app(ImageText::class)->extract($this->photo($degrees));

            $this->assertNotNull($text, "turned {$degrees}°");
            // On failure, show the whole text read (the default diff cuts it short).
            $missing = array_values(array_filter(['DOLO 650', 'B21265', 'K2601216', '38.60', 'MANFORCE 100'],
                fn ($printed) => ! str_contains($text, $printed)));
            $this->assertSame([], $missing, "turned {$degrees}°, read:\n{$text}");
        }
    }

    public function test_a_photo_without_text_gives_nothing(): void
    {
        $img = imagecreatetruecolor(1200, 900);
        imagefill($img, 0, 0, imagecolorallocate($img, 200, 200, 190));
        ob_start();
        imagejpeg($img);

        $this->assertNull(app(ImageText::class)->extract((string) ob_get_clean()));
    }
}
