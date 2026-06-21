import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

class BillingService {
  BillingService._();
  static final instance = BillingService._();

  static const monthlyId = 'premium_monthly';
  static const yearlyId = 'premium_yearly';
  static const lifetimeId = 'premium_lifetime';
  static const productIds = {monthlyId, yearlyId, lifetimeId};
  static const enabled = true;

  final _billing = InAppPurchase.instance;
  final _productsController =
      StreamController<List<ProductDetails>>.broadcast();
  final _messageController = StreamController<String>.broadcast();
  // Kept alive for the singleton lifetime so Play updates continue streaming.
  // ignore: unused_field
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  Future<bool> Function(PurchaseDetails purchase)? _onVerifyPurchase;
  List<ProductDetails> _products = const [];
  bool _available = false;
  bool _initialized = false;

  Stream<List<ProductDetails>> get productsStream => _productsController.stream;
  Stream<String> get messageStream => _messageController.stream;
  List<ProductDetails> get products => _products;
  bool get available => _available;

  Future<void> initialize({
    required Future<bool> Function(PurchaseDetails purchase) onVerifyPurchase,
  }) async {
    _onVerifyPurchase = onVerifyPurchase;
    if (_initialized) return;
    _initialized = true;
    _purchaseSubscription = _billing.purchaseStream.listen(
      _handlePurchases,
      onError: (Object error) =>
          _messageController.add('Purchase update failed. Please retry.'),
    );
    _available = await _billing.isAvailable();
    if (!_available) {
      _messageController.add(
        'Google Play Billing is unavailable. Install the app from a Play testing track.',
      );
      return;
    }
    await refreshProducts();
  }

  Future<void> refreshProducts() async {
    if (!_available) return;
    final response = await _billing.queryProductDetails(productIds);
    if (response.error != null) _messageController.add(response.error!.message);
    if (response.notFoundIDs.isNotEmpty) {
      _messageController.add(
        'Products not active in Play Console: ${response.notFoundIDs.join(', ')}',
      );
    }
    _products = response.productDetails;
    _productsController.add(_products);
  }

  Future<bool> purchase(String productId) async {
    final product = _products.where((item) => item.id == productId).firstOrNull;
    if (!_available || product == null) {
      _messageController.add(
        'This product is unavailable. Confirm that its Play Console base plan is active, then install the app from the Play testing opt-in link.',
      );
      return false;
    }
    return _billing.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  Future<void> restorePurchases() async {
    if (!_available) {
      _messageController.add('Google Play Billing is unavailable.');
      return;
    }
    await _billing.restorePurchases();
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) {
        _messageController.add('Purchase is pending in Google Play.');
        continue;
      }
      if (purchase.status == PurchaseStatus.error) {
        _messageController.add(
          purchase.error?.message ??
              'Purchase failed. Install InvoiceIQ from the Play testing opt-in link and use an authorized tester account.',
        );
        continue;
      }
      if (purchase.status == PurchaseStatus.canceled) {
        _messageController.add('Purchase cancelled.');
        continue;
      }
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        try {
          final verified = await _onVerifyPurchase?.call(purchase) ?? false;
          if (!verified) {
            _messageController.add(
              'Purchase could not be verified. It was not activated.',
            );
            continue;
          }
          if (purchase.pendingCompletePurchase) {
            await _billing.completePurchase(purchase);
          }
          _messageController.add(
            purchase.status == PurchaseStatus.restored
                ? 'Purchase restored and verified.'
                : 'Premium purchase verified and activated.',
          );
        } catch (_) {
          _messageController.add(
            'Secure verification failed. Check your connection and use Restore Purchase.',
          );
        }
      }
    }
  }
}
