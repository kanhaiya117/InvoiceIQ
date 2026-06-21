import 'package:cloud_functions/cloud_functions.dart';

class VerifiedEntitlement {
  const VerifiedEntitlement({
    required this.isPremium,
    required this.premiumType,
    required this.lifetimePurchased,
    this.trialStartDate,
    this.trialEndDate,
    this.subscriptionExpiryDate,
  });

  final bool isPremium;
  final String premiumType;
  final bool lifetimePurchased;
  final DateTime? trialStartDate;
  final DateTime? trialEndDate;
  final DateTime? subscriptionExpiryDate;

  factory VerifiedEntitlement.fromMap(Map<Object?, Object?> data) {
    DateTime? date(Object? value) =>
        value == null ? null : DateTime.tryParse(value.toString());
    return VerifiedEntitlement(
      isPremium: data['isPremium'] == true,
      premiumType: data['premiumType']?.toString() ?? 'free',
      lifetimePurchased: data['lifetimePurchased'] == true,
      trialStartDate: date(data['trialStartDate']),
      trialEndDate: date(data['trialEndDate']),
      subscriptionExpiryDate: date(data['subscriptionExpiryDate']),
    );
  }
}

class PurchaseVerificationService {
  PurchaseVerificationService({FirebaseFunctions? functions})
    : _injectedFunctions = functions;

  final FirebaseFunctions? _injectedFunctions;
  FirebaseFunctions get _functions =>
      _injectedFunctions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  Future<VerifiedEntitlement> refreshEntitlement() async {
    final result = await _functions
        .httpsCallable('getPremiumEntitlement')
        .call();
    return VerifiedEntitlement.fromMap(
      Map<Object?, Object?>.from(result.data as Map),
    );
  }

  Future<VerifiedEntitlement> verifyPurchase({
    required String productId,
    required String purchaseToken,
    required String source,
  }) async {
    final result = await _functions.httpsCallable('verifyPlayPurchase').call({
      'productId': productId,
      'purchaseToken': purchaseToken,
      'source': source,
    });
    return VerifiedEntitlement.fromMap(
      Map<Object?, Object?>.from(result.data as Map),
    );
  }
}
