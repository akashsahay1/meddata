import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/presentation/widgets/ui_kit.dart';
import 'package:medikabiz/theme/app_theme.dart';

import '../support/finders.dart' show starColor;

void main() {
  testWidgets('a required label has a red star and is read as required',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FieldLabel('Medicine name *',
            style: TextStyle(fontSize: 12, color: Color(0xFF50617D))),
      ),
    ));
    expect(starColor(tester, 'Medicine name'), AppColors.statusRedInk);
    expect(find.bySemanticsLabel('Medicine name, required'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an optional label is plain text', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: FieldLabel('Batch no.', style: TextStyle())),
    ));
    expect(tester.widget<Text>(find.text('Batch no.')).textSpan, isNull);
  });

  testWidgets('LabeledField draws a required label with a red star',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: LabeledField(label: 'Shop name *')),
    ));
    expect(starColor(tester, 'Shop name'), AppColors.statusRedInk);
  });
}
