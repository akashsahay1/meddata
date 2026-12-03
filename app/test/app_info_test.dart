import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/core/app_info.dart';

void main() {
  test('the version shown in the app is the one in pubspec.yaml', () {
    final String line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((String l) => l.startsWith('version:'));
    expect(line.trim(), 'version: ${AppInfo.version}+${AppInfo.build}');
  });

  test('contact details match the website (backend/config/legal.php)', () {
    final String legal = File('../backend/config/legal.php').readAsStringSync();
    expect(legal, contains("'${AppInfo.supportEmail}'"));
    expect(legal, contains("'phone' => '${AppInfo.supportPhone}'"));
    expect(legal, contains("'whatsapp' => '${AppInfo.supportWhatsApp}'"));
    expect(legal, contains(AppInfo.address));
  });
}
