import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/premium_widgets.dart';
import '../../../core/services/ad_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/providers/company_profile.dart';
import '../../../shared/providers/invoice_store.dart';
import '../../invoice_upload/presentation/batch_upload_screen.dart';
import '../../screens/app_screens.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int index = 0;
  bool dashboardRendered = false;
  bool setupDialogOpen = false;
  StreamSubscription<String>? notificationSubscription;

  static const pages = [
    DashboardScreen(),
    CabinetScreen(),
    SearchScreen(),
    ReportsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    notificationSubscription = NotificationService.invoiceTapStream.listen(
      _openInvoice,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() => dashboardRendered = true);
      final initialInvoice = NotificationService.consumeInitialInvoiceId();
      if (initialInvoice != null) _openInvoice(initialInvoice);
      try {
        await AdService.instance.initialize();
      } catch (_) {
        // Dashboard remains usable if ads are unavailable.
      }
    });
  }

  @override
  void dispose() {
    notificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _openInvoice(String invoiceId) async {
    if (!mounted) return;
    for (var attempt = 0; attempt < 10; attempt++) {
      final exists = ref
          .read(invoiceStoreProvider)
          .any((invoice) => invoice.id == invoiceId);
      if (exists) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => InvoiceDetailsScreen(invoiceId: invoiceId),
          ),
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  Future<void> _showCompanySetup(CompanyProfileState profile) async {
    if (setupDialogOpen ||
        profile.isComplete ||
        !profile.initialized ||
        !mounted) {
      return;
    }
    setupDialogOpen = true;
    final company = TextEditingController(text: profile.companyName);
    final owner = TextEditingController(text: profile.ownerName);
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          icon: const Icon(
            Icons.business_rounded,
            color: AppColors.primary,
            size: 34,
          ),
          title: const Text('Set up your company'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Saved securely to your account and restored after reinstalling the app.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: company,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Company name',
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Company name is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: owner,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Owner name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Owner name is required'
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                if (formKey.currentState?.validate() != true) return;
                await ref
                    .read(companyProfileProvider.notifier)
                    .save(companyName: company.text, ownerName: owner.text);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Save company'),
            ),
          ],
        ),
      ),
    );
    company.dispose();
    owner.dispose();
    setupDialogOpen = false;
  }

  void upload() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BatchUploadScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(companyProfileProvider);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showCompanySetup(profile),
    );
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(index: index, children: pages),
          ),
          if (dashboardRendered && (index == 0 || index == 2 || index == 3))
            const PremiumBanner(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: upload,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.add),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: context.tr('Dashboard'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.folder_outlined),
            selectedIcon: const Icon(Icons.folder),
            label: context.tr('Cabinet'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.search),
            label: context.tr('Search'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_outlined),
            selectedIcon: const Icon(Icons.bar_chart),
            label: context.tr('Reports'),
          ),
        ],
      ),
    );
  }
}
