import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/models/subscription_plan.dart';
import 'api_client.dart';
import 'play_store.dart';
import 'settings_service.dart';

/// What happened to a purchase, for the paywall to show.
enum BillingOutcome { unlocked, pending, canceled, failed }

class BillingEvent {
  const BillingEvent(this.outcome, [this.message]);

  final BillingOutcome outcome;
  final String? message;
}

/// The trial, the plans and Google Play Billing. Every purchase from the
/// store is sent to the server, which checks it with Google before the plan
/// unlocks; only then is it completed (acknowledged) in the store. A purchase
/// the server could not check yet stays unfinished, and the store hands it
/// back the next time the app starts.
class SubscriptionService extends ChangeNotifier {
  final SettingsService _settings;
  final ApiClient _api;
  final String deviceId;

  /// Google Play on Android; null where plans are bought elsewhere (the
  /// Windows and Mac apps use the plan bought on the phone).
  final AppStore? store;

  int trialDays = 7;

  /// Key id the server sends when it has no Razorpay keys (its dev fallback,
  /// local only): there is nothing real to pay with then.
  static const String devKeyId = 'rzp_test_dev';

  /// Whether [keyId] is a real Razorpay key (neither missing nor [devKeyId]).
  static bool isRealKey(String keyId) => keyId.isNotEmpty && keyId != devKeyId;

  /// Razorpay's public key id from /config (Windows and Mac apps).
  String razorpayKeyId = '';

  /// The auth Bearer token (wired from AuthService in main.dart).
  String? Function()? tokenProvider;

  /// The signed-in account's server id (wired from AuthService).
  String? Function()? userIdProvider;

  final StreamController<BillingEvent> _events =
      StreamController<BillingEvent>.broadcast();
  StreamSubscription<List<StorePurchase>>? _purchases;

  SubscriptionService(this._settings, this.deviceId,
      [ApiClient? api, this.store])
      : _api = api ?? ApiClient();

  /// Purchase results, for the paywall.
  Stream<BillingEvent> get events => _events.stream;

  /// Whether plans can be bought in this app (Google Play on Android).
  bool get canBuy => store != null;

  /// Whether an entitlement from the server is a paid plan (not the trial).
  static bool isPaid(Map<String, dynamic> ent) =>
      (ent['premium'] as bool? ?? false) &&
      ent['source'] is String &&
      ent['source'] != 'trial';

  /// The id passed to Google Play with a purchase, so the server only lets
  /// the account that bought a plan use it. Same as the server's
  /// GooglePlayVerifier::accountId.
  static String accountId(String userId) =>
      sha256.convert(utf8.encode('medikabiz:$userId')).toString();

  /// Starts listening to the store. Call once at startup: Play hands back
  /// purchases left unfinished last time as soon as someone listens.
  void start() {
    _purchases ??= store?.purchases.listen(_onPurchases);
  }

  @override
  void dispose() {
    _purchases?.cancel();
    _events.close();
    super.dispose();
  }

  /// Register/refresh the trial and pull the current entitlement, then cache it.
  Future<void> refresh() async {
    final String? token = tokenProvider?.call();
    // These endpoints require authentication; nothing to sync when logged out.
    if (token == null || token.isEmpty) return;

    // 1) Ensure the user's one-time trial (idempotent, server-enforced).
    final Map<String, dynamic>? trial =
        await _api.registerTrial(deviceId, token: token);
    if (trial != null) {
      final DateTime? ends = _parseDate(trial['trial_ends_at']);
      if (ends != null) await _settings.setTrialEndsAt(ends);
    }

    // 2) Entitlement = paid OR trial active (backend decides).
    final Map<String, dynamic>? ent =
        await _api.fetchEntitlement(deviceId, token: token);
    if (ent != null) {
      // Cache "paid premium" (and which plan, until when) separately from
      // the trial so the lock logic is correct even offline.
      await _settings.applyEntitlement(ent);
    }
    notifyListeners();
  }

  Future<List<SubscriptionPlan>> fetchPlans() async {
    final Map<String, dynamic>? config = await _api.fetchConfig();
    if (config == null) return <SubscriptionPlan>[];
    trialDays = (config['trial_days'] as num?)?.toInt() ?? 7;
    razorpayKeyId = (config['razorpay_key_id'] as String?) ?? '';
    final List<dynamic> plans = config['plans'] as List<dynamic>? ?? <dynamic>[];
    return plans
        .map((dynamic p) =>
            SubscriptionPlan.fromJson(Map<String, dynamic>.from(p as Map)))
        .where((SubscriptionPlan p) => !p.isFree) // paywall shows paid plans
        .toList();
  }

  /// The store's products for [plans], by product id. Empty when the store
  /// can't be reached (no Google Play on this phone).
  Future<Map<String, StoreProduct>> storeProducts(
      List<SubscriptionPlan> plans) async {
    final AppStore? s = store;
    if (s == null || !await s.isAvailable()) return <String, StoreProduct>{};
    return s.products(plans.map((SubscriptionPlan p) => p.productId).toSet());
  }

  /// Opens Google Play's payment sheet for [product] ([replacing]: the
  /// subscription it replaces, for a plan change). Returns a message when
  /// it can't; the result arrives later on [events].
  Future<String?> buy(StoreProduct product, {String? replacing}) async {
    final AppStore? s = store;
    if (s == null) return 'Plans are bought in the Android app.';
    final String? userId = userIdProvider?.call();
    if (userId == null || userId.isEmpty) {
      return 'Sign out and sign in again, then subscribe.';
    }
    try {
      final bool opened = await s.buy(product, accountId: accountId(userId), replacing: replacing);
      return opened ? null : 'Google Play could not start the payment.';
    } on ReplacedPlanNotHere {
      return 'Your plan was paid with a different Google account. Sign in to '
          'Google Play with the Google account you paid with, then change the plan.';
    } catch (e) {
      debugPrint('[Billing] buy failed: $e');
      return 'Google Play could not start the payment.';
    }
  }

  /// Asks Google Play for this Google account's plans (a new phone, or the
  /// app installed again); they arrive on the purchase stream.
  Future<void> restore() async => store?.restore();

  // ---- Razorpay: Windows and Mac apps only ----

  Future<Map<String, dynamic>?> validateCoupon(String code, int planId) =>
      _api.validateCoupon(
          code: code, planId: planId, token: tokenProvider?.call());

  Future<({int status, Map<String, dynamic>? body})> createOrder(
          int planId, String? couponCode,
          {String? token}) =>
      _api.createOrder(
          deviceId: deviceId,
          planId: planId,
          couponCode: couponCode,
          token: token);

  /// Verify a Razorpay payment (debug test mode); on success caches premium.
  Future<bool> verifyPayment({
    required int planId,
    required String orderId,
    required String paymentId,
    required String signature,
    String? couponCode,
    String? token,
  }) async {
    final Map<String, dynamic>? res = await _api.verifyPayment(
      deviceId: deviceId,
      planId: planId,
      orderId: orderId,
      paymentId: paymentId,
      signature: signature,
      couponCode: couponCode,
      token: token,
    );
    final bool ok = (res?['premium'] as bool?) ?? false;
    if (ok) {
      await _settings.setPremium(true);
      notifyListeners();
    }
    return ok;
  }

  Future<void> _onPurchases(List<StorePurchase> purchases) async {
    for (final StorePurchase p in purchases) {
      switch (p.status) {
        case StorePurchaseStatus.pending:
          _emit(BillingOutcome.pending,
              'Payment pending. Your plan starts once Google Play confirms it.');
        case StorePurchaseStatus.canceled:
          await _complete(p);
          _emit(BillingOutcome.canceled, 'Payment cancelled. You have not been charged.');
        case StorePurchaseStatus.error:
          await _complete(p);
          _emit(BillingOutcome.failed, 'Payment failed. You have not been charged.');
        case StorePurchaseStatus.purchased:
        case StorePurchaseStatus.restored:
          await _verify(p);
      }
    }
  }

  /// Sends [p] to the server, which checks it with Google.
  Future<void> _verify(StorePurchase p) async {
    final bool restored = p.status == StorePurchaseStatus.restored;
    final String? token = tokenProvider?.call();
    // Signed out: left unfinished, so Play hands it back after sign-in.
    if (token == null || token.isEmpty) return;

    final ({int status, Map<String, dynamic>? body}) r =
        await _api.verifyPlayPurchase(
      productId: p.productId,
      purchaseToken: p.token,
      deviceId: deviceId,
      token: token,
    );
    final Map<String, dynamic>? body = r.body;
    if (r.status == 200 && body != null) {
      final bool paid = isPaid(body);
      await _settings.applyEntitlement(body);
      await _complete(p);
      notifyListeners();
      if (paid) {
        _emit(BillingOutcome.unlocked, restored
            ? 'Your plan is restored.'
            : 'Thank you! Medikabiz Pro is unlocked.');
      } else if (restored) {
        _emit(BillingOutcome.failed, 'That plan has ended. Choose a plan to continue.');
      }
      return;
    }
    if (r.status == 202) {
      _emit(BillingOutcome.pending,
          'Payment pending. Your plan starts once Google Play confirms it.');
      return;
    }
    if (r.status == 403) {
      _emit(BillingOutcome.failed, restored
          ? 'The plan on this Google account belongs to another Medikabiz login.'
          : 'This purchase belongs to another Medikabiz login.');
      return;
    }
    if (r.status == 422) {
      _emit(BillingOutcome.failed,
          'Google Play could not confirm this payment. If you were charged, contact us.');
      return;
    }
    // Offline or the server/Google is down: Play keeps the purchase and hands
    // it back next time, so nothing is lost.
    _emit(BillingOutcome.failed,
        'Your payment is safe, but we could not confirm it yet. Open the app again with internet.');
  }

  Future<void> _complete(StorePurchase p) async {
    if (!p.needsCompleting) return;
    try {
      await store?.complete(p);
    } catch (e) {
      debugPrint('[Billing] complete failed: $e');
    }
  }

  void _emit(BillingOutcome outcome, String message) {
    if (!_events.isClosed) _events.add(BillingEvent(outcome, message));
  }

  DateTime? _parseDate(dynamic v) {
    if (v is String && v.isNotEmpty) return DateTime.tryParse(v)?.toLocal();
    return null;
  }
}
