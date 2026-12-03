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

    /**
     * A bill printed in a real font (the app's invoice font), at the size a
     * phone photo of an A4 bill has, then turned [$degrees] clockwise.
     * ponytail: GD's pixel font enlarged 3x was blobby enough that CI's older
     * tesseract misread digits even upright, which isn't what this tests.
     */
    private function photo(int $degrees): string
    {
        $font = base_path('tests/Fixtures/invoice-font.ttf');
        $img = imagecreatetruecolor(1860, 570);
        imagefill($img, 0, 0, imagecolorallocate($img, 255, 255, 255));
        $ink = imagecolorallocate($img, 20, 20, 20);
        foreach (self::LINES as $i => $line) {
            imagettftext($img, 26, 0, 36, 70 + $i * 72, $ink, $font, $line);
        }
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
