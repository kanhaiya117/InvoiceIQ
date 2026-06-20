import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

class BillingService {
  BillingService._();
  static final instance = BillingService._();

  static const monthlyId = 'premium_monthly';
  static const yearlyId = 'premium_yearly';
  static const lifetimeId = 'premium_lifetime';
  static const productIds = {monthlyId, yearlyId, lifetimeId};
  static const enabled = false;

  final _billing = InAppPurchase.instance;
  final _productsController =
      StreamController<List<ProductDetails>>.broadcast();
  final _messageController = StreamController<String>.broadcast();
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  Future<void> Function(String productId, DateTime purchaseDate)? _onPurchase;
  List<ProductDetails> _products = const [];
  bool _available = false;

  Stream<List<ProductDetails>> get productsStream => _productsController.stream;
  Stream<String> get messageStream => _messageController.stream;
  List<ProductDetails> get products => _products;
  bool get available => _available;

  Future<void> initialize({
    required Future<void> Function(String productId, DateTime purchaseDate)
    onPurchase,
  }) async {
    if (!enabled) return;
    _onPurchase = onPurchase;
    await _purchaseSubscription?.cancel();
    _purchaseSubscription = _billing.purchaseStream.listen(
      _handlePurchases,
      onError: (Object error) =>
          _messageController.add('Purchase update failed. Please retry.'),
    );
    _available = await _billing.isAvailable();
    if (!_available) {
      _messageController.add('Google Play Billing is unavailable.');
      return;
    }
    await refreshProducts();
  }

  Future<void> refreshProducts() async {
    if (!enabled || !_available) return;
    final response = await _billing.queryProductDetails(productIds);
    if (response.error != null) {
      _messageController.add(response.error!.message);
    }
    _products = response.productDetails;
    _productsController.add(_products);
  }

  Future<bool> purchase(String productId) async {
    if (!enabled) {
      _messageController.add('Google Play subscriptions are coming soon.');
      return false;
    }
    final product = _products.where((item) => item.id == productId).firstOrNull;
    if (product == null) {
      _messageController.add(
        'This product is not configured in Google Play Console.',
      );
      return false;
    }
    return _billing.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  Future<void> restorePurchases() async {
    if (!enabled) {
      _messageController.add('Google Play subscriptions are coming soon.');
      return;
    }
    await _billing.restorePurchases();
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) {
        _messageController.add('Purchase is pending.');
        continue;
      }
      if (purchase.status == PurchaseStatus.error) {
        _messageController.add(purchase.error?.message ?? 'Purchase failed.');
      }
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        // Production hook: verify purchase.verificationData.serverVerificationData
        // on a trusted backend before granting the final entitlement.
        final milliseconds =
            int.tryParse(purchase.transactionDate ?? '') ??
            DateTime.now().millisecondsSinceEpoch;
        await _onPurchase?.call(
          purchase.productID,
          purchase.status == PurchaseStatus.restored
              ? DateTime.now().toUtc()
              : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true),
        );
        _messageController.add(
          purchase.status == PurchaseStatus.restored
              ? 'Purchase restored.'
              : 'Premium activated.',
        );
      }
      if (purchase.pendingCompletePurchase) {
        await _billing.completePurchase(purchase);
      }
    }
  }

  Future<void> dispose() async {
    await _purchaseSubscription?.cancel();
    await _productsController.close();
    await _messageController.close();
  }
}
