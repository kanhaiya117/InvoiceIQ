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
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('InvoiceVault splash screen smoke test', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: InvoiceVaultApp()));
    expect(find.text('Your Digital Invoice Cabinet'), findsOneWidget);
    expect(find.text('Loading...'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('dummy invoices drive dashboard, cabinet and reports', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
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
}
