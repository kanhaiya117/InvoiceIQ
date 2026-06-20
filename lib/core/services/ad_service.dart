import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  AdService._();
  static final instance = AdService._();

  static const _liveBannerId = 'ca-app-pub-3635529617309575/6298891016';
  static const _liveInterstitialId = 'ca-app-pub-3635529617309575/4789112610';
  static const _testBannerId = 'ca-app-pub-3940256099942544/9214589741';
  static const _testInterstitialId = 'ca-app-pub-3940256099942544/1033173712';
  static const _forceTestAds = bool.fromEnvironment('USE_TEST_ADS');

  static bool get useTestAds => kDebugMode || _forceTestAds;
  static String get bannerId => useTestAds ? _testBannerId : _liveBannerId;
  static String get interstitialId =>
      useTestAds ? _testInterstitialId : _liveInterstitialId;

  InterstitialAd? _interstitial;
  bool _loadingInterstitial = false;
  bool _initialized = false;
  final ValueNotifier<bool> readiness = ValueNotifier(false);

  bool get initialized => _initialized;

  Future<void> initialize() async {
    await MobileAds.instance.initialize();
    _initialized = true;
    readiness.value = true;
    loadInterstitial();
  }

  void loadInterstitial() {
    if (!_initialized) return;
    if (_loadingInterstitial || _interstitial != null) return;
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitial = ad;
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
          _interstitial = null;
        },
      ),
    );
  }

  Future<void> showInterstitial({
    required bool enabled,
    required VoidCallback onComplete,
  }) async {
    if (!enabled) {
      onComplete();
      return;
    }
    if (!_initialized) {
      try {
        await initialize();
      } catch (_) {
        onComplete();
        return;
      }
    }
    if (_interstitial == null) {
      loadInterstitial();
      for (var attempt = 0; attempt < 10 && _interstitial == null; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    if (_interstitial == null) {
      onComplete();
      return;
    }
    final ad = _interstitial!;
    _interstitial = null;
    var completed = false;
    void finish() {
      if (completed) return;
      completed = true;
      onComplete();
      loadInterstitial();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        finish();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        finish();
      },
    );
    ad.show();
  }
}
