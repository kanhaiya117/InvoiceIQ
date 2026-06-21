import 'package:cloud_firestore/cloud_firestore.dart';

class PremiumPlanConfig {
  const PremiumPlanConfig({
    required this.productId,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.displayOrder,
    required this.indiaReferencePrice,
  });

  final String productId;
  final String title;
  final String subtitle;
  final bool enabled;
  final int displayOrder;
  final String indiaReferencePrice;

  factory PremiumPlanConfig.fromMap(String productId, Map<String, dynamic> data) {
    return PremiumPlanConfig(
      productId: productId,
      title: data['title']?.toString() ?? productId,
      subtitle: data['subtitle']?.toString() ?? '',
      enabled: data['enabled'] as bool? ?? true,
      displayOrder: (data['displayOrder'] as num?)?.toInt() ?? 99,
      indiaReferencePrice: data['indiaReferencePrice']?.toString() ?? '',
    );
  }
}

class PremiumCatalog {
  const PremiumCatalog({required this.plans, required this.benefits});
  final List<PremiumPlanConfig> plans;
  final List<String> benefits;
}

class PremiumCatalogService {
  static const fallback = PremiumCatalog(
    plans: [
      PremiumPlanConfig(
        productId: 'premium_monthly',
        title: 'Monthly',
        subtitle: 'Flexible monthly access',
        enabled: true,
        displayOrder: 1,
        indiaReferencePrice: '₹49',
      ),
      PremiumPlanConfig(
        productId: 'premium_yearly',
        title: 'Yearly',
        subtitle: 'Best subscription value',
        enabled: true,
        displayOrder: 2,
        indiaReferencePrice: '₹499',
      ),
      PremiumPlanConfig(
        productId: 'premium_lifetime',
        title: 'Lifetime',
        subtitle: 'Pay once, keep premium forever',
        enabled: true,
        displayOrder: 3,
        indiaReferencePrice: '₹4999',
      ),
    ],
    benefits: [
      'No Ads',
      'Unlimited Usage',
      'Multiple Files & Folder Import',
      'Batch AI Invoice Processing',
      'PDF Export',
      'Backup & Sync',
    ],
  );

  Future<PremiumCatalog> load() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('appConfig')
          .doc('premiumPlans')
          .get();
      final data = snapshot.data();
      final rawPlans = data?['plans'];
      if (rawPlans is! Map) return fallback;
      final plans = <PremiumPlanConfig>[];
      for (final entry in rawPlans.entries) {
        if (entry.value is Map) {
          plans.add(PremiumPlanConfig.fromMap(
            entry.key.toString(),
            Map<String, dynamic>.from(entry.value as Map),
          ));
        }
      }
      plans.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
      final benefits = (data?['benefits'] as List?)
              ?.map((value) => value.toString())
              .where((value) => value.trim().isNotEmpty)
              .toList() ??
          fallback.benefits;
      return plans.isEmpty ? fallback : PremiumCatalog(plans: plans, benefits: benefits);
    } catch (_) {
      return fallback;
    }
  }
}