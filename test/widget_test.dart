// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:invoice_vault_ai/app.dart';
import 'package:invoice_vault_ai/features/dashboard/presentation/home_shell.dart';
import 'package:invoice_vault_ai/features/screens/app_screens.dart';
import 'package:invoice_vault_ai/core/localization/app_localizations.dart';
import 'package:invoice_vault_ai/shared/models/invoice.dart';
import 'package:invoice_vault_ai/core/services/premium_service.dart';
import 'package:invoice_vault_ai/core/services/trial_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('InvoiceIQ splash screen smoke test', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({'language': 'English'});
    await tester.pumpWidget(const ProviderScope(child: InvoiceIQApp()));
    await tester.pump();
    expect(find.text('Your Digital Invoice Cabinet'), findsOneWidget);
    expect(find.text('Loading...'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('dummy invoices drive dashboard, cabinet and reports', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'company_profile_company_name': 'Test Company',
      'company_profile_owner_name': 'Test Owner',
    });
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HomeShell())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total Invoices'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('Paid Amount'), findsOneWidget);
    expect(find.text('Pending Amount'), findsOneWidget);
    expect(find.text('Overdue Invoices'), findsOneWidget);

    await tester.tap(find.text('Cabinet'));
    await tester.pumpAndSettle();
    expect(find.text('Invoice Cabinet'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('2025'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2025'), findsOneWidget);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: ReportsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Client Wise'), findsOneWidget);
    expect(find.text('Pending'), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('report-tab-3')));
    await tester.tap(find.byKey(const ValueKey('report-tab-3')));
    await tester.pumpAndSettle();
    expect(find.text('Action Required'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('INV-2026-112'),
      350,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('INV-2026-112'), findsOneWidget);
    expect(find.text('INV-2026-110'), findsOneWidget);
  });

  testWidgets('Hindi and Gujarati translations apply', (
    WidgetTester tester,
  ) async {
    for (final locale in const [Locale('hi'), Locale('gu')]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const HomeShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsNothing);
      expect(
        find.text(locale.languageCode == 'hi' ? 'डैशबोर्ड' : 'ડેશબોર્ડ'),
        findsWidgets,
      );
    }
  });

  testWidgets('client search ignores letter case', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'company_profile_company_name': 'Test Company',
      'company_profile_owner_name': 'Test Owner',
    });
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ClientsScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('ABC Pvt Ltd'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'abc PVT');
    await tester.pump();
    expect(find.text('ABC Pvt Ltd'), findsOneWidget);
    expect(find.text('Mehta Traders'), findsNothing);
  });

  testWidgets('revenue chart touch shows month amounts', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({'language': 'English'});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: DashboardScreen())),
      ),
    );
    await tester.pumpAndSettle();
    final chart = find.byKey(const ValueKey('revenue-chart-touch-area'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(chart));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('revenue-chart-selection')),
      findsOneWidget,
    );
    expect(find.textContaining('Paid:'), findsOneWidget);
    expect(find.textContaining('Pending:'), findsOneWidget);
    expect(find.textContaining('Overdue:'), findsOneWidget);
  });

  test('invoice JSON preserves conversion and local file metadata', () {
    final invoice = Invoice(
      id: 'edge',
      number: 'INV-EDGE',
      client: 'Mixed Currency Client',
      vendor: 'Vendor',
      invoiceDate: DateTime(2026, 12, 31),
      dueDate: DateTime(2027, 1, 15),
      amount: 8300,
      tax: 0,
      total: 8300,
      status: InvoiceStatus.pending,
      currency: 'INR',
      originalCurrency: 'USD',
      originalAmount: 100,
      originalTax: 0,
      originalTotal: 100,
      exchangeRate: 83,
      localFilePath: r'C:\private\invoice.pdf',
    );
    final restored = Invoice.fromJson(invoice.toJson());
    expect(restored.originalCurrency, 'USD');
    expect(restored.exchangeRate, 83);
    expect(restored.localFilePath, invoice.localFilePath);
  });

  testWidgets('search and reports translate to Gujarati', (
    WidgetTester tester,
  ) async {
    const delegates = <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ];
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('gu'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: delegates,
          home: Scaffold(body: SearchScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ઝડપી શોધ'), findsOneWidget);
    expect(find.text('ફિલ્ટર'), findsOneWidget);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('gu'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: delegates,
          home: Scaffold(body: ReportsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('અહેવાલ'), findsOneWidget);
    expect(find.text('કુલ રકમ'), findsOneWidget);
  });

  test('premium entitlement covers trial, subscription and lifetime', () {
    final now = DateTime.now();
    final trial = PremiumState(
      initialized: true,
      trialEndDate: now.add(const Duration(days: 1)),
    );
    expect(trial.hasPremiumAccess, isTrue);
    expect(trial.shouldShowAds, isFalse);
    expect(trial.canBatchImport, isTrue);

    final expired = PremiumState(
      initialized: true,
      isPremium: true,
      premiumType: 'monthly',
      subscriptionExpiryDate: now.subtract(const Duration(minutes: 1)),
      trialEndDate: now.subtract(const Duration(days: 1)),
    );
    expect(expired.hasPremiumAccess, isFalse);
    expect(expired.shouldShowAds, isTrue);
    expect(expired.canBatchImport, isFalse);

    final lifetime = PremiumState(
      initialized: true,
      isPremium: true,
      premiumType: 'lifetime',
      lifetimePurchased: true,
    );
    expect(lifetime.hasPremiumAccess, isTrue);
    expect(lifetime.shouldShowAds, isFalse);
  });

  test('trial service creates and reuses a seven-day trial', () async {
    SharedPreferences.setMockInitialValues({});
    final service = TrialService();
    final first = await service.getOrCreate('test-user');
    final second = await service.getOrCreate('test-user');
    expect(second.start, first.start);
    expect(second.end, first.end);
    expect(first.end.difference(first.start), TrialService.trialDuration);
  });
}
