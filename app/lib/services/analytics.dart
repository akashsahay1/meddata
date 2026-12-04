import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../core/platform.dart';

/// Google Analytics (Firebase), Android app only: app opens, sessions and
/// which screens are used. Never stock, bills or customer details.
class Analytics {
  Analytics._();

  static bool _on = false;

  /// Whether this platform sends analytics (Android; Windows/Mac don't).
  static bool get supported => AppPlatform.isAndroid;

  /// Starts Firebase; best-effort, a failure only means no analytics.
  static Future<void> start() async {
    if (!supported) return;
    try {
      await Firebase.initializeApp();
      _on = true;
    } catch (e) {
      debugPrint('Analytics not started: $e');
    }
  }

  /// Logs each screen opened (route name), when analytics is on.
  static List<NavigatorObserver> get observers => _on
      ? <NavigatorObserver>[FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance)]
      : const <NavigatorObserver>[];
}
