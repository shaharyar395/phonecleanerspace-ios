import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'adjust_tracker.dart';
import 'ads.dart';
import 'analytics.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

/// StoreKit subscriptions (via in_app_purchase). Mirrors Android BillingManager:
/// Premium and Premium Plus, each monthly or yearly.
///
/// Create these auto-renewable subscriptions in App Store Connect (one group):
///   premium_monthly, premium_yearly, plus_monthly, plus_yearly
class BillingService {
  BillingService._();

  static final BillingService instance = BillingService._();

  static const premiumMonthly = 'premium_monthly';
  static const premiumYearly = 'premium_yearly';
  static const plusMonthly = 'plus_monthly';
  static const plusYearly = 'plus_yearly';
  static const ids = {premiumMonthly, premiumYearly, plusMonthly, plusYearly};

  final _iap = InAppPurchase.instance;
  final Map<String, ProductDetails> products = {};
  StreamSubscription<List<PurchaseDetails>>? _sub;
  Completer<String?>? _pending;

  /// Called with 'premium' / 'plus' when a purchase or restore is verified on the device.
  void Function(String plan)? onEntitled;

  bool available = false;

  Future<void> init() async {
    if (_sub != null) return;
    try {
      available = await _iap.isAvailable();
      if (!available) return;
      _sub = _iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      final res = await _iap.queryProductDetails(ids);
      for (final p in res.productDetails) {
        products[p.id] = p;
      }
    } catch (_) {
      available = false;
    }
  }

  /// Store price in the user's currency, or [fallback] before the store answers.
  String price(String id, String fallback) => products[id]?.price ?? fallback;

  static String planFor(String productId) => productId.startsWith('plus') ? 'plus' : 'premium';

  /// Starts a purchase. Returns null on success, or an error message.
  Future<String?> buy(String productId) async {
    AdService.instance.suppressNextAppOpen();
    await init();
    final product = products[productId];
    if (product == null) {
      if (kDebugMode) {
        // Debug builds only: lets Cursor test Premium before App Store Connect is set up.
        onEntitled?.call(planFor(productId));
        return null;
      }
      await AppAnalytics.instance.billingFailed('plan_unavailable', 'plan_unavailable');
      AppAnalytics.instance.purchaseResult(status: 'failed', productId: productId, errorCode: 'billing_unavailable');
      return 'The App Store is not available right now. Try again later.';
    }
    final offer = AppAnalytics.instance.offerForProduct(product);
    AppAnalytics.instance.beginCheckout(
      productId: productId,
      value: product.rawPrice,
      currency: product.currencyCode,
      offerType: offer,
      trialDays: AppAnalytics.instance.trialDays(product),
    );
    _pending = Completer<String?>();
    try {
      await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
    } catch (e) {
      _pending = null;
      await AppAnalytics.instance.billingFailed('billing_unavailable', e.runtimeType.toString());
      AppAnalytics.instance.purchaseResult(status: 'failed', productId: productId, errorCode: 'billing_unavailable');
      return 'Purchase could not start. Try again.';
    }
    return _pending!.future.timeout(const Duration(minutes: 5), onTimeout: () {
      AppAnalytics.instance.purchaseResult(status: 'failed', productId: productId, errorCode: 'billing_unavailable');
      AppAnalytics.instance.billingFailed('err_timeout', 'timeout');
      return 'Purchase timed out.';
    });
  }

  Future<void> restore() async {
    try {
      await init();
      if (!available) {
        await AppAnalytics.instance.billingFailed('billing_unavailable', 'billing_unavailable');
        return;
      }
      await _iap.restorePurchases();
    } catch (e) {
      await AppAnalytics.instance.billingFailed('billing_unavailable', e.runtimeType.toString());
    }
  }

  /// Apple's offer-code redemption sheet (iOS 14+).
  Future<void> presentRedeemSheet() async {
    AdService.instance.suppressNextAppOpen();
    try {
      await _iap
          .getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>()
          .presentCodeRedemptionSheet();
    } catch (_) {}
  }

  void _onPurchases(List<PurchaseDetails> list) {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
          AdjustTracker.trialStarted();
          AppAnalytics.instance.purchaseResult(
            status: 'purchased',
            productId: p.productID,
            transactionId: p.purchaseID,
          );
          onEntitled?.call(planFor(p.productID));
          _complete(null);
        case PurchaseStatus.restored:
          AppAnalytics.instance.purchaseResult(status: 'restored', productId: p.productID, transactionId: p.purchaseID);
          onEntitled?.call(planFor(p.productID));
          _complete(null);
        case PurchaseStatus.error:
          final code = _billingCode(p.error?.message);
          AppAnalytics.instance.purchaseResult(
            status: code == 'user_cancelled' ? 'cancelled' : 'failed',
            productId: p.productID,
            errorCode: code,
          );
          if (code != 'user_cancelled') {
            AppAnalytics.instance.billingFailed(code, p.error?.message ?? 'purchase_failed');
          }
          _complete(p.error?.message ?? 'Purchase failed.');
        case PurchaseStatus.canceled:
          AppAnalytics.instance.purchaseResult(status: 'cancelled', productId: p.productID, errorCode: 'user_cancelled');
          _complete('Purchase cancelled.');
        case PurchaseStatus.pending:
          break;
      }
      if (p.pendingCompletePurchase) _iap.completePurchase(p);
    }
  }

  String _billingCode(String? message) {
    final text = (message ?? '').toLowerCase();
    if (text.contains('cancel')) return 'user_cancelled';
    if (text.contains('already')) return 'item_already_owned';
    return 'billing_unavailable';
  }

  void _complete(String? error) {
    final c = _pending;
    _pending = null;
    if (c != null && !c.isCompleted) c.complete(error);
  }
}
