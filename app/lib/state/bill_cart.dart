import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/inr.dart';
import '../data/models/accounting.dart';
import '../data/models/bill.dart';
import '../domain/fefo.dart';
import '../domain/gst.dart';
import '../domain/pack_size.dart';
import '../services/billing_api.dart';

/// One medicine on the bill being made. Its quantity is split over the
/// product's batches FEFO (or starting from the batch the user picked).
class CartItem {
  CartItem({
    required this.productId,
    required this.name,
    required this.unit,
    this.packSize = 1,
    required this.qty,
    this.discountBp = 0,
    this.schedule,
  });

  final String productId;
  final String name;
  final String unit;

  /// Pieces per pack (tablets per strip); 1 when not set.
  final int packSize;

  /// Units (pieces) of the product on the bill.
  int qty;
  int discountBp;

  /// A discount in rupees (paise) on the whole item instead of a %; null
  /// when the discount is a %.
  int? discountPaise;

  /// The batch the user chose to sell from first (null = earliest expiry).
  String? pinnedBatchId;

  /// Prescription schedule (H, H1, X, NRx), or null.
  final String? schedule;
}

/// One line of the bill as it is sent: units of one batch.
class CartLine {
  const CartLine(this.item, this.batch, this.qty, this.gstRateBp, this.gst);

  final CartItem item;
  final SaleBatch batch;
  final int qty;
  final int gstRateBp;
  final GstLine gst;
}

enum AddOutcome { added, outOfStock, onlyExpired, notFound }

/// The bill being made at the counter. Prices are what the screen showed
/// when the medicine was added: they only change when the server says a
/// price is stale and the user accepts the new one, so a bill never goes
/// through at a price nobody saw. The totals preview uses the same maths as
/// the server ([GstMath]); the server's bill is the one that counts.
class BillCart extends ChangeNotifier {
  BillCart({required this.loadBatches, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  /// Reads a product's batches (from the device's inventory).
  final Future<List<SaleBatch>> Function(String productId) loadBatches;
  final DateTime Function() _clock;
  static const Uuid _uuid = Uuid();

  /// Idempotency key: the same id is sent until the server has answered
  /// (a retry after a lost response returns the bill instead of a second
  /// one). A fresh id only after a bill is made.
  String _billId = _uuid.v4();
  String get billId => _billId;

  ShopProfile? _shop;
  ShopProfile? get shop => _shop;
  set shop(ShopProfile? s) {
    _shop = s;
    notifyListeners();
  }

  final List<CartItem> items = <CartItem>[];
  final Map<String, List<SaleBatch>> _batches = <String, List<SaleBatch>>{};

  /// The customer's account (needed for a credit bill). Choosing one fills
  /// in the customer fields; they can still be changed for this bill.
  Party? party;

  String customerName = '';
  String customerPhone = '';
  String customerGstin = '';
  String customerAddress = '';

  /// The prescription, needed when a medicine is Schedule H/H1/X/NRx.
  String rxPatientName = '';
  String rxPatientAddress = '';
  String rxDoctorName = '';
  String rxDoctorRegNo = '';
  String rxNumber = '';

  /// Whether a medicine on the bill is sold only on prescription.
  bool get needsPrescription => items.any((CartItem i) => i.schedule != null);

  /// Place of supply chosen for the customer (null = from GSTIN / shop).
  String? customerStateCode;
  PaymentMode paymentMode = PaymentMode.cash;

  /// Money taken at the counter as typed; null = the whole total. Less
  /// than the total puts the rest on the customer's account.
  int? receivedPaise;

  /// What is taken now: nothing for Credit, else [receivedPaise] or all.
  int get received =>
      paymentMode == PaymentMode.credit ? 0 : (receivedPaise ?? totals.totalPaise);

  /// What goes on the customer's account.
  int get balance {
    final int left = totals.totalPaise - received;
    return left < 0 ? 0 : left;
  }

  DateTime get today => _clock();
  bool get isEmpty => items.isEmpty;

  /// Change customer/payment fields and refresh listeners.
  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  /// Choose (or clear, with null) the customer's account.
  void setParty(Party? p) {
    party = p;
    if (p != null) {
      customerName = p.name;
      customerPhone = p.phone ?? '';
      customerGstin = p.gstin ?? '';
      customerAddress = p.address ?? '';
      customerStateCode = p.gstin == null ? p.stateCode : null;
    }
    notifyListeners();
  }

  // ---- items ----------------------------------------------------------------

  /// Add [qty] units of a product (more of it if it's already on the bill).
  /// Without [qty]: one strip of a medicine sold by the strip (tablets with
  /// a pack size), as little as is left in stock; else one unit.
  Future<AddOutcome> addProduct(String productId, {int? qty}) async {
    for (final CartItem i in items) {
      if (i.productId == productId) {
        setQty(i, i.qty + (qty ?? _oneStep(i)));
        return AddOutcome.added;
      }
    }
    final List<SaleBatch> batches = await loadBatches(productId);
    if (batches.isEmpty) return AddOutcome.notFound;
    final List<SaleBatch> sellable = Fefo.sellable(batches, today);
    if (sellable.isEmpty) {
      return batches.any((SaleBatch b) => b.qty > 0)
          ? AddOutcome.onlyExpired
          : AddOutcome.outOfStock;
    }
    _batches[productId] = List<SaleBatch>.of(batches);
    final SaleBatch first = sellable.first;
    final CartItem item = CartItem(
      productId: productId,
      name: first.productName,
      unit: first.unit,
      packSize: first.packSize,
      qty: 1,
      discountBp: first.discountBp,
      schedule: first.schedule,
    );
    item.qty = qty ?? _oneStep(item);
    items.add(item);
    notifyListeners();
    return AddOutcome.added;
  }

  /// What one tap adds: a strip when the medicine is sold by the strip,
  /// but no more than the stock that can be sold; else one unit.
  int _oneStep(CartItem item) {
    if (!PackSize.applies(item.unit, item.packSize)) return 1;
    final int left = Fefo.sellable(_batches[item.productId] ?? const <SaleBatch>[], today)
            .fold(0, (int sum, SaleBatch b) => sum + b.qty) -
        (items.contains(item) ? item.qty : 0);
    return left <= 0 ? item.packSize : (left < item.packSize ? left : item.packSize);
  }

  void setQty(CartItem item, int qty) {
    item.qty = qty < 1 ? 1 : qty;
    notifyListeners();
  }

  /// A % discount (replaces a rupee one).
  void setDiscount(CartItem item, int bp) {
    item.discountBp = bp.clamp(0, 10000);
    item.discountPaise = null;
    notifyListeners();
  }

  /// A discount in rupees on the whole item (replaces a % one).
  void setRupeesOff(CartItem item, int paise) {
    item.discountBp = 0;
    item.discountPaise = paise < 0 ? 0 : paise;
    notifyListeners();
  }

  /// The item's price before any discount (all its batches).
  int grossOf(CartItem item) => allocation(item).takes.fold(
      0,
      (int sum, BatchTake t) =>
          sum + GstMath.roundDiv(t.batch.mrpPaise * t.qty, t.batch.pricePack));

  void pinBatch(CartItem item, String? batchId) {
    item.pinnedBatchId = batchId;
    notifyListeners();
  }

  void remove(CartItem item) {
    items.remove(item);
    _batches.remove(item.productId);
    notifyListeners();
  }

  /// All of the product's batches (incl. expired / empty), earliest first.
  List<SaleBatch> batchesOf(CartItem item) =>
      List<SaleBatch>.of(_batches[item.productId] ?? const <SaleBatch>[])
        ..sort((SaleBatch a, SaleBatch b) => a.expiryDate.compareTo(b.expiryDate));

  /// Units that can be sold from unexpired batches.
  int available(CartItem item) => Fefo.sellable(batchesOf(item), today)
      .fold(0, (int sum, SaleBatch b) => sum + b.qty);

  FefoAllocation allocation(CartItem item) => Fefo.allocate(
      batchesOf(item), item.qty,
      today: today, pinnedBatchId: item.pinnedBatchId);

  bool get hasShortfall => items.any((CartItem i) => !allocation(i).isComplete);

  // ---- tax ------------------------------------------------------------------

  int gstRateOf(SaleBatch b) => b.gstRateBp ?? _shop?.defaultGstRateBp ?? 500;

  /// Where the supply is taxed: the customer's state (chosen, or from the
  /// GSTIN), else the shop's own state.
  String? get placeOfSupply {
    if (customerStateCode != null) return customerStateCode;
    final String g = Gstin.normalize(customerGstin);
    if (Gstin.isValid(g)) return g.substring(0, 2);
    return _shop?.stateCode;
  }

  bool get isInterState {
    final String? home = _shop?.stateCode;
    final String? pos = placeOfSupply;
    return home != null && pos != null && pos != home;
  }

  List<CartLine> get lines {
    final bool inter = isInterState;
    final List<CartLine> out = <CartLine>[];
    for (final CartItem item in items) {
      final List<BatchTake> takes = allocation(item).takes;
      // A rupee discount is shared over the batches by their amount; the
      // last one takes what is left, so the shares add up exactly.
      final List<int>? shares = item.discountPaise == null
          ? null
          : _share(
              item.discountPaise!,
              <int>[
                for (final BatchTake t in takes)
                  GstMath.roundDiv(t.batch.mrpPaise * t.qty, t.batch.pricePack),
              ],
            );
      for (int i = 0; i < takes.length; i++) {
        final BatchTake take = takes[i];
        out.add(CartLine(
          item,
          take.batch,
          take.qty,
          gstRateOf(take.batch),
          GstMath.line(
            mrpPaise: take.batch.mrpPaise,
            qty: take.qty,
            discountBp: item.discountBp,
            discountPaise: shares?[i],
            gstRateBp: gstRateOf(take.batch),
            interState: inter,
            packSize: take.batch.pricePack,
          ),
        ));
      }
    }
    return out;
  }

  /// [total] split in proportion to [weights], the remainder on the last.
  static List<int> _share(int total, List<int> weights) {
    final int sum = weights.fold(0, (int a, int b) => a + b);
    if (weights.isEmpty) return const <int>[];
    final List<int> out = <int>[
      for (final int w in weights.take(weights.length - 1))
        sum == 0 ? 0 : GstMath.roundDiv(total * w, sum),
    ];
    return out..add(total - out.fold(0, (int a, int b) => a + b));
  }

  GstTotals get totals => GstMath.totals(lines.map((CartLine l) => l.gst));

  /// What stops the bill from being sent, or null if it can go.
  String? problem() {
    if (items.isEmpty) return 'Add at least one medicine.';
    for (final CartItem i in items) {
      if (!allocation(i).isComplete) {
        return 'Only ${available(i)} ${i.unit} of ${i.name} can be sold.';
      }
    }
    for (final CartItem i in items) {
      final int gross = grossOf(i);
      if ((i.discountPaise ?? 0) > gross) {
        return 'The discount on ${i.name} (${Inr.format(i.discountPaise!)}) '
            'is more than its price (${Inr.format(gross)}).';
      }
    }
    if (needsPrescription) {
      final List<String> missing = <String>[
        if (rxPatientName.trim().isEmpty) "patient's name",
        if (rxPatientAddress.trim().isEmpty) "patient's address",
        if (rxDoctorName.trim().isEmpty) "doctor's name",
        if (rxDoctorRegNo.trim().isEmpty) "doctor's registration number",
      ];
      if (missing.isNotEmpty) return 'Fill in the prescription: ${missing.join(', ')}.';
    }
    final String gstin = Gstin.normalize(customerGstin);
    if (gstin.isNotEmpty && !Gstin.isValid(gstin)) {
      return "The customer's GSTIN is not valid.";
    }
    final String phone = customerPhone.trim();
    if (phone.isNotEmpty && !RegExp(r'^[0-9+\-\s()]{6,20}$').hasMatch(phone)) {
      return "The customer's phone number is not valid.";
    }
    if (received > totals.totalPaise) {
      return 'The amount received is more than the bill total.';
    }
    if (paymentMode == PaymentMode.credit && party == null) {
      return "Choose the customer's account for a credit bill.";
    }
    if (balance > 0 && party == null) {
      return "Choose the customer's account for the ${Inr.format(balance)} still to pay.";
    }
    return null;
  }

  /// POST /bills body.
  Map<String, Object?> requestBody({String? deviceId}) {
    String? opt(String v) => v.trim().isEmpty ? null : v.trim();
    return <String, Object?>{
      'id': _billId,
      'device_id': deviceId,
      'payment_mode': paymentMode.name,
      if (paymentMode != PaymentMode.credit) 'received_paise': received,
      'party_id': party?.id,
      'customer_name': opt(customerName),
      'customer_phone': opt(customerPhone),
      'customer_gstin': opt(Gstin.normalize(customerGstin)),
      'customer_state_code': customerStateCode,
      'customer_address': opt(customerAddress),
      if (needsPrescription) ...<String, Object?>{
        'rx_patient_name': opt(rxPatientName),
        'rx_patient_address': opt(rxPatientAddress),
        'rx_doctor_name': opt(rxDoctorName),
        'rx_doctor_reg_no': opt(rxDoctorRegNo),
        'rx_number': opt(rxNumber),
      },
      'lines': <Map<String, Object?>>[
        for (final CartLine l in lines)
          <String, Object?>{
            'batch_id': l.batch.id,
            'qty_units': l.qty,
            'mrp_paise': l.batch.mrpPaise,
            'batch_version': l.batch.version,
            'discount_bp': l.item.discountBp,
            if (l.item.discountPaise != null) 'discount_paise': l.gst.discountPaise,
          },
      ],
    };
  }

  // ---- what the server said ----------------------------------------------------

  /// The user accepted the server's current prices (after a 409).
  void acceptPrices(List<StalePrice> stale) {
    for (final StalePrice s in stale) {
      _updateBatch(s.batchId, (SaleBatch b) => b.copyWith(mrpPaise: s.mrpPaise, version: s.version));
    }
    notifyListeners();
  }

  /// Stock is lower than this device thought (422): use what's left; the
  /// allocation spills over to the next batch where it can.
  void applyStock(List<StockShort> short) {
    for (final StockShort s in short) {
      _updateBatch(s.batchId, (SaleBatch b) => b.copyWith(qty: s.available));
    }
    notifyListeners();
  }

  /// Batches that can't be sold any more (expired, deleted).
  void dropBatches(Iterable<String> batchIds) {
    final Set<String> ids = batchIds.toSet();
    for (final List<SaleBatch> list in _batches.values) {
      list.removeWhere((SaleBatch b) => ids.contains(b.id));
    }
    for (final CartItem i in items) {
      if (ids.contains(i.pinnedBatchId)) i.pinnedBatchId = null;
    }
    notifyListeners();
  }

  /// Re-read batches this device hadn't synced yet (version 0) once the
  /// sync has given them their server version.
  Future<void> refreshUnsynced() async {
    for (final String productId in _batches.keys.toList()) {
      final List<SaleBatch> mine = _batches[productId]!;
      if (!mine.any((SaleBatch b) => b.version == 0)) continue;
      final Map<String, SaleBatch> fresh = <String, SaleBatch>{
        for (final SaleBatch b in await loadBatches(productId)) b.id: b,
      };
      _batches[productId] = <SaleBatch>[
        for (final SaleBatch b in mine)
          if (b.version == 0 && fresh[b.id] != null) fresh[b.id]! else b,
      ];
    }
    notifyListeners();
  }

  bool get hasUnsyncedBatches =>
      lines.any((CartLine l) => l.batch.version == 0);

  /// The bill being edited (null for a new bill).
  Bill? editing;

  /// Fill the cart from [bill] to edit it: its medicines with their
  /// quantities and discounts (sold from the batch it used first), customer,
  /// account and payment. Its own units count as available again, since the
  /// edit gives them back first.
  Future<void> loadBill(Bill bill) async {
    reset();
    editing = bill;
    final Map<String, int> held = <String, int>{};
    for (final BillItem i in bill.items) {
      held[i.batchId] = (held[i.batchId] ?? 0) + i.qty;
    }
    for (final BillItem line in bill.items) {
      final CartItem? same = items.where((CartItem c) => c.productId == line.productId).firstOrNull;
      // A line with money off but no % had its discount in rupees.
      final int? rupeesOff =
          line.discountBp == 0 && line.discountPaise > 0 ? line.discountPaise : null;
      if (same != null) {
        same.qty += line.qty;
        if (rupeesOff != null) same.discountPaise = (same.discountPaise ?? 0) + rupeesOff;
        continue;
      }
      final List<SaleBatch> batches = <SaleBatch>[
        for (final SaleBatch b in await loadBatches(line.productId))
          held[b.id] == null ? b : b.copyWith(qty: b.qty + held[b.id]!),
      ];
      _batches[line.productId] = batches;
      items.add(CartItem(
        productId: line.productId,
        name: line.name,
        unit: line.unit ?? '',
        packSize: line.packSize,
        qty: line.qty,
        discountBp: line.discountBp,
        schedule: line.schedule,
      )
        ..pinnedBatchId = line.batchId
        ..discountPaise = rupeesOff);
    }
    if (bill.partyId != null) {
      party = Party(id: bill.partyId!, type: PartyType.customer, name: bill.customerName ?? '');
    }
    customerName = bill.customerName ?? '';
    customerPhone = bill.customerPhone ?? '';
    customerGstin = bill.customerGstin ?? '';
    customerAddress = bill.customerAddress ?? '';
    customerStateCode = bill.customerGstin == null ? bill.customerStateCode : null;
    final Prescription? rx = bill.prescription;
    rxPatientName = rx?.patientName ?? '';
    rxPatientAddress = rx?.patientAddress ?? '';
    rxDoctorName = rx?.doctorName ?? '';
    rxDoctorRegNo = rx?.doctorRegNo ?? '';
    rxNumber = rx?.rxNumber ?? '';
    if (bill.paymentMode != PaymentMode.credit) {
      paymentMode = bill.paymentMode;
    } else if (bill.receivedPaise > 0) {
      paymentMode = bill.receivedMode ?? PaymentMode.cash;
      receivedPaise = bill.receivedPaise;
    } else {
      paymentMode = PaymentMode.credit;
    }
    notifyListeners();
  }

  /// Start a new bill.
  void reset() {
    items.clear();
    _batches.clear();
    customerName = customerPhone = customerGstin = customerAddress = '';
    rxPatientName = rxPatientAddress = rxDoctorName = rxDoctorRegNo = rxNumber = '';
    party = null;
    customerStateCode = null;
    paymentMode = PaymentMode.cash;
    receivedPaise = null;
    editing = null;
    _billId = _uuid.v4();
    notifyListeners();
  }

  void _updateBatch(String batchId, SaleBatch Function(SaleBatch) change) {
    for (final List<SaleBatch> list in _batches.values) {
      for (int i = 0; i < list.length; i++) {
        if (list[i].id == batchId) list[i] = change(list[i]);
      }
    }
  }
}
