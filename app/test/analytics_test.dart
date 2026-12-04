// Google Analytics runs in the Android app only; the Windows/Mac apps (and
// tests) never start Firebase or log screens.
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/services/analytics.dart';

void main() {
  test('off Android nothing is started or logged', () async {
    expect(Analytics.supported, isFalse);
    await Analytics.start();
    expect(Analytics.observers, isEmpty);
  });
}
