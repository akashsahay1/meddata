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
    expect(activity.readAsStringSync(), startsWith('package $packageId\n'));
  });
}
