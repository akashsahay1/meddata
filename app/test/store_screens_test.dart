// Renders the app's real screens over a sample shop to PNGs for the Play
// Store listing. Not a check: it only runs with
//   flutter test test/store_screens_test.dart --dart-define=STORE_SHOTS=<out dir>
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medikabiz/data/models/bill.dart';
import 'package:medikabiz/data/repositories/billing_repository.dart';
import 'package:medikabiz/presentation/screens/billing/bill_detail_screen.dart';
import 'package:medikabiz/presentation/screens/billing/new_bill_screen.dart';
import 'package:medikabiz/presentation/screens/invoice_scan_screen.dart';
import 'package:medikabiz/presentation/screens/main_shell.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/billing_api.dart';
import 'package:medikabiz/services/invoice_scan_service.dart';

import 'support/reports_fixture.dart';
import 'support/test_app.dart';

const String _out = String.fromEnvironment('STORE_SHOTS');

/// Every font the app bundles, Material icons included (tests draw boxes
/// without them).
Future<void> _loadAllFonts() async {
  final List<dynamic> manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final dynamic f in manifest) {
    final String family = (f['family'] as String).replaceFirst(RegExp(r'^packages/[^/]+/'), '');
    final FontLoader loader = FontLoader(family);
    for (final dynamic a in f['fonts'] as List<dynamic>) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
    if (family != f['family']) {
      final FontLoader full = FontLoader(f['family'] as String);
      for (final dynamic a in f['fonts'] as List<dynamic>) {
        full.addFont(rootBundle.load(a['asset'] as String));
      }
      await full.load();
    }
  }
}

Future<void> _seed(TestApp app) async {
  Future<void> b(String name, String brand, String cat, int qty, int days,
          double mrp, double cost,
          {String unit = 'Tablets', int pack = 1, String batch = ''}) =>
      app.addBatch(name,
          brand: brand,
          category: cat,
          qty: qty,
          expiresInDays: days,
          mrp: mrp,
          purchase: cost,
          unit: unit,
          packSize: pack,
          batch: batch,
          lowStock: pack > 1 ? pack * 3 : 10);
  await b('Dolo 650', 'Micro Labs', 'Pain Relief / Analgesic', 450, 420, 33.6, 24, pack: 15, batch: 'DL4521');
  await b('Pan 40', 'Alkem', 'Antacid / Gastro', 300, 380, 155, 108, pack: 15, batch: 'PN2207');
  await b('Azithral 500', 'Alembic', 'Antibiotic', 25, 25, 119.5, 85, pack: 5, batch: 'AZ0912');
  await b('Augmentin 625 Duo', 'GSK', 'Antibiotic', 60, 540, 223.4, 165, pack: 10, batch: 'AG7781');
  await b('Allegra 120', 'Sanofi', 'Anti-allergic', 20, 18, 215, 152, pack: 10, batch: 'AL3310');
  await b('Montair LC', 'Cipla', 'Anti-allergic', 150, 600, 245, 170, pack: 15, batch: 'MT5520');
  await b('Telma 40', 'Glenmark', 'Cardiac / BP', 8, 300, 228, 160, pack: 15, batch: 'TL1185');
  await b('Glycomet 500', 'USV', 'Diabetes', 400, 700, 32, 22, pack: 20, batch: 'GM8840');
  await b('Shelcal 500', 'Torrent', 'Vitamins & Supplements', 225, 365, 128, 90, pack: 15, batch: 'SC6602');
  await b('Benadryl Syrup', 'J&J', 'Cough & Cold', 4, 210, 135, 96, unit: 'Bottles', batch: 'BD2219');
  await b('Electral ORS', 'FDC', 'Rehydration', 0, 400, 22, 15, unit: 'Sachets', batch: 'EL0045');
  await b('Ecosprin 75', 'USV', 'Cardiac / BP', 280, -4, 5.6, 3.4, pack: 14, batch: 'EC9921');
}

Map<String, dynamic> _bill() {
  Map<String, dynamic> line(int no, String name, String unit, int pack,
          String batch, String exp, int qty, int mrp, int rate, int gstBp,
          int taxable, int tax, int total) =>
      <String, dynamic>{
        'line_no': no, 'product_id': 'p$no', 'batch_id': 'b$no', 'name': name,
        'hsn': '3004', 'unit': unit, 'pack_size': pack, 'batch_no': batch,
        'expiry_date': exp, 'qty_units': qty, 'mrp_paise': mrp,
        'rate_paise': rate, 'discount_bp': 0, 'discount_paise': 0,
        'gst_rate_bp': gstBp, 'taxable_paise': taxable,
        'cgst_paise': tax ~/ 2, 'sgst_paise': tax - tax ~/ 2, 'igst_paise': 0,
        'total_paise': total,
      };
  return <String, dynamic>{
    'id': 'bill-1',
    'invoice_no': 'SAH/26-27/000318',
    'fy': '26-27',
    'seq': 318,
    'bill_date': '2026-11-13',
    'created_at': '2026-11-13T11:42:00+05:30',
    'status': 'final',
    'payment_mode': 'upi',
    'customer_name': 'Rohit Sharma',
    'customer_phone': '98765 43210',
    'customer_gstin': null,
    'customer_state_code': '27',
    'customer_address': null,
    'place_of_supply': '27',
    'place_of_supply_name': 'Maharashtra',
    'is_inter_state': false,
    'seller': <String, dynamic>{
      'name': 'Sahay Medical Store',
      'legal_name': 'Sahay Medical Store',
      'address': '12 Station Road, Pune',
      'phone': '020 2612 3456',
      'gstin': '27AAPFU0939F1ZV',
      'state_code': '27',
      'drug_license_no': 'MH-PZ5-123456',
    },
    'subtotal_paise': 51270,
    'discount_paise': 0,
    'taxable_paise': 48829,
    'cgst_paise': 1221,
    'sgst_paise': 1220,
    'igst_paise': 0,
    'round_off_paise': 30,
    'total_paise': 51300,
    'cancelled_at': null,
    'cancel_reason': null,
    'items': <Map<String, dynamic>>[
      line(1, 'Dolo 650', 'Tablets', 15, 'DL4521', '2027-12-31', 30, 3360, 3200, 500, 6400, 320, 6720),
      line(2, 'Pan 40', 'Tablets', 15, 'PN2207', '2027-11-30', 15, 15500, 14762, 500, 14762, 738, 15500),
      line(3, 'Augmentin 625 Duo', 'Tablets', 10, 'AG7781', '2028-04-30', 10, 22340, 21276, 500, 21276, 1064, 22340),
      line(4, 'Shelcal 500', 'Tablets', 15, 'SC6602', '2027-11-30', 7, 12800, 12190, 500, 5689, 284, 5973),
    ],
    'tax_summary': <Map<String, dynamic>>[
      <String, dynamic>{'gst_rate_bp': 500, 'taxable_paise': 48829, 'cgst_paise': 1221, 'sgst_paise': 1220, 'igst_paise': 0},
    ],
  };
}

FakeBackend _server() => FakeBackend(responses: <String, Object?>{
      '/shops/current': <String, Object?>{
        'shop': <String, Object?>{
          'name': 'Sahay Medical Store',
          'legal_name': 'Sahay Medical Store',
          'gstin': '27AAPFU0939F1ZV',
          'state_code': '27',
          'address': '12 Station Road, Pune',
          'phone': '020 2612 3456',
          'drug_license_no': 'MH-PZ5-123456',
          'invoice_prefix': 'SAH',
          'default_gst_rate_bp': 500,
          'has_data': true,
        },
      },
    });

const InvoiceScan _scan = InvoiceScan(
  id: 7,
  status: 'done',
  result: <String, dynamic>{
    'supplier_name': 'Shree Ganesh Pharma Distributors',
    'invoice_no': 'SGP/26-27/004512',
    'invoice_date': '2026-11-12',
    'items': <Object>[
      <String, dynamic>{'product_name': 'DOLO 650 TAB', 'manufacturer': 'MICRO LABS', 'pack': "15's", 'batch_no': 'DL4602', 'expiry_date': '2028-03-31', 'quantity': 20, 'free_quantity': 2, 'mrp': 33.6, 'purchase_rate': 24},
      <String, dynamic>{'product_name': 'PAN 40 TAB', 'manufacturer': 'ALKEM', 'pack': "15's", 'batch_no': 'PN2290', 'expiry_date': '2028-01-31', 'quantity': 10, 'mrp': 155, 'purchase_rate': 108},
      <String, dynamic>{'product_name': 'MONTAIR LC TAB', 'manufacturer': 'CIPLA', 'pack': "15's", 'batch_no': 'MT5601', 'expiry_date': '2028-06-30', 'quantity': 10, 'mrp': 245, 'purchase_rate': 170},
      <String, dynamic>{'product_name': 'TELMA 40 TAB', 'manufacturer': 'GLENMARK', 'pack': "15's", 'batch_no': 'TL1240', 'expiry_date': '2028-02-29', 'quantity': 6, 'mrp': 228, 'purchase_rate': 160},
    ],
  },
);

ApiClient _reportsServer() => ApiClient(MockClient((http.Request r) async {
      Map<String, dynamic> bucket(int qty, int revenue, int cost, {int sales = 0}) =>
          <String, dynamic>{
            'qty_units': qty, 'revenue_paise': revenue, 'sales_paise': sales,
            'costed_revenue_paise': revenue, 'cost_paise': cost,
            'unknown_cost_qty_units': 0, 'unknown_cost_revenue_paise': 0,
            'profit_paise': revenue - cost,
            'margin_bp': ((revenue - cost) * 10000 / revenue).round(),
          };
      Map<String, dynamic> p(String id, String name, String cat, int q, int rev, int cost) =>
          bucket(q, rev, cost)..addAll(<String, dynamic>{'product_id': id, 'name': name, 'category': cat});
      return http.Response(
          jsonEncode(<String, dynamic>{
            'from': '2026-11-01',
            'to': '2026-11-13',
            'totals': bucket(2860, 18642000, 13419000, sales: 19574100)..['bills'] = 412,
            'by_day': <Map<String, dynamic>>[
              for (int d = 1; d <= 13; d++)
                bucket(180 + d * 7, 1180000 + (d * 53000) % 410000, 850000 + (d * 37000) % 290000)
                  ..['date'] = '2026-11-${d.toString().padLeft(2, '0')}',
            ],
            'by_product': <Map<String, dynamic>>[
              p('p1', 'Augmentin 625 Duo', 'Antibiotic', 310, 4136000, 3069000),
              p('p2', 'Montair LC', 'Anti-allergic', 420, 3920000, 2720000),
              p('p3', 'Pan 40', 'Antacid / Gastro', 520, 3070000, 2140000),
              p('p4', 'Dolo 650', 'Pain Relief / Analgesic', 900, 1920000, 1371000),
              p('p5', 'Shelcal 500', 'Vitamins & Supplements', 410, 1990000, 1400000),
            ],
            'by_category': <Map<String, dynamic>>[
              bucket(310, 4136000, 3069000)..['category'] = 'Antibiotic',
              bucket(420, 3920000, 2720000)..['category'] = 'Anti-allergic',
              bucket(520, 3070000, 2140000)..['category'] = 'Antacid / Gastro',
            ],
            'unknown_cost': <Map<String, dynamic>>[],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'});
    }));

void main() {
  if (_out.isEmpty) return;
  setUpAll(_loadAllFonts);

  final GlobalKey shot = GlobalKey();

  Future<TestApp> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360 * 3, 760 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final TestApp app = await TestApp.create(signedIn: true, backend: _server());
    addTearDown(app.dispose);
    await _seed(app);
    app.sync.lastSuccess = DateTime.now(); // the badge reads "Synced"
    return app;
  }

  Future<void> save(WidgetTester tester, String name) async {
    // Asset images decode on a real thread: load them, then draw again.
    await tester.runAsync(() async {
      for (final Element e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
    final RenderRepaintBoundary b =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final ui.Image img = await b.toImage(pixelRatio: 3);
      final ByteData? png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> show(WidgetTester tester, TestApp app, Widget screen, {String? tab}) async {
    await tester.pumpWidget(RepaintBoundary(key: shot, child: app.wrap(screen)));
    await tester.pumpAndSettle();
    if (tab != null) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('home', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app, const MainShell());
    await save(tester, 'home');
  });

  testWidgets('inventory', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app, const MainShell(), tab: 'Inventory');
    await save(tester, 'inventory');
  });

  testWidgets('alerts', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app, const MainShell(), tab: 'Alerts');
    await save(tester, 'alerts');
  });

  testWidgets('new bill', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app,
        NewBillScreen(api: BillingApi(app.backend.api), repository: BillingRepository(app.db)));
    for (final (String q, String name) in <(String, String)>[
      ('dolo', 'Dolo 650'),
      ('pan', 'Pan 40'),
      ('augm', 'Augmentin 625 Duo'),
    ]) {
      await tester.enterText(find.byType(TextField).first, q);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }
    await save(tester, 'new_bill');
  });

  testWidgets('bill detail', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app,
        BillDetailScreen(bill: Bill.fromJson(_bill()), justCreated: true, api: BillingApi(app.backend.api)));
    await save(tester, 'bill_detail');
  });

  testWidgets('supplier bill read', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await show(tester, app, const InvoiceScanScreen(initialScan: _scan));
    await save(tester, 'invoice_review');
  });

  testWidgets('reports', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    final ApiClient server = _reportsServer();
    final auth = await signedInAuth(app, server);
    await show(tester, app, signedInReports(auth, server, initialTab: 2));
    await save(tester, 'reports_profit');
    await tester.tap(find.text('Valuation'));
    await tester.pumpAndSettle();
    await save(tester, 'reports_valuation');
  });
}
