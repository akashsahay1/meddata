import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/core/formatters.dart';
import 'package:medikabiz/data/models/medicine.dart';
import 'package:medikabiz/domain/product_stock.dart';
import 'package:medikabiz/presentation/screens/add_edit_medicine_screen.dart';
import 'package:medikabiz/presentation/screens/medicine_detail_screen.dart';

import '../support/finders.dart';
import 'package:medikabiz/theme/app_theme.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(loadAppFont);

  Future<TestApp> start(WidgetTester tester) async {
    usePhoneScreen(tester, height: 1400);
    final TestApp app = await TestApp.create();
    addTearDown(app.dispose);
    return app;
  }

  Future<void> save(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String button) =>
      answerDialog(tester, button);

  group('add medicine', () {
    testWidgets('name and quantity are required; nothing is saved without them',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));
      expect(find.text('Add Medicine'), findsOneWidget);

      await save(tester, 'Add medicine');
      expect(find.text('Required'), findsNWidgets(2));
      expect(app.medicines.productCount, 0);
      expect(find.byType(AddEditMedicineScreen), findsOneWidget);

      // Each error clears as soon as its field is filled in.
      await tester.enterText(fieldLabeled('Medicine name *'), 'Dolo 650');
      await tester.pump();
      expect(find.text('Required'), findsOneWidget);
      await tester.enterText(fieldLabeled('Quantity *'), '15');
      await tester.pump();
      expect(find.text('Required'), findsNothing);
    });

    testWidgets('saving adds the medicine with its first batch and closes',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Medicine name *'), ' Dolo 650 ');
      await tester.enterText(fieldLabeled('Brand'), 'Micro Labs');
      await tester.enterText(fieldLabeled('Batch / lot no.'), 'D1');
      await tester.enterText(fieldLabeled('Quantity *'), '15');
      await tester.enterText(fieldLabeled('Purchase price'), '18');
      await tester.enterText(fieldLabeled('Selling price (MRP)'), '30.50');
      await save(tester, 'Add medicine');

      expect(find.byType(AddEditMedicineScreen), findsNothing);
      final ProductStock p = app.medicines.products.single;
      expect(p.name, 'Dolo 650', reason: 'name is trimmed');
      expect(p.brand, 'Micro Labs');
      expect(p.totalQty, 15);
      expect(p.unit, 'Tablets');
      expect(p.category, 'Uncategorised');
      expect(p.lowStockThreshold, 10);
      final Medicine b = p.batches.single;
      expect(b.batchNo, 'D1');
      expect(b.sellingPrice, 30.5);
      expect(b.purchasePrice, 18);
      expect(b.mfgDate, isNull);
      expect(dateOnly(b.expiryDate), dateOnly(DateTime.now().add(const Duration(days: 365))),
          reason: 'expiry defaults to a year ahead');
    });

    testWidgets('the same name and batch again asks before adding a duplicate',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.addBatch('Dolo 650', batch: 'D1', qty: 10);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Medicine name *'), 'dolo  650');
      await tester.enterText(fieldLabeled('Batch / lot no.'), 'd1');
      await tester.enterText(fieldLabeled('Quantity *'), '5');
      await save(tester, 'Add medicine');
      expect(find.text('Possible duplicate'), findsOneWidget);
      await answer(tester, 'Cancel');
      expect(app.medicines.totalCount, 1);
      expect(find.byType(AddEditMedicineScreen), findsOneWidget);

      await save(tester, 'Add medicine');
      await answer(tester, 'Add anyway');
      expect(find.byType(AddEditMedicineScreen), findsNothing);
      expect(app.medicines.totalCount, 2);
    });
  });

  group('bought from', () {
    testWidgets('a stock entry records its supplier, picked from the synced list',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.medicines.rememberParty(id: 's-1', type: 'supplier', name: 'Shree Pharma');
      await app.medicines.rememberParty(id: 's-2', type: 'both', name: 'Agarwal Distributors');
      await app.medicines.rememberParty(id: 'c-1', type: 'customer', name: 'Ramesh Kumar');
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Medicine name *'), 'Dolo 650');
      await tester.enterText(fieldLabeled('Quantity *'), '15');
      await tester.ensureVisible(find.text('Bought from'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose supplier'));
      await tester.pumpAndSettle();
      // Suppliers only, by name; customers are not offered.
      expect(find.text('Agarwal Distributors'), findsOneWidget);
      expect(find.text('Ramesh Kumar'), findsNothing);
      expect(find.text('Add new supplier'), findsOneWidget);
      await tester.tap(find.text('Shree Pharma'));
      await tester.pumpAndSettle();
      expect(find.text('Shree Pharma'), findsOneWidget);
      await save(tester, 'Add medicine');

      final Medicine b = app.medicines.products.single.batches.single;
      expect(<Object?>[b.supplierId, b.supplierName], <Object?>['s-1', 'Shree Pharma']);
      await app.open(tester, MedicineDetailScreen(medicineId: b.id));
      expect(find.text('Bought from'), findsOneWidget);
      expect(find.text('Shree Pharma'), findsOneWidget);

      // Editing: the supplier shows, and can be cleared.
      await app.open(tester, AddEditMedicineScreen(existing: b, api: app.backend.api));
      await tester.ensureVisible(find.text('Bought from'));
      await tester.pumpAndSettle();
      expect(find.text('Shree Pharma'), findsOneWidget);
      await tester.tap(byTooltip('Clear bought from'));
      await tester.pumpAndSettle();
      await save(tester, 'Save changes');
      expect(app.medicines.products.single.batches.single.supplierId, isNull);
    });
  });

  testWidgets('a medicine can be marked Schedule H1', (WidgetTester tester) async {
    final TestApp app = await start(tester);
    await app.open(tester, AddEditMedicineScreen(api: app.backend.api));
    await tester.enterText(fieldLabeled('Medicine name *'), 'Alprax 0.25');
    await tester.enterText(fieldLabeled('Quantity *'), '15');
    await tester.ensureVisible(find.text('Not scheduled'));
    await tester.tap(find.text('Not scheduled'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schedule H1').last);
    await tester.pumpAndSettle();
    expect(find.text('Bills will ask for the patient and doctor.'), findsOneWidget);
    await save(tester, 'Add medicine');
    expect(app.medicines.products.single.batches.single.schedule, 'H1');
  });

  group('dates', () {
    testWidgets('manufacture date is at most today; expiry comes after it',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));
      expect(find.text('Not set'), findsOneWidget);

      await tester.tap(dateField('Manufacture date'));
      await tester.pumpAndSettle();
      DatePickerDialog picker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(picker.lastDate, day(0), reason: 'no future manufacture date');
      expect(picker.firstDate, DateTime(2000));
      await answer(tester, 'OK'); // picks today
      expect(find.text(Fmt.date(day(0))), findsOneWidget);

      // Expiry is typed as printed on the strip: MM/YY.
      await tester.tap(dateField('Expiry date *'));
      await tester.pumpAndSettle();
      expect(find.text('Expiry (month / year)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '0120');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text,
          '01/20', reason: 'the slash types itself');
      await answer(tester, 'OK');
      expect(find.text('Expiry must be after the manufacture date'), findsOneWidget);

      // A calendar is one tap away, starting the day after manufacture.
      await answer(tester, 'Pick a day');
      picker = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(picker.firstDate, day(1), reason: 'expiry after manufacture');
      // The calendar's Cancel (on top), then the month dialog's.
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await answer(tester, 'Cancel');

      await tester.tap(dateField('Expiry date *'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '08/28');
      await answer(tester, 'OK');
      expect(find.text(Fmt.date(DateTime(2028, 8, 31))), findsOneWidget,
          reason: 'a month expiry is its last day');
    });

    testWidgets('an expired batch can only get a manufacture date before expiry',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('ORS', expiresInDays: -10);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      await tester.tap(dateField('Manufacture date'));
      await tester.pumpAndSettle();
      final DatePickerDialog picker =
          tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(picker.lastDate, day(-11));
    });

    testWidgets('saving refuses a future manufacture date',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('ORS', qty: 8, mfg: day(3));
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      await tester.enterText(fieldLabeled('Quantity *'), '9');
      await save(tester, 'Save changes');
      expect(find.text("Manufacture date can't be in the future."),
          findsOneWidget);
      expect(find.byType(AddEditMedicineScreen), findsOneWidget);
      expect(app.medicines.findById(m.id)!.quantity, 8, reason: 'not saved');
    });

    testWidgets('saving refuses an expiry on or before the manufacture date',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m =
          await app.addBatch('ORS', expiresInDays: -5, mfg: day(-5));
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      await save(tester, 'Save changes');
      expect(find.text('Expiry date must be after the manufacture date.'),
          findsOneWidget);
      expect(find.byType(AddEditMedicineScreen), findsOneWidget);
    });

    testWidgets('a cleared manufacture date is saved as cleared',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('ORS', mfg: day(-30));
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));
      expect(find.text(Fmt.date(day(-30))), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.text('Not set'), findsOneWidget);
      await save(tester, 'Save changes');
      expect(find.byType(AddEditMedicineScreen), findsNothing);
      expect(app.medicines.findById(m.id)!.mfgDate, isNull);
    });
  });

  group('new batch of a medicine', () {
    testWidgets('keeps the product details and leaves the batch fields empty',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine dolo = await app.addBatch(
        'Dolo 650',
        brand: 'Micro Labs',
        category: 'Antipyretic (Fever)',
        unit: 'Strips',
        barcode: '8901234567890',
        lowStock: 5,
        mrp: 30,
        purchase: 18,
        batch: 'D1',
        qty: 15,
        mfg: day(-60),
        expiresInDays: 400,
      );
      await app.open(tester,
          AddEditMedicineScreen(newBatchOf: dolo, api: app.backend.api));
      expect(find.text('Add batch'), findsOneWidget);

      expect(fieldText(tester, 'Medicine name *'), 'Dolo 650');
      expect(fieldText(tester, 'Brand'), 'Micro Labs');
      expect(fieldText(tester, 'Barcode'), '8901234567890');
      expect(fieldText(tester, 'Low-stock at'), '5');
      expect(fieldText(tester, 'Purchase price'), '18.0');
      expect(fieldText(tester, 'Selling price (MRP)'), '30.0');
      expect(find.text('Strips'), findsOneWidget);
      expect(find.text('Antipyretic (Fever)'), findsOneWidget);

      expect(fieldText(tester, 'Batch / lot no.'), isEmpty);
      expect(fieldText(tester, 'Quantity *'), isEmpty);
      expect(find.text('Not set'), findsOneWidget, reason: 'no mfg date');
      expect(find.text(Fmt.date(dolo.expiryDate)), findsNothing,
          reason: "the old batch's expiry is not copied");

      await tester.enterText(fieldLabeled('Batch / lot no.'), 'D2');
      await tester.enterText(fieldLabeled('Quantity *'), '20');
      await save(tester, 'Add medicine');

      expect(find.byType(AddEditMedicineScreen), findsNothing);
      final ProductStock p = app.medicines.products.single;
      expect(p.batches.map((Medicine b) => b.batchNo), containsAll(<String>['D1', 'D2']));
      expect(p.totalQty, 35);
    });
  });

  group('edit medicine', () {
    testWidgets('shows the batch and saves changes to it',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('Dolo 650',
          batch: 'D1', qty: 15, mrp: 30, mfg: day(-30), expiresInDays: 300);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      expect(find.text('Edit Medicine'), findsOneWidget);
      expect(find.text('Delete medicine'), findsOneWidget);
      expect(fieldText(tester, 'Medicine name *'), 'Dolo 650');
      expect(fieldText(tester, 'Batch / lot no.'), 'D1');
      expect(fieldText(tester, 'Quantity *'), '15');
      expect(find.text(Fmt.date(day(-30))), findsOneWidget);
      expect(find.text(Fmt.date(day(300))), findsOneWidget);

      await tester.enterText(fieldLabeled('Quantity *'), '12');
      await tester.enterText(fieldLabeled('Selling price (MRP)'), '32.5');
      await save(tester, 'Save changes');

      expect(find.byType(AddEditMedicineScreen), findsNothing);
      final Medicine saved = app.medicines.findById(m.id)!;
      expect(saved.quantity, 12);
      expect(saved.sellingPrice, 32.5);
      expect(saved.batchNo, 'D1');
      expect(app.medicines.totalCount, 1, reason: 'edited, not added');
    });

    testWidgets('delete asks first and can be undone',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('Dolo 650', qty: 15);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      await save(tester, 'Delete medicine');
      expect(find.text('Delete medicine?'), findsOneWidget);
      await answer(tester, 'Delete');
      expect(find.byType(AddEditMedicineScreen), findsNothing);
      expect(app.medicines.productCount, 0);

      await save(tester, 'UNDO');
      expect(app.medicines.findById(m.id)!.quantity, 15);
    });
  });

  group('pack size', () {
    testWidgets('tablets per strip: stock as strips + loose, prices per strip',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));
      expect(find.text('Quantity *'), findsOneWidget);
      // Required fields carry a red star.
      for (final String name in <String>['Medicine name', 'Quantity', 'Expiry date']) {
        expect(starColor(tester, name), AppColors.statusRedInk, reason: name);
      }
      expect(find.text('Tablets per strip'), findsOneWidget,
          reason: 'the default unit counts pieces');

      await tester.enterText(fieldLabeled('Medicine name *'), 'Dolo 650');
      await tester.enterText(fieldLabeled('Tablets per strip'), '15');
      await tester.pump();
      expect(find.text('Quantity *'), findsNothing);
      expect(find.text('Stock is kept in tablets; 1 strip = 15 tablets'),
          findsOneWidget);

      // Neither strips nor loose: still required.
      await save(tester, 'Add medicine');
      expect(find.text('Required'), findsOneWidget);
      expect(app.medicines.productCount, 0);

      expect(fieldText(tester, 'Low-stock at (strips)'), '1',
          reason: 'the default 10 tablets, as whole strips (rounded up)');
      await tester.enterText(fieldLabeled('Low-stock at (strips)'), '4');
      await tester.enterText(fieldLabeled('Strips *'), '2');
      await tester.enterText(fieldLabeled('Loose tablets'), '3');
      await tester.pump();
      expect(find.text('= 33 tablets in stock'), findsOneWidget);
      await tester.enterText(fieldLabeled('Purchase price per strip'), '15');
      await tester.enterText(fieldLabeled('MRP per strip'), '30');
      await save(tester, 'Add medicine');

      expect(find.byType(AddEditMedicineScreen), findsNothing);
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.packSize, p.totalQty), ('Tablets', 15, 33));
      expect(p.lowStockThreshold, 60, reason: '4 strips, kept in tablets');
      final Medicine b = p.batches.single;
      expect(b.sellingPrice, 30, reason: 'stored per strip (PackSize.pricePack)');
      expect(b.purchasePrice, 15);
    });

    testWidgets('editing shows the stock and prices as strips; a change is saved in tablets',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('Dolo 650',
          qty: 63, packSize: 10, mrp: 25, purchase: 18);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      expect(fieldText(tester, 'Tablets per strip'), '10');
      expect(fieldText(tester, 'Low-stock at (strips)'), '1', reason: '10 tablets');
      expect(fieldText(tester, 'Strips *'), '6');
      expect(fieldText(tester, 'Loose tablets'), '3');
      expect(fieldText(tester, 'MRP per strip'), '25.0', reason: 'as stored, per strip');
      expect(fieldText(tester, 'Purchase price per strip'), '18.0');
      expect(find.text('= 63 tablets in stock'), findsOneWidget);

      await tester.enterText(fieldLabeled('Strips *'), '5');
      await tester.enterText(fieldLabeled('Loose tablets'), '');
      await tester.pump();
      expect(find.text('= 50 tablets in stock'), findsOneWidget);
      await save(tester, 'Save changes');

      final Medicine saved = app.medicines.findById(m.id)!;
      expect((saved.quantity, saved.packSize), (50, 10));
      expect(saved.sellingPrice, 25, reason: 'unchanged, per strip');
      expect(saved.purchasePrice, 18);
    });

    testWidgets('clearing the pack size goes back to a plain quantity in tablets',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('Dolo 650',
          qty: 63, packSize: 10, mrp: 25, purchase: 18);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));

      await tester.enterText(fieldLabeled('Tablets per strip'), '');
      await tester.pump();
      expect(fieldText(tester, 'Quantity *'), '63');
      expect(fieldText(tester, 'Low-stock at'), '10');
      expect(fieldText(tester, 'Selling price (MRP)'), '2.50');
      expect(fieldText(tester, 'Purchase price'), '1.80');
      expect(find.text('Strips *'), findsNothing);

      // And back: the same numbers, as strips again.
      await tester.enterText(fieldLabeled('Tablets per strip'), '6');
      await tester.pump();
      expect(fieldText(tester, 'Strips *'), '10');
      expect(fieldText(tester, 'Loose tablets'), '3');
      expect(fieldText(tester, 'MRP per strip'), '15');
      expect(find.text('= 63 tablets in stock'), findsOneWidget);
    });

    testWidgets('a strip-counted medicine has no pack size field',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine m = await app.addBatch('Dolo 650', unit: 'Strips', qty: 7);
      await app.open(
          tester, AddEditMedicineScreen(existing: m, api: app.backend.api));
      expect(find.text('Tablets per strip'), findsNothing);
      expect(find.textContaining('per strip'), findsNothing);
      expect(fieldText(tester, 'Quantity *'), '7');
    });
  });

  group('changing the unit of a medicine in stock', () {
    Future<void> pickUnit(WidgetTester tester, String from, String to) async {
      await tester.tap(find.text(from).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    testWidgets('Strips to Tablets asks, then converts every batch',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine a = await app.addBatch('Dolo 650',
          unit: 'Strips', packSize: 15, batch: 'D1', qty: 12, mrp: 30);
      await app.addBatch('Dolo 650',
          unit: 'Strips', packSize: 15, batch: 'D2', qty: 4, mrp: 30);
      await app.open(
          tester, AddEditMedicineScreen(existing: a, api: app.backend.api));

      await pickUnit(tester, 'Strips', 'Tablets');
      expect(fieldText(tester, 'Tablets per strip'), '15');
      expect(fieldText(tester, 'Strips *'), '12', reason: 'still 12 strips');
      expect(fieldText(tester, 'MRP per strip'), '30.0',
          reason: 'a strip price stays the strip price');
      await save(tester, 'Save changes');

      expect(find.text('Count Dolo 650 in Tablets?'), findsOneWidget);
      expect(
          find.text('It has 16 strips in stock across 2 batches. At 15 '
              'tablets a strip, that becomes 240 tablets. Prices stay per strip.'),
          findsOneWidget);
      await answer(tester, 'Convert stock');

      expect(find.byType(AddEditMedicineScreen), findsNothing);
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.packSize, p.totalQty), ('Tablets', 15, 240));
      expect(p.batches.map((Medicine b) => (b.batchNo, b.quantity)),
          containsAll(<(String, int)>[('D1', 180), ('D2', 60)]));
      expect(p.batches.every((Medicine b) => b.sellingPrice == 30), isTrue);
    });

    testWidgets('Tablets to Strips is refused while a batch has loose tablets',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine a = await app.addBatch('Okacet 10',
          packSize: 10, batch: 'O1', qty: 30, mrp: 19);
      await app.addBatch('Okacet 10', packSize: 10, batch: 'O2', qty: 25, mrp: 19);
      await app.open(
          tester, AddEditMedicineScreen(existing: a, api: app.backend.api));

      await pickUnit(tester, 'Tablets', 'Strips');
      await save(tester, 'Save changes');
      expect(find.text("Can't count Okacet 10 in strips yet"), findsOneWidget);
      expect(find.textContaining('Batch O2 has 2 strips + 5 tablets'), findsOneWidget);
      await answer(tester, 'OK');
      expect(find.byType(AddEditMedicineScreen), findsOneWidget);
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.totalQty), ('Tablets', 55), reason: 'nothing changed');
    });

    testWidgets('Tablets to Strips in whole strips converts; Cancel keeps it',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine a = await app.addBatch('Okacet 10',
          packSize: 10, batch: 'O1', qty: 30, mrp: 19);
      await app.addBatch('Okacet 10', packSize: 10, batch: 'O2', qty: 20, mrp: 19);
      await app.open(
          tester, AddEditMedicineScreen(existing: a, api: app.backend.api));

      await pickUnit(tester, 'Tablets', 'Strips');
      await save(tester, 'Save changes');
      expect(find.text('Count Okacet 10 in Strips?'), findsOneWidget);
      await answer(tester, 'Cancel');
      expect(app.medicines.products.single.unit, 'Tablets');

      await save(tester, 'Save changes');
      await answer(tester, 'Convert stock');
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.totalQty), ('Strips', 5));
      expect(p.batches.map((Medicine b) => b.quantity), containsAll(<int>[3, 2]));
    });

    testWidgets('no stock, or Tablets to Capsules: no question',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      final Medicine a = await app.addBatch('Becosules', qty: 20, packSize: 20);
      await app.open(
          tester, AddEditMedicineScreen(existing: a, api: app.backend.api));
      await pickUnit(tester, 'Tablets', 'Capsules');
      await save(tester, 'Save changes');
      expect(find.byType(AddEditMedicineScreen), findsNothing);
      expect((app.medicines.products.single.unit, app.medicines.products.single.totalQty),
          ('Capsules', 20));
    });
  });

  group('barcode and catalog', () {
    testWidgets('a barcode the shop already has offers a new batch of it',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.addBatch('Dolo 650', barcode: '8901234567890');
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Barcode'), '8901234567890');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Already in inventory'), findsOneWidget);
      await answer(tester, 'Add batch');

      expect(find.text('Add batch'), findsOneWidget, reason: 'header');
      expect(fieldText(tester, 'Medicine name *'), 'Dolo 650');
      expect(fieldText(tester, 'Quantity *'), isEmpty);
      expect(app.backend.requests, isEmpty, reason: 'found locally');
    });

    testWidgets('an unknown barcode is filled in from the master catalog',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Barcode'), '8901000000011');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(fieldText(tester, 'Medicine name *'), 'Paracetamol 500mg');
      expect(fieldText(tester, 'Brand'), 'GSK');
      expect(fieldText(tester, 'Selling price (MRP)'), '22.50');
      expect(find.text('Strips'), findsOneWidget, reason: 'unit normalised');

      // Counted in strips, so the "15 tablets" pack is kept but not asked
      // about; save and the medicine remembers it.
      expect(find.text('Tablets per strip'), findsNothing);
      await tester.enterText(fieldLabeled('Quantity *'), '4');
      await save(tester, 'Add medicine');
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.packSize, p.totalQty), ('Strips', 15, 4));
      expect(p.batches.single.sellingPrice, 22.5, reason: 'per strip');
    });

    testWidgets('a catalog medicine counted in tablets fills the pack size and keeps the pack price',
        (WidgetTester tester) async {
      usePhoneScreen(tester, height: 1400);
      final TestApp app = await TestApp.create(
        backend: FakeBackend(catalog: <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Zincovit',
            'manufacturer': 'Apex',
            'pack_size': 'strip of 15 tablets',
            'unit': 'Tablets',
            'price': 105,
            'barcode': '8901000000022',
          },
        ]),
      );
      addTearDown(app.dispose);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));
      await tester.enterText(fieldLabeled('Purchase price'), '5');
      await tester.enterText(fieldLabeled('Barcode'), '8901000000022');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(fieldText(tester, 'Tablets per strip'), '15');
      expect(fieldText(tester, 'MRP per strip'), '105.00',
          reason: 'the catalog price is for the strip');
      expect(fieldText(tester, 'Purchase price per strip'), '75',
          reason: 'what was typed per tablet, now per strip');
      await tester.enterText(fieldLabeled('Strips *'), '1');
      await save(tester, 'Add medicine');
      final ProductStock p = app.medicines.products.single;
      expect((p.unit, p.packSize, p.totalQty), ('Tablets', 15, 15));
      expect(p.batches.single.sellingPrice, 105, reason: 'the strip price');
      expect(p.batches.single.purchasePrice, 75);
    });

    testWidgets('typing a name suggests catalog medicines to fill in from',
        (WidgetTester tester) async {
      final TestApp app = await start(tester);
      await app.open(tester, AddEditMedicineScreen(api: app.backend.api));

      await tester.enterText(fieldLabeled('Medicine name *'), 'Pant');
      await tester.pump(const Duration(milliseconds: 300)); // debounce
      await tester.pumpAndSettle();
      expect(find.text('Alkem'), findsOneWidget);

      await tester.tap(find.text('Pantoprazole 40mg'));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'Medicine name *'), 'Pantoprazole 40mg');
      expect(fieldText(tester, 'Brand'), 'Alkem');
      expect(fieldText(tester, 'Selling price (MRP)'), '110.00');
    });
  });
}
