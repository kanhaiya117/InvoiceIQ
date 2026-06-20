// ignore_for_file: unused_field, unused_element

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'billing_service.dart';
import 'trial_service.dart';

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
      trialEndDate != null && DateTime.now().isBefore(trialEndDate!);
  bool get subscriptionActive =>
      isPremium &&
      subscriptionExpiryDate != null &&
      DateTime.now().isBefore(subscriptionExpiryDate!);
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
  static const _cacheKey = 'premium_entitlement_v1';
  final _trialService = TrialService();
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<String>? _billingMessageSubscription;

  @override
  PremiumState build() {
    // Subscription, trial and Firestore entitlement initialization is
    // intentionally disabled for the current runnable release.
    return const PremiumState(
      initialized: true,
      isPremium: false,
      premiumType: 'free',
    );
  }

  Future<void> _initialize() async {
    await _loadForCurrentUser();
    if (BillingService.enabled) {
      try {
        await BillingService.instance.initialize(onPurchase: activatePurchase);
        _billingMessageSubscription = BillingService.instance.messageStream
            .listen((message) => state = state.copyWith(message: message));
      } catch (_) {
        // Billing is unavailable in widget tests and non-Play installations.
      }
    }
    try {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _loadForCurrentUser(),
      );
    } catch (_) {
      // Widget tests and offline startup can run before Firebase is available.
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
    final preferences = await SharedPreferences.getInstance();
    final trial = await _trialService.getOrCreate(userKey);
    final prefix = '${_cacheKey}_$userKey';
    var loaded = PremiumState(
      initialized: true,
      isPremium: preferences.getBool('${prefix}_premium') ?? false,
      premiumType: preferences.getString('${prefix}_type') ?? 'free',
      trialStartDate: trial.start,
      trialEndDate: trial.end,
      subscriptionExpiryDate: DateTime.tryParse(
        preferences.getString('${prefix}_expiry') ?? '',
      ),
      lifetimePurchased: preferences.getBool('${prefix}_lifetime') ?? false,
    );

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final data = snapshot.data();
        if (data != null) {
          loaded = loaded.copyWith(
            isPremium: data['isPremium'] as bool? ?? loaded.isPremium,
            premiumType: data['premiumType'] as String? ?? loaded.premiumType,
            trialStartDate: _date(data['trialStartDate']) ?? trial.start,
            trialEndDate: _date(data['trialEndDate']) ?? trial.end,
            subscriptionExpiryDate:
                _date(data['subscriptionExpiryDate']) ??
                loaded.subscriptionExpiryDate,
            lifetimePurchased:
                data['lifetimePurchased'] as bool? ?? loaded.lifetimePurchased,
          );
        }
      }
    } catch (_) {
      // Local entitlement remains available if Firestore is offline/disabled.
    }
    if (loaded.isPremium &&
        !loaded.lifetimePurchased &&
        !loaded.subscriptionActive) {
      loaded = loaded.copyWith(isPremium: false, premiumType: 'free');
    }
    state = loaded;
    await _persist();
  }

  DateTime? _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return DateTime.tryParse(value?.toString() ?? '');
  }

  Future<void> activatePurchase(String productId, DateTime purchaseDate) async {
    final isLifetime = productId == BillingService.lifetimeId;
    final duration = productId == BillingService.monthlyId
        ? const Duration(days: 31)
        : productId == BillingService.yearlyId
        ? const Duration(days: 366)
        : Duration.zero;
    state = state.copyWith(
      initialized: true,
      isPremium: true,
      premiumType: switch (productId) {
        BillingService.monthlyId => 'monthly',
        BillingService.yearlyId => 'yearly',
        BillingService.lifetimeId => 'lifetime',
        _ => 'premium',
      },
      subscriptionExpiryDate: isLifetime
          ? state.subscriptionExpiryDate
          : purchaseDate.add(duration),
      lifetimePurchased: isLifetime || state.lifetimePurchased,
    );
    await _persist();
  }

  Future<void> _persist() async {
    final userKey = await _userKey();
    final preferences = await SharedPreferences.getInstance();
    final prefix = '${_cacheKey}_$userKey';
    await Future.wait([
      preferences.setBool('${prefix}_premium', state.isPremium),
      preferences.setString('${prefix}_type', state.premiumType),
      preferences.setBool('${prefix}_lifetime', state.lifetimePurchased),
      if (state.subscriptionExpiryDate != null)
        preferences.setString(
          '${prefix}_expiry',
          state.subscriptionExpiryDate!.toIso8601String(),
        ),
    ]);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'isPremium': state.isPremium,
          'premiumType': state.premiumType,
          'trialStartDate': state.trialStartDate,
          'trialEndDate': state.trialEndDate,
          'subscriptionExpiryDate': state.subscriptionExpiryDate,
          'lifetimePurchased': state.lifetimePurchased,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {
      // Firestore synchronization retries on the next entitlement refresh.
    }
  }

  Future<void> restorePurchases() => BillingService.instance.restorePurchases();

  void clearMessage() => state = state.copyWith();
}
