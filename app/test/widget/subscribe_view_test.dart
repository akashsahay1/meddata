import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/models/subscription_plan.dart';
import 'package:medikabiz/presentation/screens/razorpay_subscribe_view.dart';
import 'package:medikabiz/presentation/screens/subscribe_view.dart';
import 'package:medikabiz/services/auth_service.dart';
import 'package:medikabiz/services/play_store.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:medikabiz/services/subscription_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../subscription_service_test.dart' show FakeStore;

/// Two plans from the server; Google Play sells only the monthly one here.
class _Sub extends SubscriptionService {
  _Sub(super.settings, super.deviceId, [super.api, super.store]);

  static const List<SubscriptionPlan> plans = <SubscriptionPlan>[
    SubscriptionPlan(id: 1, productId: 'premium_yearly', name: 'Yearly Plan',
        price: 999, currency: 'INR', period: 'yearly', isBestValue: true),
    SubscriptionPlan(id: 2, productId: 'premium_monthly', name: 'Monthly Plan',
        price: 99, currency: 'INR', period: 'monthly'),
  ];

  @override
  Future<List<SubscriptionPlan>> fetchPlans() async => plans;
}

void main() {
  late SettingsService settings;

  Future<void> show(WidgetTester tester, SubscriptionService sub,
      {Size size = const Size(420, 1400)}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<SubscriptionService>.value(value: sub),
        ChangeNotifierProvider<AuthService>.value(
            value: AuthService(settings, 'dev')),
      ],
      child: const MaterialApp(home: Scaffold(body: SubscribeView())),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = SettingsService();
    await settings.init();
  });

  testWidgets('Android: Google Play prices, and Subscribe buys through Play',
      (WidgetTester tester) async {
    final FakeStore store = FakeStore();
    final _Sub sub = _Sub(settings, 'dev', null, store)
      ..userIdProvider = () => '42';
    await show(tester, sub);

    // The yearly plan isn't in Play, so it isn't offered.
    expect(find.text('Yearly Plan'), findsNothing);
    expect(find.text('₹99.00'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(find.textContaining('coupon'), findsNothing);
    expect(find.textContaining('Razorpay'), findsNothing);

    await tester.tap(find.text('Subscribe · ₹99.00'));
    await tester.pumpAndSettle();
    expect(store.bought.single.$1, 'premium_monthly');

    await tester.tap(find.text('Restore purchase'));
    await tester.pumpAndSettle();
    expect(store.restores, 1);
    // Nothing to restore: Play stays silent, so the app says so.
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('No Google Play plan found'), findsOneWidget);
  });

  testWidgets('Android, already paid: manage the plan in Google Play',
      (WidgetTester tester) async {
    await settings.setPremium(true);
    await show(tester, _Sub(settings, 'dev', null, FakeStore()));

    expect(find.text('Manage in Google Play'), findsOneWidget);
    expect(find.textContaining('Subscribe ·'), findsNothing);
  });

  testWidgets('Windows / Mac (no Google Play): Razorpay with a coupon field',
      (WidgetTester tester) async {
    await show(tester, _Sub(settings, 'dev'));

    expect(find.byType(RazorpaySubscribeView), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Have a coupon code?'), findsOneWidget);
    expect(find.textContaining('processed securely by Razorpay'), findsOneWidget);
    expect(find.text('Restore purchase'), findsNothing);
  });

  testWidgets('a long Play price fits a small phone', (WidgetTester tester) async {
    final FakeStore store = FakeStore()
      ..catalog = <String, StoreProduct>{
        'premium_monthly':
            const StoreProduct(id: 'premium_monthly', price: '₹1,09,999.00'),
      };
    await show(tester, _Sub(settings, 'dev', null, store),
        size: const Size(320, 1400));

    expect(tester.takeException(), isNull);
    expect(find.text('₹1,09,999.00'), findsOneWidget);
  });
}
