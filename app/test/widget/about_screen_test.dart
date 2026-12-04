import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/core/app_info.dart';
import 'package:medikabiz/presentation/screens/about_screen.dart';

void main() {
  late List<Uri> opened;

  Future<void> show(WidgetTester tester) async {
    opened = <Uri>[];
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AboutScreen(open: (Uri u) async => opened.add(u)),
    ));
    await tester.pumpAndSettle();
  }

  Future<Uri> tapRow(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(find.text(label), 200);
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    return opened.last;
  }

  testWidgets('shows the real version and the contact details',
      (WidgetTester tester) async {
    await show(tester);
    expect(find.text('Version ${AppInfo.version} (build ${AppInfo.build})'),
        findsOneWidget);
    expect(find.text(AppInfo.supportPhone), findsWidgets);
    expect(find.text(AppInfo.supportEmail), findsOneWidget);
    expect(find.textContaining('Unnao'), findsOneWidget);
    expect(AppInfo.supportEmail, 'medikabiz@gmail.com', reason: 'Alok: support uses this inbox');
    expect(find.text('A venture of Yatharthvadi Foundation'), findsOneWidget);
    expect(find.bySemanticsLabel('Yatharthvadi Foundation logo'), findsOneWidget);
  });

  testWidgets('each row opens the right place', (WidgetTester tester) async {
    await show(tester);
    expect(await tapRow(tester, 'WhatsApp'),
        Uri.parse('https://wa.me/${AppInfo.supportWhatsApp}'));
    expect(await tapRow(tester, 'Call'),
        Uri.parse('tel:+${AppInfo.supportWhatsApp}'));
    expect(await tapRow(tester, 'Email'),
        Uri.parse('mailto:${AppInfo.supportEmail}'));
    expect(await tapRow(tester, 'Website'), Uri.parse(AppInfo.website));
    expect(await tapRow(tester, 'Privacy policy'),
        Uri.parse('${AppInfo.website}/privacy-policy'));
    expect(await tapRow(tester, 'Terms of use'),
        Uri.parse('${AppInfo.website}/terms'));
    expect(await tapRow(tester, 'Refund policy'),
        Uri.parse('${AppInfo.website}/refund-policy'));
    expect(await tapRow(tester, 'Delete account (website)'),
        Uri.parse('${AppInfo.website}/delete-account'));
  });
}
