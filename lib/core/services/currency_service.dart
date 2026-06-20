import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

class CurrencyService {
  CurrencyService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const supported = <String, String>{
    'INR': '₹',
    'USD': '\$',
    'EUR': '€',
    'GBP': '£',
    'AED': 'د.إ',
    'AUD': 'A\$',
    'CAD': 'C\$',
    'JPY': '¥',
    'SGD': 'S\$',
    'CHF': 'CHF',
  };

  static String detectDeviceCurrency() {
    final country = PlatformDispatcher.instance.locale.countryCode ?? '';
    return const {
          'IN': 'INR',
          'US': 'USD',
          'GB': 'GBP',
          'AE': 'AED',
          'AU': 'AUD',
          'CA': 'CAD',
          'JP': 'JPY',
          'SG': 'SGD',
          'CH': 'CHF',
          'DE': 'EUR',
          'FR': 'EUR',
          'IT': 'EUR',
          'ES': 'EUR',
          'NL': 'EUR',
          'IE': 'EUR',
        }[country] ??
        'USD';
  }

  static String format(double value, String code) => NumberFormat.currency(
    locale: PlatformDispatcher.instance.locale.toLanguageTag(),
    name: code,
    symbol: supported[code] ?? code,
    decimalDigits: code == 'JPY' ? 0 : 2,
  ).format(value);

  Future<double> rate(String from, String to, {DateTime? date}) async {
    if (from == to) return 1;
    final day = date == null
        ? 'latest'
        : '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final response = await _client.get(
      Uri.parse('https://api.frankfurter.app/$day?from=$from&to=$to'),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final value = (data['rates'] as Map<String, dynamic>)[to];
      if (value is num) return value.toDouble();
    }
    final fallback = await _client.get(
      Uri.parse('https://open.er-api.com/v6/latest/$from'),
    );
    if (fallback.statusCode >= 200 && fallback.statusCode < 300) {
      final data = jsonDecode(fallback.body) as Map<String, dynamic>;
      final value = (data['rates'] as Map<String, dynamic>)[to];
      if (value is num) return value.toDouble();
    }
    throw Exception('Unable to retrieve the exchange rate.');
  }
}
