// The lock screen after a trial or plan ends: "refresh" says what it found,
// and an owner signed in with the wrong login can log out (paid on
// another email) instead of being stuck.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/models/subscription_plan.dart';
import 'package:medikabiz/presentation/screens/lock_screen.dart';
import 'package:medikabiz/services/auth_service.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:medikabiz/services/subscription_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart' show MemoryTokenStore;

class _Sub extends SubscriptionService {
  _Sub(super.settings, super.deviceId);
  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<List<SubscriptionPlan>> fetchPlans() async => const <SubscriptionPlan>[];
}

void main() {
  testWidgets('refresh says no plan was found; Log out asks, then logs out',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_token_secure': true,
      'auth_email': 'old@example.com',
      'auth_user_id': '7',
    });
    final SettingsService settings = SettingsService();
    await settings.init();
    final AuthService auth = AuthService(settings, 'pc-1', null, MemoryTokenStore()..value = 'tok');
    await auth.init();
    final _Sub sub = _Sub(settings, 'pc-1');
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<SubscriptionService>.value(value: sub),
        ChangeNotifierProvider<AuthService>.value(value: auth),
      ],
      child: const MaterialApp(home: LockScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Logged in as old@example.com'), findsOneWidget);
    await tester.tap(find.text('I already paid, refresh'));
    await tester.pumpAndSettle();
    expect(sub.refreshes, 1);
    expect(find.textContaining('No plan found for old@example.com'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsOneWidget);
    expect(auth.isLoggedIn, isTrue, reason: 'asks first');
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Log out')));
    await tester.pumpAndSettle();
    expect(auth.isLoggedIn, isFalse);
  });
}
