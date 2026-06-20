import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/presentation/splash_screen.dart';
import 'shared/providers/app_preferences.dart';

class InvoiceVaultApp extends ConsumerWidget {
  const InvoiceVaultApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    return MaterialApp(
      title: 'InvoiceVault AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: preferences.themeMode,
      home: const SplashScreen(),
    );
  }
}
