// Google Analytics runs in the Android app only; the Windows/Mac apps (and
// tests) never start Firebase or log screens.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/services/analytics.dart';

void main() {
  test('off Android nothing is started or logged', () async {
    expect(Analytics.supported, isFalse);
    await Analytics.start();
    expect(Analytics.observers, isEmpty);
  });

  // Play's advertising ID declaration says "No": the app has no ads, so the
  // permissions Firebase Analytics brings in are removed from the manifest.
  test('the Android app does not ask for the advertising ID', () {
    final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final String p in <String>[
      'com.google.android.gms.permission.AD_ID',
      'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
      'android.permission.ACCESS_ADSERVICES_AD_ID',
    ]) {
      expect(manifest, contains('<uses-permission android:name="$p" tools:node="remove"/>'), reason: p);
    }
    expect(manifest, contains('"google_analytics_adid_collection_enabled" android:value="false"'));
  });
}
