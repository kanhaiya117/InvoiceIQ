import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/services/gemini_service.dart';
import 'core/services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // The UI must still open even if Google services are temporarily
    // unavailable. Authentication will show a normal error when used.
  }
  try {
    await NotificationService.initialize();
  } catch (_) {
    // Notification setup can be retried from Settings.
  }
  runApp(const ProviderScope(child: InvoiceIQApp()));
  unawaited(_initializeOptionalServices());
}

Future<void> _initializeOptionalServices() async {
  for (final initialize in <Future<void> Function()>[
    GeminiService().initializeBuildKey,
  ]) {
    try {
      await initialize();
    } catch (_) {
      // Ads, notifications and AI configuration are optional at startup.
    }
  }
}
