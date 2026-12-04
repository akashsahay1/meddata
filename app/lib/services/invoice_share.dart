import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/inr.dart';
import '../data/models/bill.dart';
import 'invoice_pdf.dart';

/// Print an invoice, share its PDF (WhatsApp, email, ...), or open a
/// WhatsApp chat with the customer with a text summary of the bill.
class InvoiceShare {
  InvoiceShare._();

  /// The system print dialog (any printer, incl. 80 mm thermal ones, or
  /// "save as PDF").
  static Future<void> printPdf(Bill bill, InvoiceLayout layout) async {
    final InvoiceFonts fonts = await InvoiceFonts.load();
    final (Uint8List pdf, PdfPageFormat format) =
        await InvoicePdf.buildForPrint(bill, layout: layout, fonts: fonts);
    await Printing.layoutPdf(
      name: InvoicePdf.fileName(bill, layout),
      format: format,
      onLayout: (_) async => pdf,
    );
  }

  /// The share sheet with the invoice PDF attached.
  static Future<void> sharePdf(Bill bill, InvoiceLayout layout) async {
    final InvoiceFonts fonts = await InvoiceFonts.load();
    final Directory dir = await getTemporaryDirectory();
    final File file = File(p.join(dir.path, InvoicePdf.fileName(bill, layout)));
    await file.writeAsBytes(await InvoicePdf.build(bill, layout: layout, fonts: fonts));
    await SharePlus.instance.share(ShareParams(
      files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
      text: summary(bill),
      subject: 'Invoice ${bill.invoiceNo}',
    ));
  }

  static const MethodChannel _files = MethodChannel('medikabiz/files');

  /// Saves the invoice PDF on this device. A PC asks where (Save dialog) and
  /// writes the file; Android opens the system Save dialog (Downloads, Drive,
  /// ...; no storage permission). Returns where it went, or null when the
  /// user closed the dialog. [pickPath] replaces the PC dialog in tests.
  static Future<String?> savePdf(Bill bill, InvoiceLayout layout,
      {Future<String?> Function(String suggestedName)? pickPath}) async {
    final InvoiceFonts fonts = await InvoiceFonts.load();
    final String name = InvoicePdf.fileName(bill, layout);
    final Uint8List bytes = await InvoicePdf.build(bill, layout: layout, fonts: fonts);
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _files.invokeMethod<String>('saveFile', <String, Object>{
        'name': name,
        'mimeType': 'application/pdf',
        'bytes': bytes,
      });
    }
    final String? path = await (pickPath ?? _pickSavePath)(name);
    if (path == null) return null;
    await File(path).writeAsBytes(bytes);
    return path;
  }

  static Future<String?> _pickSavePath(String suggestedName) async {
    final FileSaveLocation? at = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'PDF', extensions: <String>['pdf'], mimeTypes: <String>['application/pdf'],
            uniformTypeIdentifiers: <String>['com.adobe.pdf']),
      ],
    );
    if (at == null) return null;
    return at.path.toLowerCase().endsWith('.pdf') ? at.path : '${at.path}.pdf';
  }

  /// Opens WhatsApp on the customer's number with [summary]; false when the
  /// bill has no usable phone number or WhatsApp can't be opened.
  static Future<bool> openWhatsApp(Bill bill) async {
    final Uri? uri = whatsAppUri(bill);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens a WhatsApp chat with [phone] (customer list); false when the
  /// number isn't usable or WhatsApp can't be opened.
  static Future<bool> openChat(String? phone) async {
    final String? number = whatsAppNumber(phone);
    if (number == null) return false;
    try {
      return await launchUrl(Uri.https('wa.me', '/$number'), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Uri? whatsAppUri(Bill bill) {
    final String? number = whatsAppNumber(bill.customerPhone);
    if (number == null) return null;
    return Uri.https('wa.me', '/$number', <String, String>{'text': summary(bill)});
  }

  /// Digits with country code for wa.me; a 10-digit number is Indian (+91).
  static String? whatsAppNumber(String? phone) {
    if (phone == null) return null;
    final String raw = phone.trim();
    String d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.startsWith('+')) {
      // Already international.
    } else if (d.startsWith('00')) {
      d = d.substring(2);
    } else if (d.length == 11 && d.startsWith('0')) {
      d = '91${d.substring(1)}';
    } else if (d.length == 10) {
      d = '91$d';
    }
    return d.length >= 11 && d.length <= 15 ? d : null;
  }

  /// Short text version of the bill for WhatsApp / the share sheet.
  static String summary(Bill bill) {
    final StringBuffer b = StringBuffer()
      ..writeln('*${bill.seller.displayName}*')
      ..writeln('Invoice ${bill.invoiceNo}');
    // A walk-in bill (no customer name) has no customer line.
    if (bill.customerName != null) {
      b.writeln('Customer: ${bill.customerName}'
          '${bill.customerPhone == null ? '' : ' (${bill.customerPhone})'}');
    }
    b
      ..writeln(DateFormat('dd MMM yyyy, hh:mm a').format(bill.createdAt ?? bill.billDate))
      ..writeln();
    const int shown = 15;
    for (final BillItem i in bill.items.take(shown)) {
      b.writeln('${i.name} x ${i.qty} = ${Inr.format(i.totalPaise)}');
    }
    if (bill.items.length > shown) b.writeln('+ ${bill.items.length - shown} more');
    b
      ..writeln()
      ..writeln('*Total: ${Inr.format(bill.totalPaise)}* (${bill.paymentLabel})');
    for (final (String k, String v) in bill.balanceLines) {
      b.writeln('$k: $v');
    }
    if (bill.isCancelled) b.writeln('This bill was cancelled.');
    b
      ..writeln('Thank you!')
      ..write(InvoicePdf.madeWith);
    return b.toString();
  }
}
