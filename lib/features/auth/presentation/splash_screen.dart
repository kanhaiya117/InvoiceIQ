import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/services/firebase_auth_service.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../dashboard/presentation/home_shell.dart';
import 'login_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const _bypassAuth = bool.fromEnvironment('BYPASS_AUTH_FOR_TEST');
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      var signedIn = false;
      try {
        signedIn = FirebaseAuthService().currentUser != null;
      } catch (_) {
        signedIn = false;
      }
      final destination = !_bypassAuth && !signedIn
          ? const LoginScreen()
          : const HomeShell();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => destination),
      );
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppLogo(size: 82),
            const SizedBox(height: 20),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
                children: [
                  TextSpan(text: 'InvoiceVault '),
                  TextSpan(
                    text: 'AI',
                    style: TextStyle(color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'Your Digital Invoice Cabinet',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 80),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(height: 12),
            const Text(
              'Loading...',
              style: TextStyle(color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
