import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/premium_widgets.dart';
import '../../../core/services/ad_service.dart';
import '../../invoice_upload/presentation/batch_upload_screen.dart';
import '../../screens/app_screens.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;
  bool dashboardRendered = false;

  static const pages = [
    DashboardScreen(),
    CabinetScreen(),
    SearchScreen(),
    ReportsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() => dashboardRendered = true);
      try {
        await AdService.instance.initialize();
      } catch (_) {
        // Dashboard remains usable if ads are unavailable.
      }
    });
  }

  void upload() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BatchUploadScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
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
