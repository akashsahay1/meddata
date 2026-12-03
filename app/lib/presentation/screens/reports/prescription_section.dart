import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../domain/pack_size.dart';
import '../../../domain/reports/prescription_register.dart';
import '../../../services/auth_service.dart';
import '../../../services/billing_api.dart';
import '../../../services/report_export.dart';
import '../../../services/reports_api.dart';
import '../../../theme/app_theme.dart';
import 'profit_section.dart' show RangePill;
import 'report_widgets.dart';

/// Prescription register: which Schedule H / H1 / X / NRx medicine was sold
/// to whom, on whose prescription. From the server's bills (needs internet);
/// export to PDF / CSV to show an inspector.
class PrescriptionSection extends StatefulWidget {
  const PrescriptionSection({super.key, this.api, this.now});

  final ReportsApi? api;

  /// Today, for tests.
  final DateTime? now;

  @override
  State<PrescriptionSection> createState() => _PrescriptionSectionState();
}

enum _Range { thisMonth, lastMonth, custom }

class _PrescriptionSectionState extends State<PrescriptionSection> {
  static final DateFormat _dmy = DateFormat('d MMM yyyy');
  late final ReportsApi _api = widget.api ?? ReportsApi();

  _Range _range = _Range.thisMonth;
  DateTimeRange? _custom;
  String? _schedule;
  List<RxEntry>? _rows;
  ApiOutcome<List<RxEntry>>? _failure;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  DateTimeRange _dates() {
    final DateTime n = widget.now ?? DateTime.now();
    final DateTime t = DateTime(n.year, n.month, n.day);
    return switch (_range) {
      _Range.thisMonth => DateTimeRange(start: DateTime(t.year, t.month), end: t),
      _Range.lastMonth =>
        DateTimeRange(start: DateTime(t.year, t.month - 1), end: DateTime(t.year, t.month, 0)),
      _Range.custom => _custom ?? DateTimeRange(start: t, end: t),
    };
  }

  Future<void> _load() async {
    if (!mounted) return;
    final String? token = context.read<AuthService>().token;
    final int request = ++_request;
    setState(() {
      _rows = null;
      _failure = token == null ? const ApiOutcome<List<RxEntry>>.failed(401, 'signed_out') : null;
    });
    if (token == null) return;
    final DateTimeRange d = _dates();
    final ApiOutcome<List<RxEntry>> r =
        await _api.prescriptions(token, from: d.start, to: d.end, schedule: _schedule);
    if (!mounted || request != _request) return;
    setState(() {
      _rows = r.value;
      _failure = r.isOk ? null : r;
    });
  }

  Future<void> _pick(_Range r) async {
    if (r == _Range.custom) {
      final DateTimeRange? picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: _custom ?? _dates(),
        helpText: 'Prescriptions for',
      );
      if (picked == null || !mounted) return;
      _custom = picked;
    }
    setState(() => _range = r);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final DateTimeRange d = _dates();
    final List<RxEntry>? rows = _rows;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: <Widget>[
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final (_Range r, String label) in <(_Range, String)>[
            (_Range.thisMonth, 'This month'),
            (_Range.lastMonth, 'Last month'),
            (_Range.custom, 'Choose dates'),
          ])
            RangePill(label: label, selected: _range == r, onTap: () => _pick(r)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final String? s in <String?>[null, 'H', 'H1', 'X', 'NRx'])
            RangePill(
              label: s ?? 'All schedules',
              selected: _schedule == s,
              onTap: () {
                setState(() => _schedule = s);
                _load();
              },
            ),
        ]),
        const SizedBox(height: 10),
        Text('${_dmy.format(d.start)} – ${_dmy.format(d.end)}',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
        const SizedBox(height: 12),
        ExportRow(
            doc: rows == null
                ? null
                : ReportExport.prescriptions(rows, from: d.start, to: d.end, schedule: _schedule)),
        const SizedBox(height: 12),
        ..._content(rows),
      ],
    );
  }

  List<Widget> _content(List<RxEntry>? rows) {
    final ApiOutcome<List<RxEntry>>? f = _failure;
    if (f != null) {
      return <Widget>[
        if (f.message == 'signed_out')
          const ReportMessage(
            icon: Icons.person_outline,
            title: 'Log in to see the register',
            body: 'The register comes from your bills on the Medikabiz server. '
                'Log in (Profile) and connect to the internet.',
          )
        else
          ReportMessage(
            icon: f.isOffline ? Icons.wifi_off_rounded : Icons.error_outline,
            title: f.isOffline ? 'You are offline' : 'Could not load the register',
            body: f.isOffline
                ? 'The register comes from your bills on the server, so it needs the internet.'
                : (f.message ?? 'Something went wrong. Please try again.'),
            actionLabel: 'Try again',
            onAction: _load,
          ),
      ];
    }
    if (rows == null) {
      return const <Widget>[
        Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (rows.isEmpty) {
      return const <Widget>[
        ReportMessage(
          icon: Icons.medication_outlined,
          title: 'No prescription medicines sold',
          body: 'Mark a medicine as Schedule H, H1, X or NRx (edit the medicine) '
              'and its bills will ask for the patient and doctor.',
        ),
      ];
    }
    final TextStyle muted = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted);
    return <Widget>[
      for (final RxEntry r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ReportCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  Expanded(
                    child: Text(r.name,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
                  ),
                  Text('Sch. ${r.schedule}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.statusRedInk)),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${r.billDate} · ${r.invoiceNo} · Batch ${r.batchNo} · '
                  '${PackSize.stock(r.qtyUnits, r.unit, r.packSize)}'
                  '${r.returnedUnits > 0 ? ' · ${r.returnedUnits} returned' : ''}'
                  '${r.cancelled ? ' · Cancelled' : ''}',
                  style: muted,
                ),
                const SizedBox(height: 6),
                Text('${r.patientName}, ${r.patientAddress}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                Text('${r.doctorName} (Reg. ${r.doctorRegNo})'
                    '${r.rxNumber == null ? '' : ' · Rx ${r.rxNumber}'}', style: muted),
              ],
            ),
          ),
        ),
    ];
  }
}
