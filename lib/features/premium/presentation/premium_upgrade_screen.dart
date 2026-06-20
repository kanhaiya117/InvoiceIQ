import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/services/billing_service.dart';
import '../../../core/services/premium_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/premium_widgets.dart';

class PremiumUpgradeScreen extends ConsumerStatefulWidget {
  const PremiumUpgradeScreen({super.key});

  @override
  ConsumerState<PremiumUpgradeScreen> createState() =>
      _PremiumUpgradeScreenState();
}

class _PremiumUpgradeScreenState extends ConsumerState<PremiumUpgradeScreen> {
  List<ProductDetails> products = BillingService.instance.products;
  StreamSubscription<List<ProductDetails>>? productsSubscription;
  StreamSubscription<String>? messageSubscription;
  String? buying;

  @override
  void initState() {
    super.initState();
    productsSubscription = BillingService.instance.productsStream.listen((
      value,
    ) {
      if (mounted) setState(() => products = value);
    });
    messageSubscription = BillingService.instance.messageStream.listen((
      message,
    ) {
      if (mounted) {
        setState(() => buying = null);
        showMessage(context, message);
      }
    });
    BillingService.instance.refreshProducts();
  }

  @override
  void dispose() {
    productsSubscription?.cancel();
    messageSubscription?.cancel();
    super.dispose();
  }

  ProductDetails? product(String id) =>
      products.where((item) => item.id == id).firstOrNull;

  String fallbackPrice(String productId) {
    final country = PlatformDispatcher.instance.locale.countryCode;
    final india = country == 'IN';
    final europe = const {
      'AT',
      'BE',
      'CY',
      'DE',
      'EE',
      'ES',
      'FI',
      'FR',
      'GR',
      'HR',
      'IE',
      'IT',
      'LT',
      'LU',
      'LV',
      'MT',
      'NL',
      'PT',
      'SI',
      'SK',
    }.contains(country);
    return switch (productId) {
      BillingService.monthlyId =>
        india
            ? '₹49'
            : europe
            ? '€1.99'
            : '\$1.99',
      BillingService.yearlyId =>
        india
            ? '₹499'
            : europe
            ? '€19.99'
            : '\$19.99',
      _ =>
        india
            ? '₹2499'
            : europe
            ? '€29.99'
            : '\$29.99',
    };
  }

  Future<void> buy(String id) async {
    setState(() => buying = id);
    final started = await BillingService.instance.purchase(id);
    if (!started && mounted) setState(() => buying = null);
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(premiumServiceProvider);
    final trialDays = premium.trialEndDate
        ?.difference(DateTime.now())
        .inDays
        .clamp(0, 7);
    return Scaffold(
      appBar: AppBar(title: const Text('Upgrade to Premium')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Center(child: PremiumAccessBadge()),
          const SizedBox(height: 8),
          Text(
            !BillingService.enabled
                ? 'Premium subscriptions will be enabled in a later update. Your 7-day trial remains available.'
                : premium.trialActive
                ? 'Your free premium trial is active${trialDays == null ? '' : ' • $trialDays days remaining'}.'
                : premium.hasPremiumAccess
                ? 'Premium is active on this account.'
                : 'Remove ads and unlock unlimited invoice processing.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          _PlanCard(
            title: 'Monthly',
            subtitle: 'Flexible monthly access',
            price:
                product(BillingService.monthlyId)?.price ??
                fallbackPrice(BillingService.monthlyId),
            recommended: false,
            loading: buying == BillingService.monthlyId,
            enabled: BillingService.enabled,
            onTap: () => buy(BillingService.monthlyId),
          ),
          _PlanCard(
            title: 'Yearly',
            subtitle: 'Best subscription value',
            price:
                product(BillingService.yearlyId)?.price ??
                fallbackPrice(BillingService.yearlyId),
            recommended: true,
            loading: buying == BillingService.yearlyId,
            enabled: BillingService.enabled,
            onTap: () => buy(BillingService.yearlyId),
          ),
          _PlanCard(
            title: 'Lifetime',
            subtitle: 'Pay once, keep premium forever',
            price:
                product(BillingService.lifetimeId)?.price ??
                fallbackPrice(BillingService.lifetimeId),
            recommended: false,
            loading: buying == BillingService.lifetimeId,
            enabled: BillingService.enabled,
            onTap: () => buy(BillingService.lifetimeId),
          ),
          const SectionTitle('Premium Benefits'),
          for (final benefit in const [
            'No Ads',
            'Unlimited Usage',
            'Premium Features',
            'Multiple Files & Folder Import',
            'PDF Export',
            'Backup & Sync',
          ])
            ListTile(
              dense: true,
              leading: const Icon(Icons.check_circle, color: AppColors.success),
              title: Text(benefit),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: BillingService.enabled && buying == null
                ? () async {
                    setState(() => buying = 'restore');
                    await ref
                        .read(premiumServiceProvider.notifier)
                        .restorePurchases();
                  }
                : null,
            icon: const Icon(Icons.restore),
            label: Text(
              buying == 'restore' ? 'Restoring…' : 'Restore Purchase',
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Prices and taxes are confirmed by Google Play. Subscriptions renew automatically unless cancelled in Google Play.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.subtitle,
    required this.price,
    required this.recommended,
    required this.loading,
    required this.enabled,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final String price;
  final bool recommended;
  final bool loading;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: recommended ? AppColors.primary.withValues(alpha: .06) : null,
    child: InkWell(
      onTap: loading || !enabled ? null : onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.workspace_premium,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (recommended) ...[
                        const SizedBox(width: 8),
                        const Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('BEST VALUE'),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    enabled ? price : 'Coming soon',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ],
        ),
      ),
    ),
  );
}
