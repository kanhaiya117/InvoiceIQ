import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'billing_service.dart';
import 'purchase_verification_service.dart';

class PremiumState {
  const PremiumState({
    this.initialized = false,
    this.isPremium = false,
    this.premiumType = 'free',
    this.trialStartDate,
    this.trialEndDate,
    this.subscriptionExpiryDate,
    this.lifetimePurchased = false,
    this.message,
  });

  final bool initialized;
  final bool isPremium;
  final String premiumType;
  final DateTime? trialStartDate;
  final DateTime? trialEndDate;
  final DateTime? subscriptionExpiryDate;
  final bool lifetimePurchased;
  final String? message;

  bool get trialActive =>
      trialEndDate != null &&
      DateTime.now().toUtc().isBefore(trialEndDate!.toUtc());
  bool get subscriptionActive =>
      isPremium &&
      subscriptionExpiryDate != null &&
      DateTime.now().toUtc().isBefore(subscriptionExpiryDate!.toUtc());
  bool get hasPremiumAccess =>
      trialActive || lifetimePurchased || subscriptionActive;
  bool get shouldShowAds => initialized && !hasPremiumAccess;
  bool get canBatchImport => hasPremiumAccess;

  PremiumState copyWith({
    bool? initialized,
    bool? isPremium,
    String? premiumType,
    DateTime? trialStartDate,
    DateTime? trialEndDate,
    DateTime? subscriptionExpiryDate,
    bool? lifetimePurchased,
    String? message,
  }) => PremiumState(
    initialized: initialized ?? this.initialized,
    isPremium: isPremium ?? this.isPremium,
    premiumType: premiumType ?? this.premiumType,
    trialStartDate: trialStartDate ?? this.trialStartDate,
    trialEndDate: trialEndDate ?? this.trialEndDate,
    subscriptionExpiryDate:
        subscriptionExpiryDate ?? this.subscriptionExpiryDate,
    lifetimePurchased: lifetimePurchased ?? this.lifetimePurchased,
    message: message,
  );
}

final premiumServiceProvider = NotifierProvider<PremiumService, PremiumState>(
  PremiumService.new,
);

class PremiumService extends Notifier<PremiumState> {
  static const _cacheKey = 'verified_premium_entitlement_v2';
  final _verification = PurchaseVerificationService();
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<String>? _billingMessageSubscription;

  @override
  PremiumState build() {
    ref.onDispose(() {
      _authSubscription?.cancel();
      _billingMessageSubscription?.cancel();
    });
    Future<void>.microtask(_initialize);
    return const PremiumState();
  }

  Future<void> _initialize() async {
    await _loadForCurrentUser();
    try {
      await BillingService.instance.initialize(
        onVerifyPurchase: _verifyPurchase,
      );
      _billingMessageSubscription ??= BillingService.instance.messageStream
          .listen((message) => state = state.copyWith(message: message));
      _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen(
        (_) => _loadForCurrentUser(),
      );
    } catch (_) {
      state = state.copyWith(initialized: true);
    }
  }

  Future<String> _userKey() async {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    } catch (_) {
      return 'guest';
    }
  }

  Future<void> _loadForCurrentUser() async {
    final userKey = await _userKey();
    final cached = await _readCache(userKey);
    if (cached != null) state = cached;
    try {
      if (userKey == 'guest') {
        state = const PremiumState(initialized: true);
        return;
      }
      final verified = await _verification.refreshEntitlement();
      await _applyVerified(verified, userKey);
    } catch (_) {
      state = (cached ?? const PremiumState()).copyWith(
        initialized: true,
        message: cached == null
            ? 'Sign in and connect to verify premium access.'
            : null,
      );
    }
  }

  Future<bool> _verifyPurchase(PurchaseDetails purchase) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      state = state.copyWith(
        message: 'Please sign in before purchasing Premium.',
      );
      return false;
    }
    final token = purchase.verificationData.serverVerificationData.trim();
    if (token.isEmpty) return false;
    final verified = await _verification.verifyPurchase(
      productId: purchase.productID,
      purchaseToken: token,
      source: purchase.verificationData.source,
    );
    await _applyVerified(verified, user.uid);
    return verified.isPremium ||
        verified.lifetimePurchased ||
        verified.trialEndDate != null;
  }

  Future<void> refresh() => _loadForCurrentUser();

  Future<void> _applyVerified(VerifiedEntitlement value, String userKey) async {
    state = PremiumState(
      initialized: true,
      isPremium: value.isPremium,
      premiumType: value.premiumType,
      trialStartDate: value.trialStartDate,
      trialEndDate: value.trialEndDate,
      subscriptionExpiryDate: value.subscriptionExpiryDate,
      lifetimePurchased: value.lifetimePurchased,
    );
    final preferences = await SharedPreferences.getInstance();
    final prefix = '${_cacheKey}_$userKey';
    await Future.wait([
      preferences.setBool('${prefix}_premium', state.isPremium),
      preferences.setString('${prefix}_type', state.premiumType),
      preferences.setBool('${prefix}_lifetime', state.lifetimePurchased),
      preferences.setString(
        '${prefix}_verified_at',
        DateTime.now().toUtc().toIso8601String(),
      ),
      if (state.trialStartDate != null)
        preferences.setString(
          '${prefix}_trial_start',
          state.trialStartDate!.toUtc().toIso8601String(),
        ),
      if (state.trialEndDate != null)
        preferences.setString(
          '${prefix}_trial_end',
          state.trialEndDate!.toUtc().toIso8601String(),
        ),
      if (state.subscriptionExpiryDate != null)
        preferences.setString(
          '${prefix}_expiry',
          state.subscriptionExpiryDate!.toUtc().toIso8601String(),
        ),
    ]);
  }

  Future<PremiumState?> _readCache(String userKey) async {
    if (userKey == 'guest') return null;
    final preferences = await SharedPreferences.getInstance();
    final prefix = '${_cacheKey}_$userKey';
    final verifiedAt = DateTime.tryParse(
      preferences.getString('${prefix}_verified_at') ?? '',
    );
    if (verifiedAt == null ||
        DateTime.now().toUtc().difference(verifiedAt).inHours > 24) {
      return null;
    }
    return PremiumState(
      initialized: true,
      isPremium: preferences.getBool('${prefix}_premium') ?? false,
      premiumType: preferences.getString('${prefix}_type') ?? 'free',
      lifetimePurchased: preferences.getBool('${prefix}_lifetime') ?? false,
      trialStartDate: DateTime.tryParse(
        preferences.getString('${prefix}_trial_start') ?? '',
      ),
      trialEndDate: DateTime.tryParse(
        preferences.getString('${prefix}_trial_end') ?? '',
      ),
      subscriptionExpiryDate: DateTime.tryParse(
        preferences.getString('${prefix}_expiry') ?? '',
      ),
    );
  }

  Future<void> restorePurchases() async {
    await BillingService.instance.restorePurchases();
    await refresh();
  }

  void clearMessage() => state = state.copyWith();
}
