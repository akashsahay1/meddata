/// Barcodes as scanned, made comparable.
///
/// Indian medicine packs carry a plain EAN-13 and, more and more, a QR or
/// GS1 DataMatrix code that holds the same product number (GTIN) together
/// with the batch and expiry, or a web link with it. Taken as a whole, those
/// never matched the medicine's barcode: every scan said "new barcode".
library;

final RegExp _symbology = RegExp(r'^\][A-Za-z]\d');
final RegExp _bracketed = RegExp(r'\(01\)\s*(\d{14})');
final RegExp _elementString = RegExp(r'^01(\d{14})');
final RegExp _digitalLink = RegExp(r'/01/(\d{14})(?:[/?#]|$)');
final RegExp _digits = RegExp(r'^\d+$');

/// The code to keep for a scan: the GTIN inside a GS1 code or link (as the
/// 13-digit EAN when it has one), else the code as scanned.
String scannedBarcode(String raw) {
  final String code = raw.trim().replaceFirst(_symbology, '');
  final String? gtin = (_bracketed.firstMatch(code) ??
          (code.length > 16 ? _elementString.firstMatch(code) : null) ??
          _digitalLink.firstMatch(code))
      ?.group(1);
  if (gtin == null) return code;
  return gtin.startsWith('0') ? gtin.substring(1) : gtin;
}

/// What two barcodes are compared by: number codes without leading zeros
/// (UPC-A 012345678905 is EAN-13 0012345678905), other codes ignoring case.
String barcodeKey(String code) {
  final String c = scannedBarcode(code);
  if (_digits.hasMatch(c)) return c.replaceFirst(RegExp(r'^0+'), '');
  return c.toLowerCase();
}
