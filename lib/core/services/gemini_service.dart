import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../errors/app_exception.dart';

class GeminiService {
  GeminiService({FlutterSecureStorage? storage, http.Client? client})
    : _storage = storage ?? const FlutterSecureStorage(),
      _client = client ?? http.Client();

  static const _keyName = 'gemini_api_key';
  static const _buildKey = String.fromEnvironment('GEMINI_API_KEY');
  final FlutterSecureStorage _storage;
  final http.Client _client;

  Future<void> initializeBuildKey() async {
    if (_buildKey.isEmpty) return;
    try {
      if (await _storage.read(key: _keyName) == null) {
        await _storage.write(key: _keyName, value: _buildKey);
      }
    } catch (_) {
      // The compiled key remains available if secure storage is unavailable.
    }
  }

  Future<String> _apiKey() async {
    try {
      final stored = await _storage.read(key: _keyName);
      if (stored?.trim().isNotEmpty == true) return stored!.trim();
    } catch (_) {
      // Fall back to the compile-time key.
    }
    return _buildKey.trim();
  }

  Future<bool> get hasApiKey async => (await _apiKey()).isNotEmpty;

  Future<void> saveApiKey(String value) =>
      _storage.write(key: _keyName, value: value.trim());

  Future<Map<String, dynamic>> parseInvoice(String text) async {
    return _requestJson('''
Extract invoice data from the text below. Never invent missing values.
Return JSON only with this exact shape:
{"invoice_number":null,"invoice_date":null,"due_date":null,"client_name":null,"vendor_name":null,"amount":0,"tax_amount":0,"total_amount":0,"currency":"INR","payment_status":"Pending","pending_amount":0,"notes":null,"line_items":[]}
Dates must be ISO yyyy-MM-dd. payment_status must be Pending, Paid, or Overdue.

INVOICE TEXT:
${text.substring(0, text.length > 30000 ? 30000 : text.length)}
''');
  }

  Future<Map<String, dynamic>> parseSearch(String query) async {
    return _requestJson('''
Convert this invoice search into safe filter JSON only. Do not return SQL.
Shape: {"query":"","client":null,"status":null,"min_amount":null,"max_amount":null,"month":null,"year":null}
status may only be Paid, Pending, or Overdue. month is 1-12.
Search: $query
''');
  }

  Future<Map<String, dynamic>> _requestJson(String prompt) async {
    final key = await _apiKey();
    if (key.isEmpty) {
      throw const AiParsingException('Add a Gemini API key in Settings first.');
    }
    final response = await _client.post(
      Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent',
      ),
      headers: {'Content-Type': 'application/json', 'X-goog-api-key': key},
      body: jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'temperature': 0,
        },
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiParsingException(
        'Gemini request failed (${response.statusCode}). Check the API key and quota.',
      );
    }
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = body['candidates'] as List<dynamic>;
      final content = candidates.first['content'] as Map<String, dynamic>;
      final parts = content['parts'] as List<dynamic>;
      final raw = (parts.first as Map<String, dynamic>)['text'] as String;
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      throw const AiParsingException(
        'Gemini returned unreadable invoice data.',
      );
    }
  }
}
