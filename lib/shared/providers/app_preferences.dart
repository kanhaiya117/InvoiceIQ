import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/currency_service.dart';
import '../../core/services/notification_service.dart';
import '../models/invoice.dart';

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.light,
    this.notifications = true,
    this.notificationLeadDays = 3,
    this.currency = 'USD',
    this.language = 'English',
  });
  final ThemeMode themeMode;
  final bool notifications;
  final int notificationLeadDays;
  final String currency;
  final String language;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    bool? notifications,
    int? notificationLeadDays,
    String? currency,
    String? language,
  }) => AppPreferences(
    themeMode: themeMode ?? this.themeMode,
    notifications: notifications ?? this.notifications,
    notificationLeadDays: notificationLeadDays ?? this.notificationLeadDays,
    currency: currency ?? this.currency,
    language: language ?? this.language,
  );
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesStore, AppPreferences>(
      AppPreferencesStore.new,
    );

class AppPreferencesStore extends Notifier<AppPreferences> {
  @override
  AppPreferences build() {
    _load();
    return const AppPreferences();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCurrency = prefs.getString('currency');
    final normalizedCurrency = savedCurrency == null
        ? CurrencyService.detectDeviceCurrency()
        : savedCurrency.split(' ').first.toUpperCase();
    state = AppPreferences(
      themeMode: prefs.getBool('dark_mode') == true
          ? ThemeMode.dark
          : ThemeMode.light,
      notifications: prefs.getBool('notifications') ?? true,
      notificationLeadDays: prefs.getInt('notification_lead_days') ?? 3,
      currency: CurrencyService.supported.containsKey(normalizedCurrency)
          ? normalizedCurrency
          : CurrencyService.detectDeviceCurrency(),
      language: switch (prefs.getString('language')) {
        'Hindi' => 'Hindi',
        'Gujarati' || 'Gujrati' => 'Gujarati',
        _ => 'English',
      },
    );
  }

  Future<void> setDark(bool value) async {
    state = state.copyWith(themeMode: value ? ThemeMode.dark : ThemeMode.light);
    (await SharedPreferences.getInstance()).setBool('dark_mode', value);
  }

  Future<void> setNotifications(
    bool value, {
    List<Invoice> invoices = const [],
  }) async {
    state = state.copyWith(notifications: value);
    (await SharedPreferences.getInstance()).setBool('notifications', value);
    if (value) {
      await NotificationService.syncAll(invoices);
    } else {
      await NotificationService.cancelAllInvoiceReminders(invoices);
    }
  }

  Future<void> setNotificationLeadDays(
    int value,
    List<Invoice> invoices,
  ) async {
    state = state.copyWith(notificationLeadDays: value);
    (await SharedPreferences.getInstance()).setInt(
      'notification_lead_days',
      value,
    );
    if (state.notifications) await NotificationService.syncAll(invoices);
  }

  Future<void> setCurrency(String value) async {
    state = state.copyWith(currency: value);
    (await SharedPreferences.getInstance()).setString('currency', value);
  }

  Future<void> setLanguage(String value) async {
    state = state.copyWith(language: value);
    (await SharedPreferences.getInstance()).setString('language', value);
  }
}
