import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../errors/app_exception.dart';
import 'invoice_extraction.dart';
import 'invoice_reader_service.dart';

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

  Future<Map<String, dynamic>> parseInvoiceDocument(DocumentEvidence evidence) async {
    final parts = <Map<String, dynamic>>[
      {'text': _invoicePrompt(evidence.compactEvidenceJson)},
    ];
    try {
      final source = File(evidence.file.path);
      final bytes = await source.readAsBytes();
      if (bytes.length <= 14 * 1024 * 1024) {
        parts.add({
          'inline_data': {
            'mime_type': evidence.mimeType,
            'data': base64Encode(bytes),
          },
        });
      }
    } catch (_) {
      // OCR/page evidence still allows extraction if the source cannot be attached.
    }
    final raw = await _requestParts(parts);
    return InvoiceExtractionValidator.validate(raw, evidence);
  }

  Future<Map<String, dynamic>> parseInvoice(String text) async {
    final raw = await _requestJson(_invoicePrompt(jsonEncode({'plain_text': text})));
    final file = PickedInvoiceFile(
      path: '',
      name: 'text-only-invoice',
      size: 0,
      extension: 'txt',
    );
    return InvoiceExtractionValidator.validate(
      raw,
      DocumentEvidence(file: file, text: text, mimeType: 'text/plain'),
    );
  }

  String _invoicePrompt(String evidenceJson) => '''
You are a forensic invoice extraction engine. Analyze BOTH the original document attachment and the OCR/page evidence. Never invent a value.

GRAND TOTAL DECISION RULES (highest priority first):
1. Prefer an explicit final label such as Grand Total, Invoice Total, Total Amount, Amount Payable, Net Payable, Total Due, Balance Due, Final Total, or equivalent local-language label.
2. Do NOT use Subtotal, Taxable Value, Total Tax, CGST/SGST/IGST, Discount, Paid Amount, Previous Balance, or individual line-item totals as grand_total.
3. If Amount Due is zero because the invoice is paid, preserve the original invoice grand total and separately return amount_due=0.
4. Respect discounts, shipping/freight, service charges, cess, withholding/TDS, and round-off.
5. Validate subtotal + tax - discount + additional_charges + round_off against grand_total, but never overwrite a clearly labelled grand total merely because arithmetic differs.
6. For multiple currencies, use the currency adjacent to the selected total.
7. If totals conflict, select the strongest labelled final total, reduce confidence, and explain the conflict in validation_warnings.
8. For tables, use row/column position and document layout, not only nearby text order.

Return JSON only. Numeric fields must be numbers without currency symbols or grouping separators. Dates are yyyy-MM-dd.
Exact shape:
{
  "invoice_number": null,
  "invoice_date": null,
  "due_date": null,
  "client_name": null,
  "vendor_name": null,
  "currency": null,
  "payment_status": "Pending",
  "subtotal": 0,
  "amount": 0,
  "tax_amount": 0,
  "discount_amount": 0,
  "additional_charges": 0,
  "round_off": 0,
  "grand_total": 0,
  "total_amount": 0,
  "amount_paid": 0,
  "amount_due": 0,
  "pending_amount": 0,
  "notes": null,
  "line_items": [],
  "field_evidence": {
    "grand_total": {"value":0,"label":null,"source_text":null,"page":null,"confidence":0},
    "subtotal": {"value":0,"label":null,"source_text":null,"page":null,"confidence":0},
    "tax_amount": {"value":0,"label":null,"source_text":null,"page":null,"confidence":0}
  },
  "overall_confidence": 0,
  "validation_warnings": [],
  "requires_manual_review": true
}

Confidence is 0.0-1.0. Use requires_manual_review=true for unreadable text, conflicting totals, uncertain labels, or confidence below 0.80.
OCR/PAGE EVIDENCE:
$evidenceJson
''';
  Future<Map<String, dynamic>> parseSearch(String query) async {
    return _requestJson('''
Convert this invoice search into safe filter JSON only. Do not return SQL.
Shape: {"query":"","client":null,"status":null,"min_amount":null,"max_amount":null,"month":null,"year":null}
status may only be Paid, Pending, or Overdue. month is 1-12.
Search: $query
''');
  }

  Future<Map<String, dynamic>> _requestJson(String prompt) =>
      _requestParts([{'text': prompt}]);

  Future<Map<String, dynamic>> _requestParts(
    List<Map<String, dynamic>> parts,
  ) async {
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
          {'parts': parts},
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
