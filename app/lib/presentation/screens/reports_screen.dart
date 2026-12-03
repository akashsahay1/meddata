import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../data/models/medicine.dart';
import '../../domain/product_stock.dart';
import '../../services/invoice_pdf.dart';
import '../../services/reports_api.dart';
import '../../services/settings_service.dart';
import '../../state/medicine_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/ui_kit.dart';
import 'reports/expiry_section.dart';
import 'reports/prescription_section.dart';
import 'reports/profit_section.dart';
import 'reports/stock_value_section.dart';
import 'upgrade_screen.dart';
import '../widgets/adaptive_layout.dart';

/// Reports (Premium): an overview, stock valuation, profit and expiry loss,
/// each a tab. Stock value and expiry read this device's inventory (work
/// offline); profit comes from the server's bills.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.initialTab = 0, this.reportsApi});

  /// 0 Overview, 1 Valuation, 2 Profit, 3 Expiry, 4 Prescriptions.
  final int initialTab;
  final ReportsApi? reportsApi;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
        length: 5, vsync: this, initialIndex: widget.initialTab.clamp(0, 4))
      ..addListener(() {
        if (!_tabs.indexIsChanging) setState(() {});
      });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    // Trial users see their reports too: they are what the plan is for.
    // (After the trial the whole app locks, so this only shows if a cached
    // plan lapsed while the screen was open.)
    if (!settings.hasAccess) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: _PremiumLock(
          onUpgrade: () => Navigator.of(context).push(
            AdaptiveLayout.route<void>(context, builder: (_) => const UpgradeScreen()),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: <Widget>[
          // The new tabs have their own PDF / CSV buttons.
          if (_tabs.index == 0)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: 'Export PDF',
              onPressed: () => _OverviewSection._exportPdf(
                  context.read<MedicineProvider>(), settings.currency),
            ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const <Widget>[
            Tab(height: 48, text: 'Overview'),
            Tab(height: 48, text: 'Valuation'),
            Tab(height: 48, text: 'Profit'),
            Tab(height: 48, text: 'Expiry'),
            Tab(height: 48, text: 'Prescriptions'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: <Widget>[
          const _OverviewSection(),
          const StockValueSection(),
          ProfitSection(api: widget.reportsApi),
          const ExpirySection(),
          PrescriptionSection(api: widget.reportsApi),
        ],
      ),
    );
  }
}

/// The original summary: counts, stock value and medicines per category.
class _OverviewSection extends StatelessWidget {
  const _OverviewSection();

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final MedicineProvider mp = context.watch<MedicineProvider>();
    final String cur = settings.currency;
    final Map<String, int> byCategory = _byCategory(mp.products);
    final int maxCat =
        byCategory.values.fold(0, (int a, int b) => a > b ? a : b);
    final Color amber = mp.lowStockCount > 0 ? AppColors.statusAmber : AppColors.muted;
    final Color expSoon = mp.expiringCount > 0 ? AppColors.statusRed : AppColors.muted;
    final Color expired = mp.expiredCount > 0 ? AppColors.statusRed : AppColors.muted;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: <Widget>[
        const SectionHeader(title: 'Overview'),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: StatCard(
                label: 'Total medicines',
                value: '${mp.productCount}',
                sub: '${byCategory.length} categories',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatCard(
                label: 'Stock value',
                value: Fmt.money(mp.totalStockValue, symbol: cur),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: StatCard(
                label: 'Expiring soon',
                value: '${mp.expiringCount}',
                sub: 'Needs attention',
                subColor: expSoon,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatCard(
                label: 'Expired',
                value: '${mp.expiredCount}',
                sub: 'Remove from stock',
                subColor: expired,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: StatCard(
                label: 'Low stock',
                value: '${mp.lowStockCount}',
                sub: 'Reorder soon',
                subColor: amber,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatCard(
                label: 'Expired value',
                value: Fmt.money(_expiredValue(mp), symbol: cur),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        const SectionHeader(title: 'Medicines by category'),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
          child: byCategory.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No category data yet.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                )
              : Column(
                  children: <Widget>[
                    for (final MapEntry<String, int> e in byCategory.entries.take(8))
                      _BarRow(label: e.key, value: e.value, max: maxCat),
                  ],
                ),
        ),
      ],
    );
  }

  /// Medicines (not batches) per category, largest first. All categories:
  /// the chart shows the top eight, the count and the PDF use them all.
  static Map<String, int> _byCategory(List<ProductStock> products) {
    final Map<String, int> map = <String, int>{};
    for (final ProductStock p in products) {
      final String key = p.category.trim().isEmpty ? 'Uncategorised' : p.category.trim();
      map[key] = (map[key] ?? 0) + 1;
    }
    final List<MapEntry<String, int>> sorted = map.entries.toList()
      ..sort((MapEntry<String, int> a, MapEntry<String, int> b) =>
          b.value.compareTo(a.value));
    return Map<String, int>.fromEntries(sorted);
  }

  static double _expiredValue(MedicineProvider mp) {
    double v = 0;
    for (final Medicine m in mp.visibleAllForAlerts) {
      if (mp.statusOf(m).isExpired) v += m.stockValue;
    }
    return v;
  }

  static Future<void> _exportPdf(MedicineProvider mp, String cur) async {
    // The built-in PDF fonts have no ₹; embed the app's font (as invoices do).
    final InvoiceFonts fonts = await InvoiceFonts.load();
    final pw.Document doc = pw.Document(
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold));
    final Map<String, int> byCat = _byCategory(mp.products);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text('Medicine Stock Report',
                style: pw.TextStyle(
                    fontSize: 22, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 12),
            pw.Text('Total medicines: ${mp.productCount}'),
            pw.Text('Stock value: ${Fmt.money(mp.totalStockValue, symbol: cur)}'),
            pw.Text('Expiring soon: ${mp.expiringCount}'),
            pw.Text('Expired: ${mp.expiredCount}'),
            pw.Text('Low stock: ${mp.lowStockCount}'),
            pw.SizedBox(height: 16),
            pw.Text('By category',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            ...byCat.entries.map((MapEntry<String, int> e) =>
                pw.Text('${e.key}: ${e.value}')),
          ],
        ),
      ),
    );
    await Printing.sharePdf(
        bytes: await doc.save(), filename: 'medikabiz_report.pdf');
  }
}

class _BarRow extends StatelessWidget {
  final String label;
  final int value;
  final int max;
  const _BarRow({required this.label, required this.value, required this.max});

  @override
  Widget build(BuildContext context) {
    final double frac = max == 0 ? 0 : value / max;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          // Ink fill (navy, or near-white in dark mode) on a canvas track.
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) => Container(
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: c.maxWidth * frac,
                  height: 10,
                  decoration: BoxDecoration(
                    color: AppColors.ink,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PremiumLock extends StatelessWidget {
  final VoidCallback onUpgrade;
  const _PremiumLock({required this.onUpgrade});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 76,
              height: 76,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.statusAmberBg,
                borderRadius: BorderRadius.circular(AppRadii.cardLg),
              ),
              child: const Icon(Icons.lock_outline,
                  size: 34, color: AppColors.statusAmber),
            ),
            const SizedBox(height: 20),
            Text(
              'Reports are a Premium feature',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Upgrade to see stock value, expiry trends, category breakdowns '
              'and export PDF reports.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Upgrade to Premium',
              icon: Icons.workspace_premium_outlined,
              onPressed: onUpgrade,
            ),
          ],
        ),
      ),
    );
  }
}
