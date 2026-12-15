import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/presentation/screens/auth/signup_screen.dart';

import '../support/test_app.dart';

void main() {
  Future<List<Uri>> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final TestApp app = await TestApp.create();
    addTearDown(app.dispose);
    final List<Uri> opened = <Uri>[];
    await tester.pumpWidget(
      app.wrap(SignupScreen(open: (Uri u) async => opened.add(u))),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  Future<void> fill(WidgetTester tester, {required String phone}) async {
    final Finder fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Rajesh Kumar');
    await tester.enterText(fields.at(1), 'rajesh@example.com');
    await tester.enterText(fields.at(2), phone);
    await tester.enterText(fields.at(3), 'rajesh78');
  }

  testWidgets('sign-up needs a mobile number', (WidgetTester tester) async {
    await show(tester);
    expect(find.text('Mobile number'), findsOneWidget);
    expect(find.text('Phone (optional)'), findsNothing);
    await fill(tester, phone: '');
    await tester.tap(find.byType(Checkbox));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('sign-up needs the Terms of use ticked', (
    WidgetTester tester,
  ) async {
    await show(tester);
    await fill(tester, phone: '9876543210');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Tick this to agree to the Terms of use'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(find.text('Tick this to agree to the Terms of use'), findsNothing);
  });

  testWidgets('"Terms of use" opens the terms page', (
    WidgetTester tester,
  ) async {
    final List<Uri> opened = await show(tester);
    await tester.tap(find.text('Terms of use'));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), 'https://www.medikabiz.com/terms');
    expect(
      tester.widget<Checkbox>(find.byType(Checkbox)).value,
      isFalse,
      reason: 'reading the terms does not tick the box',
    );
  });
}
