/// One Schedule H / H1 / X / NRx line sold, with the bill's prescription
/// (GET /prescription-register).
class RxEntry {
  const RxEntry({
    required this.billDate,
    required this.invoiceNo,
    required this.cancelled,
    required this.name,
    required this.schedule,
    required this.batchNo,
    required this.unit,
    required this.packSize,
    required this.qtyUnits,
    required this.returnedUnits,
    required this.patientName,
    required this.patientAddress,
    required this.doctorName,
    required this.doctorRegNo,
    this.rxNumber,
  });

  factory RxEntry.fromJson(Map<String, dynamic> j) {
    String s(String k) => (j[k] as String?) ?? '';
    return RxEntry(
      billDate: s('bill_date'),
      invoiceNo: s('invoice_no'),
      cancelled: j['status'] == 'cancelled',
      name: s('name'),
      schedule: s('schedule'),
      batchNo: s('batch_no'),
      unit: s('unit'),
      packSize: (j['pack_size'] as num?)?.toInt() ?? 1,
      qtyUnits: (j['qty_units'] as num?)?.toInt() ?? 0,
      returnedUnits: (j['returned_units'] as num?)?.toInt() ?? 0,
      patientName: s('patient_name'),
      patientAddress: s('patient_address'),
      doctorName: s('doctor_name'),
      doctorRegNo: s('doctor_reg_no'),
      rxNumber: j['rx_number'] as String?,
    );
  }

  /// yyyy-MM-dd.
  final String billDate;
  final String invoiceNo;
  final bool cancelled;
  final String name;
  final String schedule;
  final String batchNo;
  final String unit;
  final int packSize;
  final int qtyUnits;
  final int returnedUnits;
  final String patientName;
  final String patientAddress;
  final String doctorName;
  final String doctorRegNo;
  final String? rxNumber;
}
