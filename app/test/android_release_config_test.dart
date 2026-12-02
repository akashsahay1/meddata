import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The Play Store build: its package id can never change after the first
// upload, so it is pinned here.
void main() {
  const String packageId = 'com.medikabiz.app';

  test('the Android app id and namespace are $packageId', () {
    final String gradle =
        File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('applicationId = "$packageId"'));
    expect(gradle, contains('namespace = "$packageId"'));
  });

  test('MainActivity lives in the $packageId package', () {
    final File activity =
        File('android/app/src/main/kotlin/com/medikabiz/app/MainActivity.kt');
    expect(activity.existsSync(), isTrue);
    // A Windows checkout may have CRLF line endings.
    expect(activity.readAsStringSync().replaceAll('\r\n', '\n'),
        startsWith('package $packageId\n'));
  });

  group('main AndroidManifest (the release build)', () {
    final String manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    // Play only allows USE_EXACT_ALARM for alarm-clock and calendar apps;
    // reminders are inexact, so both permissions are removed outright.
    for (final String permission in <String>[
      'SCHEDULE_EXACT_ALARM',
      'USE_EXACT_ALARM',
    ]) {
      test('removes $permission', () {
        expect(
            manifest,
            contains('<uses-permission android:name="android.permission.'
                '$permission" tools:node="remove"/>'));
      });
    }

    test('allows no plain http', () {
      expect(manifest, contains('android:usesCleartextTraffic="false"'));
      expect(manifest, isNot(contains('android:usesCleartextTraffic="true"')));
    });
  });

  test('reminders are scheduled inexactly', () {
    final String service =
        File('lib/services/notification_service.dart').readAsStringSync();
    expect(service, contains('AndroidScheduleMode.inexactAllowWhileIdle'));
    expect(service, isNot(contains('AndroidScheduleMode.exact')));
  });
}
