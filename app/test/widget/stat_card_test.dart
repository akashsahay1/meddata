import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/presentation/widgets/ui_kit.dart';
import 'package:medikabiz/theme/app_theme.dart';

import '../support/test_app.dart';

void main() {
  setUpAll(loadAppFont);

  // Half of a 360dp phone, as the Reports and Bills cards are laid out.
  Future<void> pumpCard(WidgetTester tester, String value) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: AppColorsScope(
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 156,
              child: StatCard(label: 'Revenue', value: value, sub: 'excl. GST'),
            ),
          ),
        ),
      ),
    ));
  }

  testWidgets('a long amount stays on one line and fits the card',
      (WidgetTester tester) async {
    await pumpCard(tester, '₹1,86,420.00');
    final Finder value = find.text('₹1,86,420.00');

    // One line tall (the value font is 25dp at 1.1 line height), not two.
    expect(tester.getSize(value).height, lessThan(25 * 1.1 * 1.5));
    // Drawn inside the card, shrunk if it has to be.
    final Rect drawn = tester.getRect(value);
    final Rect card = tester.getRect(find.byType(StatCard));
    expect(drawn.right, lessThanOrEqualTo(card.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short amount is drawn at full size', (WidgetTester tester) async {
    await pumpCard(tester, '₹868');
    final Text text = tester.widget<Text>(find.text('₹868'));
    expect(text.style!.fontSize, 25);
    // Not scaled: its drawn width equals its laid-out width.
    final RenderBox box = tester.renderObject<RenderBox>(find.text('₹868'));
    expect(tester.getRect(find.text('₹868')).width, closeTo(box.size.width, 0.01));
  });
}
