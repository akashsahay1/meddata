// Finders and small actions shared by the widget tests.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/presentation/widgets/ui_kit.dart';

/// The nearest Column around the label text [label] (the add screen puts
/// each label in a Column with its field).
Finder _labelled(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Column)).first;

/// The text field labelled [label].
Finder fieldLabeled(String label) =>
    find.descendant(of: _labelled(label), matching: find.byType(TextFormField));

/// The current text of the field labelled [label].
String fieldText(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(fieldLabeled(label)).controller!.text;

/// The tappable box of the date field labelled [label].
Finder dateField(String label) =>
    find.descendant(of: _labelled(label), matching: find.byType(InkWell)).first;

/// Taps [button] in the open dialog (screens have their own Cancel/OK too).
Future<void> answerDialog(WidgetTester tester, String button) async {
  await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text(button)));
  await tester.pumpAndSettle();
}

/// Names of the medicine rows on screen, top to bottom.
List<String> tileNames(WidgetTester tester) => tester
    .widgetList<MedicineTile>(find.byType(MedicineTile))
    .map((MedicineTile t) => t.name)
    .toList();

/// Status pill text of each medicine row, top to bottom.
List<String?> tileStatuses(WidgetTester tester) => tester
    .widgetList<MedicineTile>(find.byType(MedicineTile))
    .map((MedicineTile t) => t.status?.text)
    .toList();

/// [value] shown on the dashboard [card] (StatCard / AlertCard) labelled
/// [label].
Finder cardValue(Type card, String label, String value) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(card)),
      matching: find.text(value),
    );

/// Taps the Inventory filter chip [label]; the chip row scrolls sideways on
/// a phone, so it is scrolled into view first.
Future<void> tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// The widget with tooltip [message]. `find.byTooltip` in flutter_test still
/// matches the old package:flutter/material.dart Tooltip, not material_ui's.
// ponytail: drop once flutter_test's find.byTooltip knows material_ui.
Finder byTooltip(String message) => find.byWidgetPredicate(
    (Widget w) => w is Tooltip && w.message == message,
    description: 'Tooltip "$message"');

/// The colour of the " *" in the label [name] + " *".
Color? starColor(WidgetTester tester, String name) {
  final Text label = tester.widget<Text>(find.text('$name *'));
  final TextSpan star =
      (label.textSpan! as TextSpan).children!.single as TextSpan;
  expect(star.text, ' *');
  return star.style!.color;
}
