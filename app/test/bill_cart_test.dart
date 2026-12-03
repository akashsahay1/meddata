import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/models/accounting.dart';
import 'package:medikabiz/data/models/bill.dart';
import 'package:medikabiz/domain/fefo.dart';
import 'package:medikabiz/domain/gst.dart';
import 'package:medikabiz/services/billing_api.dart';
import 'package:medikabiz/state/bill_cart.dart';

void main() {
  final DateTime today = DateTime(2026, 10, 5);

  SaleBatch b(String id, String product, DateTime expiry, int qty,
          {int mrp = 3000, int version = 7, int? gst = 500, int discount = 0, String? schedule}) =>
      SaleBatch(
        id: id,
        productId: product,
        productName: product == 'dolo' ? 'Dolo 650' : product == 'tabs' ? 'Zincovit' : 'Cough Syrup',
        // Zincovit is counted in tablets, priced per strip of 15.
        unit: product.startsWith('tabs') ? 'Tablets' : 'Strips',
        packSize: product.startsWith('tabs') ? 15 : 1,
        batchNo: id,
        expiryDate: expiry,
        mrpPaise: mrp,
        version: version,
        qty: qty,
        gstRateBp: gst,
        discountBp: discount,
        schedule: schedule,
      );

  final Map<String, List<SaleBatch>> stock = <String, List<SaleBatch>>{
    'dolo': <SaleBatch>[
      b('D2', 'dolo', DateTime(2027, 6, 30), 20, mrp: 3200),
      b('D1', 'dolo', DateTime(2026, 12, 31), 3),
      b('DX', 'dolo', DateTime(2026, 9, 30), 50),
    ],
    'syrup': <SaleBatch>[b('S1', 'syrup', DateTime(2027, 1, 31), 10, mrp: 11250, gst: null, discount: 1000)],
    'old': <SaleBatch>[b('O1', 'old', DateTime(2025, 1, 1), 5)],
    'none': <SaleBatch>[b('N1', 'none', DateTime(2027, 1, 1), 0)],
    'tabs': <SaleBatch>[b('Z1', 'tabs', DateTime(2028, 1, 1), 100, mrp: 3550, gst: 1200)],
    'tabsfew': <SaleBatch>[b('F1', 'tabsfew', DateTime(2028, 1, 1), 7, mrp: 3550)],
    'alprax': <SaleBatch>[b('A1', 'alprax', DateTime(2028, 1, 1), 30, schedule: 'H1')],
  };

  BillCart cart() => BillCart(
        loadBatches: (String id) async => stock[id] ?? const <SaleBatch>[],
        clock: () => today,
      )..shop = const ShopProfile(name: 'Sahay Medicals', stateCode: '27', gstin: '27AAPFU0939F1ZV', defaultGstRateBp: 1200);

  test('adding a medicine takes the earliest unexpired batch, spilling over', () async {
    final BillCart c = cart();
    expect(await c.addProduct('dolo'), AddOutcome.added);
    expect(await c.addProduct('dolo', qty: 4), AddOutcome.added, reason: 'same medicine adds up');
    expect(c.items.single.qty, 5);
    expect(c.lines.map((CartLine l) => (l.batch.id, l.qty, l.batch.mrpPaise)),
        <(String, int, int)>[('D1', 3, 3000), ('D2', 2, 3200)]);
    expect(c.available(c.items.single), 23, reason: 'the expired batch does not count');
    expect(c.totals.totalPaise, 9000 + 6400);

    expect(await c.addProduct('old'), AddOutcome.onlyExpired);
    expect(await c.addProduct('none'), AddOutcome.outOfStock);
    expect(await c.addProduct('missing'), AddOutcome.notFound);
    expect(c.items, hasLength(1));
  });

  test('a medicine sold by the strip goes on the bill a strip at a time', () async {
    final BillCart c = cart();
    expect(await c.addProduct('tabs'), AddOutcome.added);
    expect(c.items.single.qty, 15, reason: 'one strip, not one tablet');
    await c.addProduct('tabs'); // scanned again
    expect(c.items.single.qty, 30);
    // Only 7 tablets left: as many as there are.
    await c.addProduct('tabsfew');
    expect(c.items.last.qty, 7);
    // Counted in strips (no pack): one at a time, as before.
    await c.addProduct('dolo');
    expect(c.items.last.qty, 1);
  });

  test('a medicine priced per strip is billed on the whole line, in tablets', () async {
    final BillCart c = cart();
    expect(await c.addProduct('tabs', qty: 23), AddOutcome.added);
    expect((c.items.single.unit, c.items.single.packSize), ('Tablets', 15),
        reason: 'the pack size comes with the batch, for strips + loose');
    // 35.50 a strip of 15: 23 tablets = 35.50 x 23 / 15 = 54.43, rounded once.
    expect(c.lines.single.gst.grossPaise, 5443);
    expect(c.totals.totalPaise, 5400, reason: 'rounded to the rupee');
    c.setQty(c.items.single, 30);
    expect(c.lines.single.gst.totalPaise, 7100, reason: 'two whole strips, exact');
    expect(c.requestBody()['lines'], <Map<String, Object?>>[
      <String, Object?>{'batch_id': 'Z1', 'qty_units': 30, 'mrp_paise': 3550, 'batch_version': 7, 'discount_bp': 0},
    ], reason: 'units and the strip MRP go to the server as they are');
  });

  test('tax uses the product rate or the shop default, and the customer state', () async {
    final BillCart c = cart();
    await c.addProduct('syrup');
    c.setQty(c.items.single, 3);
    // No product rate: the shop default (12%); the product's 10% discount.
    expect(c.lines.single.gstRateBp, 1200);
    expect(c.items.single.discountBp, 1000);
    GstTotals t = c.totals;
    expect(<int>[t.taxablePaise, t.cgstPaise, t.sgstPaise, t.igstPaise, t.totalPaise],
        <int>[27121, 1627, 1627, 0, 30400]);
    expect(c.isInterState, isFalse);

    c.update(() => c.customerGstin = '29aagcb7383j1z4');
    expect(c.placeOfSupply, '29');
    expect(c.isInterState, isTrue);
    t = c.totals;
    expect(<int>[t.taxablePaise, t.cgstPaise, t.igstPaise], <int>[27121, 0, 3254]);

    c.update(() => c.customerStateCode = '27');
    expect(c.isInterState, isFalse, reason: 'an explicit place of supply wins');
  });

  test('picking a batch, discounts and the request body', () async {
    final BillCart c = cart();
    await c.addProduct('dolo', qty: 2);
    final CartItem item = c.items.single;
    c.pinBatch(item, 'D2');
    c.setDiscount(item, 1000);
    c.update(() {
      c.paymentMode = PaymentMode.upi;
      c.customerName = ' Ramesh ';
      c.customerPhone = '98765 43210';
    });

    final Map<String, Object?> body = c.requestBody(deviceId: 'phone-1');
    expect(body['id'], c.billId);
    expect(body['payment_mode'], 'upi');
    expect(body['customer_name'], 'Ramesh');
    expect(body['customer_gstin'], isNull);
    expect(body['device_id'], 'phone-1');
    expect(body['lines'], <Map<String, Object?>>[
      <String, Object?>{'batch_id': 'D2', 'qty_units': 2, 'mrp_paise': 3200, 'batch_version': 7, 'discount_bp': 1000},
    ]);
  });

  test('a discount in rupees is split over the batches and adds up exactly', () async {
    final BillCart c = cart();
    await c.addProduct('dolo', qty: 5); // D1 3 x 30.00 + D2 2 x 32.00 = 154.00
    final CartItem item = c.items.single;
    c.setDiscount(item, 500);
    c.setRupeesOff(item, 1000);
    expect(<Object?>[item.discountBp, item.discountPaise], <Object?>[0, 1000],
        reason: 'a rupee discount replaces the %');

    // Shared by amount: 1000 x 90/154 = 584, the rest (416) on the last batch.
    expect(c.lines.map((CartLine l) => (l.batch.id, l.gst.discountPaise)), <(String, int)>[('D1', 584), ('D2', 416)]);
    expect(c.totals.discountPaise, 1000);
    expect(c.totals.totalPaise, 14400);
    expect((c.requestBody()['lines']! as List<Map<String, Object?>>).map((Map<String, Object?> l) => (l['discount_bp'], l['discount_paise'])),
        <(Object?, Object?)>[(0, 584), (0, 416)]);
    expect(c.problem(), isNull);

    // Fewer strips than the discount is worth: the bill can't go as it is.
    c.setQty(item, 1);
    c.setRupeesOff(item, 3500);
    expect(c.problem(), 'The discount on Dolo 650 (₹35.00) is more than its price (₹30.00).');

    // Back to a %: the rupees are gone.
    c.setDiscount(item, 1000);
    expect(<Object?>[item.discountBp, item.discountPaise], <Object?>[1000, null]);
    expect((c.requestBody()['lines']! as List<Map<String, Object?>>).single.containsKey('discount_paise'), isFalse);
  });

  test('editing a bill with a rupee discount brings it back in rupees', () async {
    final BillCart c = cart();
    await c.loadBill(Bill.fromJson(<String, dynamic>{
      'id': 'bill-9', 'invoice_no': 'X', 'bill_date': '2026-10-05', 'payment_mode': 'cash', 'total_paise': 14400,
      'items': <Map<String, dynamic>>[
        <String, dynamic>{'line_no': 1, 'product_id': 'dolo', 'batch_id': 'D1', 'name': 'Dolo 650', 'unit': 'Strips',
          'qty_units': 3, 'mrp_paise': 3000, 'discount_bp': 0, 'discount_paise': 584, 'total_paise': 8416},
        <String, dynamic>{'line_no': 2, 'product_id': 'dolo', 'batch_id': 'D2', 'name': 'Dolo 650', 'unit': 'Strips',
          'qty_units': 2, 'mrp_paise': 3200, 'discount_bp': 0, 'discount_paise': 416, 'total_paise': 5984},
      ],
    }));
    expect(<Object?>[c.items.single.discountBp, c.items.single.discountPaise], <Object?>[0, 1000]);
  });

  test('a prescription medicine needs the patient and doctor before the bill goes', () async {
    final BillCart c = cart();
    await c.addProduct('dolo');
    expect(c.needsPrescription, isFalse);
    expect(c.requestBody().keys.where((String k) => k.startsWith('rx_')), isEmpty);

    await c.addProduct('alprax');
    expect(c.needsPrescription, isTrue);
    expect(c.problem(), "Fill in the prescription: patient's name, patient's address, doctor's name, doctor's registration number.");
    c.update(() {
      c.rxPatientName = ' Sunita Devi ';
      c.rxPatientAddress = 'Ward 4, Unnao';
      c.rxDoctorName = 'Dr. R. K. Verma';
    });
    expect(c.problem(), "Fill in the prescription: doctor's registration number.");
    c.update(() => c.rxDoctorRegNo = 'UPMC 45821');
    expect(c.problem(), isNull);
    expect(c.requestBody(), allOf(
      containsPair('rx_patient_name', 'Sunita Devi'),
      containsPair('rx_doctor_reg_no', 'UPMC 45821'),
      containsPair('rx_number', null),
    ));

    // Editing a bill brings its prescription back; a new bill starts empty.
    await c.loadBill(Bill.fromJson(<String, dynamic>{
      'id': 'b-rx', 'invoice_no': 'X', 'bill_date': '2026-10-05', 'payment_mode': 'cash', 'total_paise': 100,
      'prescription': <String, dynamic>{'patient_name': 'Mohan Lal', 'patient_address': 'Station Rd',
        'doctor_name': 'Dr. A. Khan', 'doctor_reg_no': 'UPMC 1102', 'rx_number': 'OPD-9'},
      'items': <Object>[]}));
    expect(<String>[c.rxPatientName, c.rxPatientAddress, c.rxDoctorName, c.rxDoctorRegNo, c.rxNumber],
        <String>['Mohan Lal', 'Station Rd', 'Dr. A. Khan', 'UPMC 1102', 'OPD-9']);
    c.reset();
    expect(c.rxPatientName, '');
  });

  test('what blocks a bill', () async {
    final BillCart c = cart();
    expect(c.problem(), 'Add at least one medicine.');
    await c.addProduct('dolo');
    expect(c.problem(), isNull);
    c.setQty(c.items.single, 30);
    expect(c.hasShortfall, isTrue);
    expect(c.problem(), contains('Only 23 Strips of Dolo 650'));
    c.setQty(c.items.single, 1);
    c.update(() => c.customerGstin = '27AAPFU0939F1ZX');
    expect(c.problem(), "The customer's GSTIN is not valid.");
    c.update(() {
      c.customerGstin = '';
      c.paymentMode = PaymentMode.credit;
    });
    // A credit bill goes on a customer's account; a typed name is not enough.
    c.update(() => c.customerName = 'Ramesh');
    expect(c.problem(), "Choose the customer's account for a credit bill.");
    c.setParty(const Party(
        id: 'p-1', type: PartyType.customer, name: 'Ramesh Kumar', phone: '9876543210', gstin: '29AABCU9603R1ZJ',
        stateCode: '29'));
    expect(c.problem(), isNull);
    // The party fills the customer fields and goes with the bill.
    expect((c.customerName, c.customerPhone, c.customerGstin, c.placeOfSupply), ('Ramesh Kumar', '9876543210', '29AABCU9603R1ZJ', '29'));
    expect(c.requestBody()['party_id'], 'p-1');
    c.reset();
    expect(c.party, isNull);
    expect(c.requestBody()['party_id'], isNull);
  });

  test('amount received: all by default, part paid puts the rest on the account', () async {
    final BillCart c = cart();
    await c.addProduct('dolo', qty: 2); // 6000
    expect((c.received, c.balance), (6000, 0));
    expect(c.requestBody()['received_paise'], 6000);

    c.update(() => c.receivedPaise = 2500);
    expect((c.received, c.balance), (2500, 3500));
    expect(c.problem(), "Choose the customer's account for the ₹35.00 still to pay.");
    c.setParty(const Party(id: 'p-1', type: PartyType.customer, name: 'Alok'));
    expect(c.problem(), isNull);
    expect(c.requestBody(), allOf(containsPair('payment_mode', 'cash'), containsPair('received_paise', 2500)));

    c.update(() => c.receivedPaise = 6001);
    expect(c.problem(), 'The amount received is more than the bill total.');

    // Credit: nothing taken now, no amount sent.
    c.update(() {
      c.receivedPaise = 2500;
      c.paymentMode = PaymentMode.credit;
    });
    expect((c.received, c.balance), (0, 6000));
    expect(c.requestBody().containsKey('received_paise'), isFalse);

    c.reset();
    expect(c.receivedPaise, isNull);
  });

  test('editing a bill fills the cart from it; its own units count as available', () async {
    final BillCart c = cart();
    final Bill bill = Bill.fromJson(<String, dynamic>{
      'id': 'bill-1', 'invoice_no': 'INV/26-27/000007', 'bill_date': '2026-10-05', 'status': 'final',
      'payment_mode': 'credit', 'party_id': 'p-1', 'customer_name': 'Alok', 'customer_phone': '9650645839',
      'customer_state_code': '29', 'total_paise': 15800, 'paid_paise': 5000, 'balance_paise': 10800,
      'received_paise': 5000, 'received_mode': 'upi', 'seller': <String, dynamic>{'name': 'Shop'},
      'items': <Map<String, dynamic>>[
        // Dolo spilled over two batches, starting from D1.
        <String, dynamic>{'line_no': 1, 'product_id': 'dolo', 'batch_id': 'D1', 'name': 'Dolo 650', 'unit': 'Strips',
          'qty_units': 3, 'mrp_paise': 3000, 'discount_bp': 500, 'total_paise': 8550},
        <String, dynamic>{'line_no': 2, 'product_id': 'dolo', 'batch_id': 'D2', 'name': 'Dolo 650', 'unit': 'Strips',
          'qty_units': 2, 'mrp_paise': 3200, 'discount_bp': 500, 'total_paise': 6080},
      ],
    });
    await c.loadBill(bill);
    expect(c.editing, same(bill));
    final CartItem item = c.items.single;
    expect(<Object?>[item.productId, item.qty, item.discountBp, item.pinnedBatchId], <Object?>['dolo', 5, 500, 'D1']);
    // Local stock D1 3 + D2 20; the bill's own 3 and 2 come back on top.
    expect(c.available(item), 28);
    expect(c.lines.map((CartLine l) => (l.batch.id, l.qty)), <(String, int)>[('D1', 5)]);
    expect(<Object?>[c.party?.id, c.customerName, c.customerPhone, c.customerStateCode], <Object?>['p-1', 'Alok', '9650645839', '29']);
    expect(<Object?>[c.paymentMode, c.receivedPaise], <Object?>[PaymentMode.upi, 5000]);
    expect(c.requestBody(), allOf(containsPair('received_paise', 5000), containsPair('party_id', 'p-1')));

    // A credit bill with nothing paid stays Credit; a paid one keeps its mode.
    await c.loadBill(Bill.fromJson(<String, dynamic>{
      'id': 'b2', 'invoice_no': 'X', 'bill_date': '2026-10-05', 'payment_mode': 'credit', 'total_paise': 100,
      'paid_paise': 0, 'balance_paise': 100, 'received_paise': 0, 'items': <Object>[]}));
    expect(<Object?>[c.paymentMode, c.receivedPaise], <Object?>[PaymentMode.credit, null]);
    await c.loadBill(Bill.fromJson(<String, dynamic>{'id': 'b3', 'invoice_no': 'Y', 'bill_date': '2026-10-05',
      'payment_mode': 'card', 'total_paise': 100, 'items': <Object>[]}));
    expect(<Object?>[c.paymentMode, c.receivedPaise, c.party], <Object?>[PaymentMode.card, null, null]);
  });

  test('server answers: new prices, less stock, unsellable batches', () async {
    final BillCart c = cart();
    await c.addProduct('dolo', qty: 5);
    final String id = c.billId;

    // 409: D1 is now ₹31 (version 9).
    c.acceptPrices(const <StalePrice>[
      StalePrice(index: 0, batchId: 'D1', name: 'Dolo 650', batchNo: 'D1',
          sentMrpPaise: 3000, mrpPaise: 3100, version: 9, priceChanged: true),
    ]);
    expect(c.lines.first.batch.mrpPaise, 3100);
    expect(c.requestBody()['lines'], contains(containsPair('batch_version', 9)));

    // 422: only 1 left in D1 -> 4 from D2.
    c.applyStock(const <StockShort>[
      StockShort(batchId: 'D1', name: 'Dolo 650', batchNo: 'D1', requested: 3, available: 1),
    ]);
    expect(c.lines.map((CartLine l) => (l.batch.id, l.qty)), <(String, int)>[('D1', 1), ('D2', 4)]);

    // 422: D1 was deleted elsewhere.
    c.pinBatch(c.items.single, 'D1');
    c.dropBatches(<String>['D1']);
    expect(c.items.single.pinnedBatchId, isNull);
    expect(c.lines.map((CartLine l) => (l.batch.id, l.qty)), <(String, int)>[('D2', 5)]);
    expect(c.billId, id, reason: 'the same bill id until a bill is made');

    c.reset();
    expect(c.isEmpty, isTrue);
    expect(c.billId, isNot(id));
  });

  test('batches not yet synced are re-read before billing', () async {
    int version = 0;
    final BillCart c = BillCart(
      loadBatches: (String id) async =>
          <SaleBatch>[b('NEW', 'dolo', DateTime(2027), 4, version: version)],
      clock: () => today,
    );
    await c.addProduct('dolo');
    expect(c.hasUnsyncedBatches, isTrue);
    version = 12; // the sync gave it a server version
    await c.refreshUnsynced();
    expect(c.hasUnsyncedBatches, isFalse);
    expect(c.lines.single.batch.version, 12);
  });
}
