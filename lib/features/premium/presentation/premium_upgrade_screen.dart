import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/services/billing_service.dart';
import '../../../core/services/premium_catalog_service.dart';
import '../../../core/services/premium_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/premium_widgets.dart';

class PremiumUpgradeScreen extends ConsumerStatefulWidget {
  const PremiumUpgradeScreen({super.key});

  @override
  ConsumerState<PremiumUpgradeScreen> createState() => _PremiumUpgradeScreenState();
}

class _PremiumUpgradeScreenState extends ConsumerState<PremiumUpgradeScreen> {
  List<ProductDetails> products = BillingService.instance.products;
  PremiumCatalog catalog = PremiumCatalogService.fallback;
  StreamSubscription<List<ProductDetails>>? productsSubscription;
  StreamSubscription<String>? messageSubscription;
  String? buying;
  bool loadingCatalog = true;

  @override
  void initState() {
    super.initState();
    productsSubscription = BillingService.instance.productsStream.listen((value) {
      if (mounted) setState(() => products = value);
    });
    messageSubscription = BillingService.instance.messageStream.listen((message) {
      if (!mounted) return;
      setState(() => buying = null);
      showMessage(context, message);
    });
    _load();
  }

  Future<void> _load() async {
    final loaded = await PremiumCatalogService().load();
    await BillingService.instance.refreshProducts();
    if (mounted) {
      setState(() {
        catalog = loaded;
        products = BillingService.instance.products;
        loadingCatalog = false;
      });
    }
  }

  @override
  void dispose() {
    productsSubscription?.cancel();
    messageSubscription?.cancel();
    super.dispose();
  }

  ProductDetails? product(String id) => products.where((item) => item.id == id).firstOrNull;

  Future<void> buy(String id) async {
    setState(() => buying = id);
    final started = await BillingService.instance.purchase(id);
    if (!started && mounted) setState(() => buying = null);
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(premiumServiceProvider);
    final trialDays = premium.trialEndDate?.difference(DateTime.now()).inDays.clamp(0, 7);
    final enabledPlans = catalog.plans.where((plan) => plan.enabled).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Upgrade to Premium')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Center(child: PremiumAccessBadge()),
            const SizedBox(height: 8),
            Text(
              premium.trialActive
                  ? 'Your free premium trial is active${trialDays == null ? '' : ' • $trialDays days remaining'}.'
                  : premium.hasPremiumAccess
                      ? 'Premium is active on this account.'
                      : 'Remove ads and unlock unlimited invoice processing.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            const Text(
              'Prices are loaded from Google Play for your Play country. Purchases must be tested from an Internal/Closed testing Play Store installation.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 18),
            if (loadingCatalog)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else
              for (final plan in enabledPlans)
                _PlanCard(
                  title: plan.title,
                  subtitle: plan.subtitle,
                  price: product(plan.productId)?.price ?? 'Unavailable on this Play account',
                  recommended: plan.productId == BillingService.yearlyId,
                  loading: buying == plan.productId,
                  enabled: product(plan.productId) != null && buying == null,
                  onTap: () => buy(plan.productId),
                ),
            const SectionTitle('Premium Benefits'),
            for (final benefit in catalog.benefits)
              ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle, color: AppColors.success),
                title: Text(benefit),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: buying == null
                  ? () async {
                      setState(() => buying = 'restore');
                      await ref.read(premiumServiceProvider.notifier).restorePurchases();
                      if (mounted) setState(() => buying = null);
                    }
                  : null,
              icon: const Icon(Icons.restore),
              label: Text(buying == 'restore' ? 'Restoring…' : 'Restore Purchase'),
            ),
            const SizedBox(height: 10),
            const Text(
              'India prices are configured in Play Console as ₹49 monthly, ₹499 yearly and ₹4999 lifetime. Other countries use their own Play Console regional prices and taxes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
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
              child: const Icon(Icons.workspace_premium, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                      if (recommended) ...[
                        const SizedBox(width: 8),
                        const Chip(visualDensity: VisualDensity.compact, label: Text('BEST VALUE')),
                      ],
                    ],
                  ),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 8),
                  loading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(
                          price,
                          style: TextStyle(
                            color: enabled ? AppColors.primary : AppColors.muted,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: enabled ? AppColors.primary : AppColors.muted),
          ],
        ),
      ),
    ),
  );
}