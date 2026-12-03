import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/finders.dart' show byTooltip;
import 'package:medikabiz/data/models/medicine.dart';
import 'package:medikabiz/data/repositories/billing_repository.dart';
import 'package:medikabiz/data/repositories/medicine_repository.dart';
import 'package:medikabiz/domain/fefo.dart';
import 'package:medikabiz/presentation/screens/billing/new_bill_screen.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/auth_service.dart';
import 'package:medikabiz/services/billing_api.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:medikabiz/state/medicine_provider.dart';
import 'package:medikabiz/sync/sync_engine.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'billing_api_test.dart' show sampleBill;

final DateTime _expiry = DateTime(2030, 12, 31);

class _Meds extends MedicineRepository {
  _Meds({this.unit = 'Strips', this.packSize = 1, this.qty = 10});
  final String unit;
  final int packSize;
  final int qty;

  @override
  Future<List<Medicine>> getAll() async => <Medicine>[
        Medicine(
          id: 'B1',
          productId: 'P1',
          name: 'Dolo 650',
          brand: 'Micro Labs',
          batchNo: 'B1',
          quantity: qty,
          unit: unit,
          packSize: packSize,
          sellingPrice: 30,
          expiryDate: _expiry,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];
}

class _Batches extends BillingRepository {
  _Batches({this.unit = 'Strips', this.packSize = 1, this.qty = 10, this.schedule});
  final String unit;
  final int packSize;
  final int qty;
  final String? schedule;
  Map<String, int>? appliedStock;

  @override
  Future<List<SaleBatch>> batchesOf(String productId) async => <SaleBatch>[
        SaleBatch(
          id: 'B1',
          productId: 'P1',
          productName: 'Dolo 650',
          unit: unit,
          packSize: packSize,
          batchNo: 'B1',
          expiryDate: _expiry,
          mrpPaise: 3000,
          version: 7,
          qty: qty,
          gstRateBp: 500,
          schedule: schedule,
        ),
      ];

  @override
  Future<void> applyServerStock(Map<String, int> qtyByBatch) async => appliedStock = qtyByBatch;
}

/// The server: GET /shops/current, then scripted answers to POST /bills.
class _Server extends ApiClient {
  bool online = false;
  final List<({int status, Map<String, dynamic>? body})> answers =
      <({int status, Map<String, dynamic>? body})>[];
  final List<Map<String, dynamic>> sent = <Map<String, dynamic>>[];

  @override
  Future<({int status, Map<String, dynamic>? body})> currentShop(String token) async => online
      ? (status: 200, body: <String, dynamic>{
          'shop': <String, dynamic>{
            'name': 'Sahay Medicals', 'gstin': '27AAPFU0939F1ZV', 'state_code': '27',
            'address': '12 Station Road', 'default_gst_rate_bp': 500,
          },
        })
      : (status: 0, body: null);

  @override
  Future<({int status, Map<String, dynamic>? body})> postResult(String path, Map<String, dynamic> body,
      {String? token, Duration? timeout}) async {
    sent.add(body);
    return answers.removeAt(0);
  }
}

/// The token in memory: the real store is platform secure storage, which has
/// no implementation under `flutter test` (a read would never complete).
class _MemoryTokenStore implements TokenStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String token) async => value = token;

  @override
  Future<void> delete() async => value = null;
}

void main() {
  testWidgets('counter sale: offline gate, FEFO line, stale price, bill made', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'auth_token': 'tok', 'auth_email': 'a@b.c'});
    final AuthService auth =
        AuthService(SettingsService(), 'phone-1', null, _MemoryTokenStore());
    await auth.init();
    final MedicineProvider meds = MedicineProvider(_Meds());
    await meds.load();
    final SyncEngine sync = SyncEngine(tokenProvider: () => null, userKeyProvider: () => null);
    final _Server server = _Server();
    final _Batches batches = _Batches();

    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<AuthService>.value(value: auth),
        ChangeNotifierProvider<MedicineProvider>.value(value: meds),
        ChangeNotifierProvider<SyncEngine>.value(value: sync),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => NewBillScreen(api: BillingApi(server), repository: batches))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Offline: billing is blocked (inventory isn't).
    expect(find.text('Billing needs internet'), findsOneWidget);
    server.online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Billing needs internet'), findsNothing);

    // Search, add, one more.
    await tester.enterText(find.byType(TextField).first, 'dolo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dolo 650'));
    await tester.pumpAndSettle();
    expect(find.textContaining('B1 · Exp 12/30 · MRP ₹30.00 × 1'), findsOneWidget);
    await tester.tap(byTooltip('One more'));
    await tester.pumpAndSettle();
    expect(find.text('₹60.00'), findsWidgets);

    // The server says the price changed: "₹30.00 is now ₹32.00".
    server.answers.add((status: 409, body: <String, dynamic>{
      'error': 'price_changed',
      'lines': <Map<String, dynamic>>[
        <String, dynamic>{'index': 0, 'batch_id': 'B1', 'name': 'Dolo 650', 'batch_no': 'B1',
          'sent_mrp_paise': 3000, 'mrp_paise': 3200, 'batch_version': 9, 'price_changed': true},
      ],
    }));
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();
    expect(find.text('Dolo 650 (B1): ₹30.00 is now ₹32.00'), findsOneWidget);
    await tester.tap(find.text('Use new prices'));
    await tester.pumpAndSettle();
    expect(find.text('₹64.00'), findsWidgets);

    // Second try goes through with the accepted price and the same bill id.
    server.answers.add((status: 201, body: <String, dynamic>{
      'bill': sampleBill(),
      'batches': <Map<String, dynamic>>[<String, dynamic>{'batch_id': 'B1', 'qty_units': 8}],
      'replayed': false,
    }));
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();

    expect(server.sent, hasLength(2));
    expect(server.sent[1]['id'], server.sent[0]['id']);
    expect(server.sent[0]['lines'], <Map<String, Object?>>[
      <String, Object?>{'batch_id': 'B1', 'qty_units': 2, 'mrp_paise': 3000, 'batch_version': 7, 'discount_bp': 0},
    ]);
    expect((server.sent[1]['lines'] as List<dynamic>).single,
        containsPair('mrp_paise', 3200));
    expect((server.sent[1]['lines'] as List<dynamic>).single, containsPair('batch_version', 9));
    expect(server.sent[1]['device_id'], 'phone-1');
    expect(batches.appliedStock, <String, int>{'B1': 8});

    // The bill opens on top of the counter screen.
    expect(find.text('Bill saved. Stock updated on all devices.'), findsOneWidget);
    expect(find.text('MED/26-27/000042'), findsWidgets);

    // "New bill": back to the counter screen, empty, for the next customer.
    await tester.tap(find.text('New bill'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Search or scan to add medicines'), findsOneWidget);
    expect(find.text('Dolo 650'), findsNothing);

    // Leaving an empty bill goes straight back to where billing started.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
  testWidgets('quantity in tablets: − and + move a strip, a lakh total fits a phone', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{'auth_token': 'tok', 'auth_email': 'a@b.c'});
    final AuthService auth =
        AuthService(SettingsService(), 'phone-1', null, _MemoryTokenStore());
    await auth.init();
    // Dolo 650 counted in tablets, a strip of 15, priced ₹30 a strip.
    final MedicineProvider meds = MedicineProvider(_Meds(unit: 'Tablets', packSize: 15, qty: 99999));
    await meds.load();
    final SyncEngine sync = SyncEngine(tokenProvider: () => null, userKeyProvider: () => null);
    final _Server server = _Server()..online = true;
    final _Batches batches = _Batches(unit: 'Tablets', packSize: 15, qty: 99999);

    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<AuthService>.value(value: auth),
        ChangeNotifierProvider<MedicineProvider>.value(value: meds),
        ChangeNotifierProvider<SyncEngine>.value(value: sync),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => NewBillScreen(api: BillingApi(server), repository: batches))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'dolo');
    await tester.pumpAndSettle();
    expect(find.textContaining('99999 Tablets (6666 strips + 9 tablets) · MRP ₹30.00/strip'), findsOneWidget);
    await tester.tap(find.text('Dolo 650'));
    await tester.pumpAndSettle();
    expect(find.text('= 1 strip'), findsOneWidget, reason: 'a strip medicine starts at a strip');
    expect(find.textContaining('MRP ₹30.00/strip × 15'), findsOneWidget);

    final Finder qtyBox = find.descendant(
        of: find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == 'Quantity in tablets'),
        matching: find.byType(TextField));
    String qty() => tester.widget<TextField>(qtyBox).controller!.text;

    // + moves a whole strip.
    await tester.tap(byTooltip('One strip more'));
    await tester.pumpAndSettle();
    expect(qty(), '30');
    expect(find.text('= 2 strips'), findsOneWidget);
    expect(find.text('₹60.00'), findsWidgets);

    // Typing tablets: 24 reads as a strip and 9 loose.
    await tester.enterText(qtyBox, '24');
    await tester.pump();
    expect(find.text('= 1 strip + 9 tablets'), findsOneWidget);
    expect(find.textContaining('× 24'), findsOneWidget);
    expect(find.text('₹48.00'), findsWidgets, reason: '24 x 30 / 15');

    // From a part strip, − and + land on the full strips either side.
    await tester.tap(byTooltip('One strip more'));
    await tester.pump();
    expect(qty(), '30');
    await tester.enterText(qtyBox, '24');
    await tester.tap(byTooltip('One strip less'));
    await tester.pump();
    expect(qty(), '15');
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove)).onPressed, isNull,
        reason: 'one strip is the least − goes to');

    // An emptied box puts the quantity back when it loses focus.
    await tester.enterText(qtyBox, '');
    await tester.pump();
    expect(find.text('= 1 strip'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(qty(), '15');

    // On the computer, ↑ and ↓ in the box move a strip.
    await tester.tap(qtyBox);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(qty(), '30');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(qty(), '15');

    // A huge bill: the bottom bar keeps the total whole and on screen (an
    // overflow fails the test).
    await tester.enterText(qtyBox, '99999');
    await tester.pump();
    expect(find.text('₹1,99,998.00'), findsWidgets);
    expect(tester.getRect(find.text('Create bill')).right, lessThanOrEqualTo(360));
    await tester.enterText(qtyBox, '15');
    await tester.pump();

    // The discount dialog: a % of the MRP ...
    await tester.tap(find.text('Discount'));
    await tester.pumpAndSettle();
    expect(find.text('Discount'), findsWidgets);
    expect(find.text('% off MRP'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '10');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('10%'), findsOneWidget);
    expect(find.textContaining('10% off'), findsOneWidget);

    // ... or rupees off the line, never more than its price.
    await tester.tap(find.text('10%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('₹ off'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Price before discount'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '99999');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('More than the price'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '5');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('₹5.00'), findsOneWidget);
    expect(find.textContaining('₹5.00 off'), findsOneWidget);
  });

  testWidgets('a prescription medicine asks for the patient and doctor, and remembers them',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'auth_token': 'tok', 'auth_email': 'a@b.c'});
    final AuthService auth = AuthService(SettingsService(), 'phone-1', null, _MemoryTokenStore());
    await auth.init();
    final MedicineProvider meds = MedicineProvider(_Meds());
    await meds.load();
    final SyncEngine sync = SyncEngine(tokenProvider: () => null, userKeyProvider: () => null);
    final _Server server = _Server()..online = true;
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    Future<void> openBill() async {
      await tester.pumpWidget(MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<AuthService>.value(value: auth),
          ChangeNotifierProvider<MedicineProvider>.value(value: meds),
          ChangeNotifierProvider<SyncEngine>.value(value: sync),
        ],
        child: MaterialApp(
          key: UniqueKey(),
          home: NewBillScreen(api: BillingApi(server), repository: _Batches(schedule: 'H1')),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'dolo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dolo 650'));
      await tester.pumpAndSettle();
    }

    await openBill();
    // The line says it needs a prescription; the section appears.
    expect(find.textContaining('Rx H1'), findsOneWidget);
    expect(find.text('PRESCRIPTION'), findsOneWidget);
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Fill in the prescription'), findsWidgets);
    expect(server.sent, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, "Patient's name *"), 'Sunita Devi');
    await tester.enterText(find.widgetWithText(TextField, "Patient's address *"), 'Ward 4, Unnao');
    await tester.enterText(find.widgetWithText(TextField, "Doctor's name *"), 'Dr. R. K. Verma');
    await tester.enterText(find.widgetWithText(TextField, "Doctor's registration no. *"), 'UPMC 45821');
    server.answers.add((status: 201, body: <String, dynamic>{
      'bill': sampleBill(), 'batches': <Map<String, dynamic>>[], 'replayed': false,
    }));
    await tester.tap(find.text('Create bill'));
    await tester.pumpAndSettle();
    expect(server.sent.single, allOf(
      containsPair('rx_patient_name', 'Sunita Devi'),
      containsPair('rx_doctor_reg_no', 'UPMC 45821'),
    ));

    // Next bill: the doctor and patient are a tap away.
    await openBill();
    await tester.tap(find.widgetWithText(ActionChip, 'Dr. R. K. Verma'));
    await tester.tap(find.widgetWithText(ActionChip, 'Sunita Devi'));
    await tester.pump();
    final TextField reg = tester.widget<TextField>(find.widgetWithText(TextField, "Doctor's registration no. *"));
    expect(reg.controller!.text, 'UPMC 45821');
    final TextField address = tester.widget<TextField>(find.widgetWithText(TextField, "Patient's address *"));
    expect(address.controller!.text, 'Ward 4, Unnao');
  });
}
