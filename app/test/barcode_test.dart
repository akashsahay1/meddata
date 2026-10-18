import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/domain/barcode.dart';

void main() {
  test('a GS1 code or link is kept as the EAN inside it, other codes as scanned', () {
    expect(scannedBarcode('(01)08901234567894(17)270630(10)B21265'), '8901234567894');
    expect(scannedBarcode('010890123456789417270630\u001d10B21265'), '8901234567894');
    expect(scannedBarcode(']d2010890123456789417270630'), '8901234567894');
    expect(scannedBarcode('https://id.gs1.org/01/08901234567894/10/B21265'), '8901234567894');
    expect(scannedBarcode('(01)18901234567891'), '18901234567891', reason: 'a GTIN-14 case code stays 14');
    expect(scannedBarcode(' 8901234567894 '), '8901234567894');
    expect(scannedBarcode('0123456789012'), '0123456789012', reason: 'a plain EAN starting 01 is not GS1');
    expect(scannedBarcode('https://brand.example/verify?id=X1'), 'https://brand.example/verify?id=X1');
  });

  test('codes compare without leading zeros or case', () {
    expect(barcodeKey('012345678905'), barcodeKey('0012345678905'));
    expect(barcodeKey('AbC-12'), 'abc-12');
    expect(barcodeKey('0000'), '');
  });
}
