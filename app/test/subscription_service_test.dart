import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/play_store.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:medikabiz/services/subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Google Play stand-in: the test pushes purchase updates.
class FakeStore implements AppStore {
  final StreamController<List<StorePurchase>> updates =
      StreamController<List<StorePurchase>>.broadcast();
  final List<StorePurchase> completed = <StorePurchase>[];
  final List<(String, String)> bought = <(String, String)>[];

  /// The plan each buy replaced (null = a new plan).
  final List<String?> replaced = <String?>[];

  /// Play has no purchase of the plan being replaced on this phone.
  bool replacedMissing = false;
  bool available = true;
  int restores = 0;
  Map<String, StoreProduct> catalog = <String, StoreProduct>{
    'premium_monthly':
        const StoreProduct(id: 'premium_monthly', price: '₹99.00'),
  };

  @override
  Stream<List<StorePurchase>> get purchases => updates.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Map<String, StoreProduct>> products(Set<String> ids) async =>
      <String, StoreProduct>{
        for (final String id in ids)
          if (catalog.containsKey(id)) id: catalog[id]!,
      };

  @override
  Future<bool> buy(StoreProduct product, {required String accountId, String? replacing}) async {
    if (replacing != null && replacedMissing) throw const ReplacedPlanNotHere();
    bought.add((product.id, accountId));
    replaced.add(replacing);
    return true;
  }

  @override
  Future<void> restore() async => restores++;

  @override
  Future<void> complete(StorePurchase purchase) async =>
      completed.add(purchase);
}

const StorePurchase bought = StorePurchase(
  productId: 'premium_monthly',
  token: 'play-token-1',
  status: StorePurchaseStatus.purchased,
  needsCompleting: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsService settings;
  late FakeStore store;
  late List<http.Request> sent;
  late List<BillingEvent> events;

  /// A signed-in service (user 42) whose server answers [status] + [body].
  Future<SubscriptionService> service(int status, [Object? body]) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = SettingsService();
    await settings.init();
    store = FakeStore();
    sent = <http.Request>[];
    events = <BillingEvent>[];
    final SubscriptionService sub = SubscriptionService(
      settings,
      'phone-1',
      ApiClient(MockClient((http.Request r) async {
        sent.add(r);
        if (status == 0) throw Exception('offline');
        return http.Response(jsonEncode(body ?? <String, Object?>{}), status);
      })),
      store,
    );
    sub.tokenProvider = () => 'tok';
    sub.userIdProvider = () => '42';
    sub.events.listen(events.add);
    sub.start();
    return sub;
  }

  Future<void> deliver(StorePurchase p) async {
    store.updates.add(<StorePurchase>[p]);
    await pumpEventQueue();
  }

  test('the account id matches the server (shared test value)', () {
    // backend/tests/Unit/GooglePlayAccountIdTest.php checks the same value.
    expect(SubscriptionService.accountId('42'),
        'aff4e1547ce7185a1043eb3afb923a345be7ccecc6d1f04fd66d254c9b11bb8b');
  });

  test('buying passes the account id to Google Play', () async {
    final SubscriptionService sub = await service(200);
    expect(await sub.buy(store.catalog['premium_monthly']!), isNull);
    expect(store.bought, <(String, String)>[
      ('premium_monthly', SubscriptionService.accountId('42')),
    ]);
  });

  test('changing plan tells Google Play which plan it replaces', () async {
    final SubscriptionService sub = await service(200);
    store.catalog['premium_yearly'] = const StoreProduct(id: 'premium_yearly', price: '₹999.00');
    expect(await sub.buy(store.catalog['premium_yearly']!, replacing: 'premium_monthly'), isNull);
    expect(store.replaced, <String?>['premium_monthly']);

    // Bought with another Google account (or another phone's Play): say how.
    store.replacedMissing = true;
    expect(await sub.buy(store.catalog['premium_yearly']!, replacing: 'premium_monthly'),
        contains('Google account you paid with'));
    expect(store.bought, hasLength(1));
  });

  test('a purchase the server confirms unlocks Pro, then is completed',
      () async {
    await service(200, <String, Object?>{
      'premium': true,
      'source': 'google_play',
    });

    await deliver(bought);

    final http.Request r = sent.single;
    expect(r.url.path, endsWith('/purchase/verify'));
    expect(r.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(r.body), <String, Object?>{
      'product_id': 'premium_monthly',
      'purchase_token': 'play-token-1',
      'device_id': 'phone-1',
    });
    expect(settings.isPremium, isTrue);
    expect(store.completed, <StorePurchase>[bought]);
    expect(events.single.outcome, BillingOutcome.unlocked);
  });

  test("another account's purchase unlocks nothing and is not completed",
      () async {
    await service(403, <String, Object?>{'status': 'other_account'});

    await deliver(bought);

    expect(settings.isPremium, isFalse);
    expect(store.completed, isEmpty);
    expect(events.single.outcome, BillingOutcome.failed);
    expect(events.single.message, contains('another Medikabiz login'));
  });

  test('offline: the purchase stays unfinished, so Play hands it back',
      () async {
    await service(0);

    await deliver(bought);

    expect(settings.isPremium, isFalse);
    expect(store.completed, isEmpty);
    expect(events.single.message, contains('payment is safe'));
  });

  test('a pending payment waits', () async {
    await service(202, <String, Object?>{'status': 'pending'});

    await deliver(const StorePurchase(
        productId: 'premium_monthly',
        token: 't',
        status: StorePurchaseStatus.pending));

    expect(sent, isEmpty);
    expect(settings.isPremium, isFalse);
    expect(events.single.outcome, BillingOutcome.pending);
  });

  test('a cancelled payment is closed and charges nothing', () async {
    await service(200);
    const StorePurchase cancelled = StorePurchase(
        productId: 'premium_monthly',
        token: 't',
        status: StorePurchaseStatus.canceled,
        needsCompleting: true);

    await deliver(cancelled);

    expect(sent, isEmpty);
    expect(store.completed, <StorePurchase>[cancelled]);
    expect(events.single.outcome, BillingOutcome.canceled);
  });

  test('signed out: nothing is sent and the purchase waits', () async {
    final SubscriptionService sub = await service(200);
    sub.tokenProvider = () => null;

    await deliver(bought);

    expect(sent, isEmpty);
    expect(store.completed, isEmpty);
  });

  test('isPaid: a paid plan, not the trial or an ended plan', () {
    expect(
        SubscriptionService.isPaid(
            <String, dynamic>{'premium': true, 'source': 'google_play'}),
        isTrue);
    expect(
        SubscriptionService.isPaid(
            <String, dynamic>{'premium': true, 'source': 'manual'}),
        isTrue);
    expect(
        SubscriptionService.isPaid(
            <String, dynamic>{'premium': true, 'source': 'trial'}),
        isFalse);
    expect(
        SubscriptionService.isPaid(
            <String, dynamic>{'premium': false, 'source': 'google_play'}),
        isFalse);
  });

  test('without a store (Windows) nothing can be bought here', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SettingsService s = SettingsService();
    await s.init();
    final SubscriptionService sub = SubscriptionService(s, 'pc');
    expect(sub.canBuy, isFalse);
    expect(await sub.buy(const StoreProduct(id: 'x', price: '₹1')),
        'Plans are bought in the Android app.');
    expect(await sub.storeProducts(const []), isEmpty);
  });
}
