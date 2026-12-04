import 'dart:io';

import 'package:flutter/foundation.dart';

/// Which platform features this build can use.
class AppPlatform {
  AppPlatform._();

  /// Windows / macOS / Linux desktop build.
  static bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  /// A Windows desktop build (used for Windows-specific layout choices).
  static bool get isWindows => !kIsWeb && Platform.isWindows;

  /// A camera for barcode scanning / taking photos (phones only; on a PC a
  /// USB barcode scanner types into the barcode field instead).
  static bool get supportsCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Plans are bought with Google Play Billing, so only in the Android app.
  /// The Windows and Mac apps use the plan bought on the phone (it belongs
  /// to the account).
  static bool get supportsPlayBilling => !kIsWeb && Platform.isAndroid;

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  /// Human-readable platform name (support messages, device list).
  static String get name {
    if (kIsWeb) return 'Web';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    return Platform.operatingSystem;
  }
}
