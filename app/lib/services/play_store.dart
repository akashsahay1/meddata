import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show ReplacementMode;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// A plan for sale in the store, with the store's own formatted price
/// (Play policy: show the price Google Play gives, e.g. "₹99.00").
class StoreProduct {
  const StoreProduct({required this.id, required this.price, this.details});

  final String id;
  final String price;
  final ProductDetails? details;
}

enum StorePurchaseStatus { pending, purchased, restored, error, canceled }

/// One purchase update from the store.
class StorePurchase {
  const StorePurchase({
    required this.productId,
    required this.token,
    required this.status,
    this.error,
    this.needsCompleting = false,
    this.raw,
  });

  final String productId;

  /// The purchase token the server checks with Google.
  final String token;
  final StorePurchaseStatus status;
  final String? error;

  /// Not yet acknowledged: must be completed once the server accepted it.
  final bool needsCompleting;
  final PurchaseDetails? raw;
}

/// Changing plan, but Google Play has no purchase of the current plan for
/// the Google account on this phone (it was paid with another account).
class ReplacedPlanNotHere implements Exception {
  const ReplacedPlanNotHere();
}

/// What the app needs from an app store. [PlayStore] is Google Play; tests
/// use a fake.
abstract class AppStore {
  /// Every purchase update, including ones left unfinished last time.
  Stream<List<StorePurchase>> get purchases;
  Future<bool> isAvailable();
  Future<Map<String, StoreProduct>> products(Set<String> ids);

  /// Opens the store's payment sheet. [accountId] ties the purchase to the
  /// signed-in Medikabiz account (Play's obfuscatedAccountId). [replacing]
  /// is the subscription this one replaces (a plan change: Play ends the
  /// old one and credits its unused days), or null for a new plan.
  Future<bool> buy(StoreProduct product, {required String accountId, String? replacing});
  Future<void> restore();
  Future<void> complete(StorePurchase purchase);
}

/// Google Play Billing (Android), through the in_app_purchase plugin.
class PlayStore implements AppStore {
  PlayStore([InAppPurchase? iap]) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  Stream<List<StorePurchase>> get purchases => _iap.purchaseStream.map(
      (List<PurchaseDetails> list) => list.map(_purchase).toList());

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<Map<String, StoreProduct>> products(Set<String> ids) async {
    final ProductDetailsResponse res = await _iap.queryProductDetails(ids);
    final Map<String, StoreProduct> out = <String, StoreProduct>{};
    for (final ProductDetails d in res.productDetails) {
      // A subscription comes back once per offer; sell its base plan (the
      // offer without an offerId), else the first one Play lists.
      final bool basePlan = d is! GooglePlayProductDetails ||
          d.subscriptionIndex == null ||
          d.productDetails.subscriptionOfferDetails![d.subscriptionIndex!]
                  .offerId ==
              null;
      if (out.containsKey(d.id) && !basePlan) continue;
      out[d.id] = StoreProduct(id: d.id, price: d.price, details: d);
    }
    return out;
  }

  @override
  Future<bool> buy(StoreProduct product, {required String accountId, String? replacing}) async {
    ChangeSubscriptionParam? change;
    if (replacing != null) {
      final QueryPurchaseDetailsResponse past = await _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases();
      final GooglePlayPurchaseDetails? old = past.pastPurchases
          .where((GooglePlayPurchaseDetails p) => p.productID == replacing)
          .firstOrNull;
      if (old == null) throw const ReplacedPlanNotHere();
      change = ChangeSubscriptionParam(
          oldPurchaseDetails: old, replacementMode: ReplacementMode.withTimeProration);
    }
    return _iap.buyNonConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: product.details!,
        applicationUserName: accountId,
        changeSubscriptionParam: change,
      ),
    );
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Future<void> complete(StorePurchase purchase) async {
    final PurchaseDetails? raw = purchase.raw;
    if (raw != null && raw.pendingCompletePurchase) {
      await _iap.completePurchase(raw);
    }
  }

  static StorePurchase _purchase(PurchaseDetails p) => StorePurchase(
        productId: p.productID,
        token: p.verificationData.serverVerificationData,
        status: switch (p.status) {
          PurchaseStatus.pending => StorePurchaseStatus.pending,
          PurchaseStatus.purchased => StorePurchaseStatus.purchased,
          PurchaseStatus.restored => StorePurchaseStatus.restored,
          PurchaseStatus.error => StorePurchaseStatus.error,
          PurchaseStatus.canceled => StorePurchaseStatus.canceled,
        },
        error: p.error?.message,
        needsCompleting: p.pendingCompletePurchase,
        raw: p,
      );
}
