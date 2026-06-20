import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/currency_service.dart';

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.light,
    this.notifications = true,
    this.currency = 'USD',
    this.language = 'English',
  });
  final ThemeMode themeMode;
  final bool notifications;
  final String currency;
  final String language;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    bool? notifications,
    String? currency,
    String? language,
  }) => AppPreferences(
    themeMode: themeMode ?? this.themeMode,
    notifications: notifications ?? this.notifications,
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

  Future<void> setNotifications(bool value) async {
    state = state.copyWith(notifications: value);
    (await SharedPreferences.getInstance()).setBool('notifications', value);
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
