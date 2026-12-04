import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../theme/app_theme.dart';
import '../widgets/ui_kit.dart';

/// Profile → About: the app's version, how to reach Medikabiz, and the
/// website's policies.
class AboutScreen extends StatelessWidget {
  /// Opens a link (tests pass a fake; the app opens it outside the app).
  final Future<void> Function(Uri uri)? open;

  const AboutScreen({super.key, this.open});

  Future<void> _open(BuildContext context, Uri uri) async {
    if (open != null) return open!(uri);
    final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication)
        .catchError((Object _) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open ${uri.toString()}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    Uri page(String path) => Uri.parse('${AppInfo.website}/$path');
    Widget row(IconData icon, String label, String? value, Uri uri) =>
        ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
          subtitle: value == null
              ? null
              : Text(value,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted)),
          trailing: Icon(Icons.open_in_new, size: 18, color: AppColors.muted),
          onTap: () => _open(context, uri),
        );

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: <Widget>[
          const Center(child: BrandMark(size: 64)),
          const SizedBox(height: 12),
          Center(
            child: Text('Medikabiz',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink)),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
                'Version ${AppInfo.version} (build ${AppInfo.build})',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text('Stock, expiry alerts and GST bills for medical shops.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink)),
          ),
          const SizedBox(height: 16),
          Center(
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset('assets/images/yatharthvadi_foundation.png',
                    width: 44, height: 44, semanticLabel: 'Yatharthvadi Foundation logo'),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text('A venture of Yatharthvadi Foundation',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted)),
              ),
            ]),
          ),
          _section('Contact us'),
          _card(<Widget>[
            row(Icons.chat_outlined, 'WhatsApp', AppInfo.supportPhone,
                Uri.parse('https://wa.me/${AppInfo.supportWhatsApp}')),
            row(Icons.call_outlined, 'Call', AppInfo.supportPhone,
                Uri.parse('tel:+${AppInfo.supportWhatsApp}')),
            row(Icons.mail_outline, 'Email', AppInfo.supportEmail,
                Uri.parse('mailto:${AppInfo.supportEmail}')),
            row(Icons.language, 'Website', 'www.medikabiz.com',
                Uri.parse(AppInfo.website)),
          ]),
          _section('Address'),
          _card(<Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Medikabiz\n${AppInfo.address}',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      height: 1.4)),
            ),
          ]),
          _section('Policies'),
          _card(<Widget>[
            row(Icons.privacy_tip_outlined, 'Privacy policy', null,
                page('privacy-policy')),
            row(Icons.description_outlined, 'Terms of use', null,
                page('terms')),
            row(Icons.currency_rupee, 'Refund policy', null,
                page('refund-policy')),
            row(Icons.person_remove_outlined, 'Delete account (website)', null,
                page('delete-account')),
          ]),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Text(title.toUpperCase(),
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: AppColors.muted)),
      );

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: Column(children: children),
        ),
      );
}
