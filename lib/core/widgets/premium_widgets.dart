import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/ad_service.dart';
import '../services/premium_service.dart';

class PremiumBanner extends ConsumerStatefulWidget {
  const PremiumBanner({super.key});

  @override
  ConsumerState<PremiumBanner> createState() => _PremiumBannerState();
}

class _PremiumBannerState extends ConsumerState<PremiumBanner> {
  BannerAd? ad;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    AdService.instance.readiness.addListener(_adServiceReady);
  }

  void _adServiceReady() {
    if (mounted) _syncAd();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAd();
  }

  void _syncAd() {
    final showAds = ref.read(premiumServiceProvider).shouldShowAds;
    if (!showAds || ad != null || !AdService.instance.initialized) return;
    final banner = BannerAd(
      adUnitId: AdService.bannerId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => loaded = true);
        },
        onAdFailedToLoad: (failedAd, _) {
          failedAd.dispose();
          if (mounted) setState(() => ad = null);
        },
      ),
    );
    ad = banner;
    banner.load();
  }

  @override
  void dispose() {
    AdService.instance.readiness.removeListener(_adServiceReady);
    ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showAds = ref.watch(
      premiumServiceProvider.select((state) => state.shouldShowAds),
    );
    if (!showAds) {
      ad?.dispose();
      ad = null;
      loaded = false;
      return const SizedBox.shrink();
    }
    if (ad == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncAd());
    }
    if (!loaded || ad == null) {
      return Container(
        height: 50,
        width: double.infinity,
        alignment: Alignment.center,
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        child: const Text(
          'Advertisement loading…',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
      );
    }
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(top: 4),
        child: SizedBox(
          width: ad!.size.width.toDouble(),
          height: ad!.size.height.toDouble(),
          child: AdWidget(ad: ad!),
        ),
      ),
    );
  }
}

class PremiumAccessBadge extends ConsumerWidget {
  const PremiumAccessBadge({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(premiumServiceProvider);
    if (!premium.hasPremiumAccess) return const SizedBox.shrink();
    final label = premium.trialActive
        ? 'Free trial'
        : premium.lifetimePurchased
        ? 'Lifetime'
        : 'Premium';
    return Chip(
      visualDensity: compact ? VisualDensity.compact : null,
      avatar: const Icon(Icons.workspace_premium, size: 17),
      label: Text(label),
    );
  }
}
