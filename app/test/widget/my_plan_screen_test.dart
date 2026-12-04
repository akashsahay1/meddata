import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/models/subscription_plan.dart';
import 'package:medikabiz/presentation/screens/my_plan_screen.dart';
import 'package:medikabiz/presentation/screens/upgrade_screen.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/play_store.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:medikabiz/services/subscription_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../subscription_service_test.dart' show FakeStore;

class _Sub extends SubscriptionService {
  _Sub(SettingsService s) : super(s, 'dev');

  @override
  Future<List<SubscriptionPlan>> fetchPlans() async => const <SubscriptionPlan>[
        SubscriptionPlan(id: 1, productId: 'premium_yearly', name: 'Yearly Plan',
            price: 999, currency: 'INR', period: 'yearly',
            features: <String>['Unlimited medicines', 'GST reports']),
        SubscriptionPlan(id: 2, productId: 'premium_monthly', name: 'Monthly Plan',
            price: 99, currency: 'INR', period: 'monthly'),
      ];
}

/// The Android app with Google Play (a fake store selling both plans).
class _PlaySub extends SubscriptionService {
  _PlaySub(this.s, FakeStore fake) : super(s, 'phone-1', ApiClient(), fake) {
    userIdProvider = () => '42';
  }
  final SettingsService s;

  @override
  Future<List<SubscriptionPlan>> fetchPlans() => _Sub(s).fetchPlans();
}

Future<SettingsService> _settings(Map<String, dynamic> entitlement) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SettingsService s = SettingsService();
  await s.init();
  await s.applyEntitlement(entitlement);
  return s;
}

Future<void> _pump(WidgetTester tester, SettingsService s, Widget home, {SubscriptionService? sub}) async {
  await tester.binding.setSurfaceSize(const Size(420, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MultiProvider(
    providers: <ChangeNotifierProvider<ChangeNotifier>>[
      ChangeNotifierProvider<SettingsService>.value(value: s),
      ChangeNotifierProvider<SubscriptionService>.value(value: sub ?? _Sub(s)),
    ],
    child: MaterialApp(home: home),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final String inForty = DateTime.now().add(const Duration(days: 40)).toIso8601String();

  test('a Google Play plan counts as paid and its details are cached', () async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'google_play',
      'product_id': 'premium_yearly', 'expiry_time': inForty,
    });
    expect(s.isPremium, isTrue);
    expect(s.planSource, 'google_play');
    expect(s.planProductId, 'premium_yearly');
    expect(s.planDaysLeft, 40);

    // The plan runs out: the cached details go with it.
    await s.applyEntitlement(<String, dynamic>{'premium': false, 'source': 'razorpay'});
    expect(s.isPremium, isFalse);
    expect(s.planProductId, isNull);
    expect(s.planEndsAt, isNull);
  });

  test('the trial is not a paid plan', () async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'trial', 'trial_ends_at': inForty,
    });
    expect(s.isPremium, isFalse);
    expect(s.planSource, isNull);
    expect(s.hasAccess, isTrue);
  });

  testWidgets('a paid shop opening Upgrade sees its plan, features and how to renew',
      (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'razorpay',
      'product_id': 'premium_yearly', 'expiry_time': inForty,
    });
    await _pump(tester, s, const UpgradeScreen());

    expect(find.text('My plan'), findsOneWidget);
    expect(find.text('Yearly plan'), findsOneWidget);
    expect(find.textContaining('40 days left'), findsOneWidget);
    expect(find.text('GST reports'), findsOneWidget, reason: 'the plan\'s own features');
    expect(find.textContaining('nothing to cancel'), findsOneWidget);
  });

  testWidgets('Windows/Mac: renew or change opens all plans', (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'razorpay',
      'product_id': 'premium_monthly', 'expiry_time': inForty,
    });
    await _pump(tester, s, const MyPlanScreen(desktop: true));

    expect(find.text('Monthly plan'), findsOneWidget);
    await tester.tap(find.text('Renew or change plan'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangePlanScreen), findsOneWidget);
    expect(find.text('Yearly Plan'), findsWidgets);
    expect(find.text('Monthly Plan'), findsWidgets);
  });

  testWidgets('Google Play plan: managed (cancel, change) in Google Play',
      (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'google_play',
      'product_id': 'premium_yearly', 'expiry_time': inForty,
    });
    await _pump(tester, s, const MyPlanScreen(desktop: false));

    expect(find.text('Cancel in Google Play'), findsOneWidget);
    expect(find.text('Renew or change plan'), findsNothing);
    expect(MyPlanScreen.playSubscriptionUrl('premium_yearly').toString(),
        'https://play.google.com/store/account/subscriptions?sku=premium_yearly&package=com.medikabiz.app');
  });

  testWidgets('Windows with a plan bought on the phone: cancel there, change on the phone',
      (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'google_play',
      'product_id': 'premium_monthly', 'expiry_time': inForty,
    });
    await _pump(tester, s, const MyPlanScreen(desktop: true));

    expect(find.text('Cancel in Google Play'), findsOneWidget);
    expect(find.textContaining('open Medikabiz on your Android phone'), findsOneWidget);
    expect(find.text('Renew or change plan'), findsNothing, reason: 'a Play plan is not renewed with Razorpay');
  });

  testWidgets('a desktop plan seen on Android points back to the desktop app',
      (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'razorpay',
      'product_id': 'premium_yearly', 'expiry_time': inForty,
    });
    await _pump(tester, s, const MyPlanScreen(desktop: false));

    expect(find.textContaining('Windows or Mac app. Renew'), findsOneWidget);
    expect(find.text('Renew or change plan'), findsNothing);
  });

  testWidgets('on the phone: switch Monthly to Yearly through Play; a lost phone is explained',
      (WidgetTester tester) async {
    final SettingsService s = await _settings(<String, dynamic>{
      'premium': true, 'source': 'google_play',
      'product_id': 'premium_monthly', 'expiry_time': inForty,
    });
    final FakeStore store = FakeStore()
      ..catalog['premium_yearly'] = const StoreProduct(id: 'premium_yearly', price: '₹999.00');
    await _pump(tester, s, const MyPlanScreen(desktop: false), sub: _PlaySub(s, store));

    expect(find.textContaining('Lost your phone?'), findsOneWidget);
    expect(find.textContaining('Signed-in devices'), findsOneWidget);
    expect(find.text('Cancel in Google Play'), findsOneWidget);

    await tester.tap(find.text('Change plan'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Plan'), findsNothing, reason: 'the plan you are on is not offered again');
    await tester.tap(find.text('Switch to Yearly Plan · ₹999.00'));
    await tester.pumpAndSettle();
    expect(store.bought.single.$1, 'premium_yearly');
    expect(store.replaced.single, 'premium_monthly');
  });
}
