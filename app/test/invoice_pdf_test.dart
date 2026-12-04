import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/models/bill.dart';
import 'package:flutter/foundation.dart';
import 'package:medikabiz/services/invoice_pdf.dart';
import 'package:medikabiz/services/invoice_share.dart';
import 'package:pdf/pdf.dart';

import 'billing_api_test.dart' show sampleBill;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InvoiceFonts fonts;
  setUpAll(() async => fonts = await InvoiceFonts.load());

  String text(Uint8List pdf) => latin1.decode(pdf);

  test('the embedded invoice fonts have the rupee sign', () async {
    for (final String f in <String>['Regular', 'Bold']) {
      final ByteData data =
          await rootBundle.load('assets/fonts/pdf/GoogleSansFlex-$f.ttf');
      expect(TtfParser(data).charToGlyphIndexMap.containsKey(0x20B9), isTrue, reason: f);
    }
  });

  test('A4 tax invoice and 80 mm receipt render, with ₹ from the embedded font', () async {
    final Bill bill = Bill.fromJson(sampleBill());
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final Uint8List pdf =
          await InvoicePdf.build(bill, layout: layout, fonts: fonts, compress: false);
      final String raw = text(pdf);
      expect(raw.startsWith('%PDF'), isTrue);
      expect(raw, contains('GoogleSansFlex'), reason: '$layout embeds the app font');
      // The font's ToUnicode map lists every character used, ₹ included.
      expect(raw, contains('<20B9>'), reason: '$layout prints the rupee sign');
    }
    expect(InvoicePdf.fileName(bill, InvoiceLayout.a4), 'Invoice-MED-26-27-000042.pdf');
    expect(InvoicePdf.fileName(bill, InvoiceLayout.receipt80), 'Invoice-MED-26-27-000042-80mm.pdf');
  });

  test('every bill says Made with Medikabiz, linked to the website', () async {
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final Uint8List pdf = await InvoicePdf.build(Bill.fromJson(sampleBill()), layout: layout, fonts: fonts, compress: false);
      expect(text(pdf), contains('(https://www.medikabiz.com)'), reason: '$layout');
    }
    expect(InvoiceShare.summary(Bill.fromJson(sampleBill())), endsWith(InvoicePdf.madeWith));
  });

  test('a receipt is as long as the bill; a long A4 invoice runs over pages', () async {
    final Map<String, dynamic> long = sampleBill();
    final Map<String, dynamic> item = Map<String, dynamic>.from((long['items'] as List<dynamic>).first as Map);
    long['items'] = <Map<String, dynamic>>[
      for (int i = 1; i <= 70; i++) <String, dynamic>{...item, 'line_no': i, 'name': 'Medicine $i'},
    ];
    final Bill bill = Bill.fromJson(long);

    final String a4 = text(await InvoicePdf.build(bill, fonts: fonts, compress: false));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(a4).length, greaterThan(1));

    final String receipt = text(await InvoicePdf.build(bill,
        layout: InvoiceLayout.receipt80, fonts: fonts, compress: false));
    final RegExpMatch box = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)').firstMatch(receipt)!;
    expect(double.parse(box.group(1)!), closeTo(80 * PdfPageFormat.mm, 0.5));
    expect(double.parse(box.group(2)!), greaterThan(1000), reason: 'one long roll, not pages');

    // Printing gets that finite size (print dialogs can't take a roll).
    final (_, PdfPageFormat format) =
        await InvoicePdf.buildForPrint(bill, layout: InvoiceLayout.receipt80, fonts: fonts);
    expect(format.width, closeTo(80 * PdfPageFormat.mm, 0.5));
    expect(format.height, closeTo(double.parse(box.group(2)!), 0.5));
    final (_, PdfPageFormat a4Format) =
        await InvoicePdf.buildForPrint(bill, layout: InvoiceLayout.a4, fonts: fonts);
    expect(a4Format.height, PdfPageFormat.a4.height);
  });

  test('cancelled bills and shops without a GSTIN still print', () async {
    final Map<String, dynamic> raw = sampleBill(status: 'cancelled')
      ..['cancel_reason'] = 'Wrong medicine'
      ..['seller'] = <String, dynamic>{'name': 'Corner Chemist'};
    final Bill bill = Bill.fromJson(raw);
    expect(bill.seller.gstin, isNull);
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final Uint8List pdf = await InvoicePdf.build(bill, layout: layout, fonts: fonts);
      expect(pdf.length, greaterThan(1000));
    }
  });

  test('pharmacist, email and FSSAI print only when the shop filled them', () async {
    final Map<String, dynamic> raw = sampleBill();
    expect(Bill.fromJson(raw).seller.extraInvoiceLines, isEmpty);

    raw['seller'] = <String, dynamic>{
      ...raw['seller'] as Map<String, dynamic>,
      'email': 'shop@sahay.in',
      'pharmacist_name': 'Alok Sahay',
      'pharmacist_reg_no': 'MH/12345',
      'pharmacist_reg_date': '2019-06-01',
      'pharmacist_qualification': 'B.Pharm',
      'fssai_no': '11521999000012',
    };
    final Bill bill = Bill.fromJson(raw);
    expect(bill.seller.extraInvoiceLines, <String>[
      'FSSAI Lic. No.: 11521999000012',
      'Email: shop@sahay.in',
      'Pharmacist: Alok Sahay (B.Pharm)',
      'Reg. No.: MH/12345 dt. 01 Jun 2019',
    ]);
    final SellerDetails partial = SellerDetails.fromJson(<String, dynamic>{
      'name': 'Corner Chemist', 'pharmacist_qualification': 'D.Pharm', 'pharmacist_reg_date': '2020-01-31',
    });
    expect(partial.extraInvoiceLines, <String>['Pharmacist: D.Pharm', 'Reg. date: 31 Jan 2020']);

    // Both layouts carry the extra lines (one more text run each).
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final int plain = (await InvoicePdf.build(Bill.fromJson(sampleBill()), layout: layout, fonts: fonts, compress: false)).length;
      final int extra = (await InvoicePdf.build(bill, layout: layout, fonts: fonts, compress: false)).length;
      expect(extra, greaterThan(plain + 200), reason: '$layout');
    }
  });

  test('a prescription bill prints the patient and doctor on both layouts', () async {
    final Bill rx = Bill.fromJson(sampleBill()
      ..['prescription'] = <String, dynamic>{'patient_name': 'Sunita Devi', 'patient_address': 'Ward 4, Unnao',
        'doctor_name': 'Dr. R. K. Verma', 'doctor_reg_no': 'UPMC 45821'});
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final int plain = (await InvoicePdf.build(Bill.fromJson(sampleBill()), layout: layout, fonts: fonts, compress: false)).length;
      final int withRx = (await InvoicePdf.build(rx, layout: layout, fonts: fonts, compress: false)).length;
      expect(withRx, greaterThan(plain + 200), reason: '$layout');
    }
  });

  test('a part-paid bill prints Paid and Balance due on both layouts', () async {
    final Bill part = Bill.fromJson(sampleBill()
      ..['payment_mode'] = 'credit'
      ..['paid_paise'] = 10000
      ..['balance_paise'] = 26400);
    for (final InvoiceLayout layout in InvoiceLayout.values) {
      final int plain = (await InvoicePdf.build(Bill.fromJson(sampleBill()), layout: layout, fonts: fonts, compress: false)).length;
      final int due = (await InvoicePdf.build(part, layout: layout, fonts: fonts, compress: false)).length;
      expect(due, greaterThan(plain), reason: '$layout has the extra lines');
    }
  });

  test('Save PDF: a PC writes the invoice where the user picked', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final Directory dir = await Directory.systemTemp.createTemp('save-pdf');
    addTearDown(() => dir.delete(recursive: true));
    String? suggested;
    final String? where = await InvoiceShare.savePdf(Bill.fromJson(sampleBill()), InvoiceLayout.a4,
        pickPath: (String name) async => '${dir.path}/${suggested = name}');
    expect(suggested, 'Invoice-MED-26-27-000042.pdf');
    expect(where, '${dir.path}/Invoice-MED-26-27-000042.pdf');
    expect(latin1.decode(await File(where!).readAsBytes()).startsWith('%PDF'), isTrue);

    // Closing the dialog saves nothing.
    expect(await InvoiceShare.savePdf(Bill.fromJson(sampleBill()), InvoiceLayout.a4,
        pickPath: (_) async => null), isNull);
  });

  test('Save PDF on Android goes through the system Save dialog', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    MethodCall? call;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('medikabiz/files'), (MethodCall c) async {
      call = c;
      return 'Download/Invoice-MED-26-27-000042-80mm.pdf';
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('medikabiz/files'), null));

    final String? where = await InvoiceShare.savePdf(Bill.fromJson(sampleBill()), InvoiceLayout.receipt80);
    debugDefaultTargetPlatformOverride = null;
    expect(where, 'Download/Invoice-MED-26-27-000042-80mm.pdf');
    expect(call!.method, 'saveFile');
    final Map<Object?, Object?> args = call!.arguments as Map<Object?, Object?>;
    expect(args['name'], 'Invoice-MED-26-27-000042-80mm.pdf');
    expect(args['mimeType'], 'application/pdf');
    expect(latin1.decode(args['bytes']! as Uint8List).startsWith('%PDF'), isTrue);
  });
}
