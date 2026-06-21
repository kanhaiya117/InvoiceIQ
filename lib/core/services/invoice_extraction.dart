import 'dart:convert';

import 'invoice_reader_service.dart';

class OcrRegion {
  const OcrRegion({
    required this.text,
    required this.page,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final int page;
  final double left;
  final double top;
  final double right;
  final double bottom;

  Map<String, dynamic> toJson() => {
    'text': text,
    'page': page,
    'box': {'left': left, 'top': top, 'right': right, 'bottom': bottom},
  };
}

class DocumentEvidence {
  const DocumentEvidence({
    required this.file,
    required this.text,
    required this.mimeType,
    this.regions = const [],
    this.pageTexts = const [],
    this.warnings = const [],
  });

  final PickedInvoiceFile file;
  final String text;
  final String mimeType;
  final List<OcrRegion> regions;
  final List<String> pageTexts;
  final List<String> warnings;

  String get compactEvidenceJson => jsonEncode({
    'document_name': file.name,
    'mime_type': mimeType,
    'page_texts': [
      for (var index = 0; index < pageTexts.length; index++)
        {'page': index + 1, 'text': _limit(pageTexts[index], 12000)},
    ],
    'positioned_text': regions.take(800).map((region) => region.toJson()).toList(),
    'plain_text': _limit(text, 36000),
    'warnings': warnings,
  });

  static String _limit(String value, int max) =>
      value.length <= max ? value : value.substring(0, max);
}

class InvoiceExtractionValidator {
  static const _labelWeights = <String, int>{
    'grand total': 160,
    'invoice grand total': 160,
    'invoice total': 150,
    'final total': 150,
    'net payable': 145,
    'net amount payable': 145,
    'amount payable': 140,
    'total payable': 140,
    'total amount payable': 140,
    'total invoice value': 135,
    'total amount': 130,
    'gross total': 125,
    'invoice value': 120,
    'total including tax': 120,
    'total incl tax': 120,
    'total ttc': 120,
    'balance due': 110,
    'total due': 108,
    'amount due': 105,
    'कुल देय': 145,
    'कुल राशि': 135,
    'कुल भुगतान योग्य': 145,
    'ग्रैंड टोटल': 160,
    'चुकाने योग्य कुल': 145,
    'કુલ ચૂકવવાપાત્ર': 145,
    'ચૂકવવાપાત્ર કુલ': 145,
    'કુલ રકમ': 135,
    'ગ્રાન્ડ ટોટલ': 160,
    'importe total': 140,
    'montant total': 140,
    'gesamtbetrag': 140,
    'totale fattura': 145,
    'valor total': 135,
    'total geral': 140,
  };

  static const _excludedLabels = [
    'subtotal', 'sub total', 'taxable value', 'taxable amount',
    'total tax', 'tax total', 'gst total', 'cgst', 'sgst', 'igst',
    'discount', 'round off', 'rounding', 'paid amount', 'amount paid',
    'previous balance', 'opening balance', 'line total', 'item total',
    'कुल कर', 'उप-योग', 'કુલ કર', 'પેટા કુલ',
  ];

  static Map<String, dynamic> validate(
    Map<String, dynamic> raw,
    DocumentEvidence evidence,
  ) {
    final result = Map<String, dynamic>.from(raw);
    final warnings = <String>[
      ...evidence.warnings,
      ...((raw['validation_warnings'] as List?)?.map((value) => value.toString()) ?? const []),
    ];
    final candidates = _totalCandidates(evidence);
    final strongest = candidates.isEmpty ? null : candidates.first;
    final aiTotal = _number(raw['grand_total'] ?? raw['total_amount']);
    final subtotal = _number(raw['subtotal'] ?? raw['amount']);
    final tax = _number(raw['tax_amount']);
    final discount = _number(raw['discount_amount']);
    final charges = _number(raw['additional_charges']);
    final roundOff = _number(raw['round_off']);
    final computed = subtotal + tax - discount + charges + roundOff;

    var grandTotal = aiTotal;
    if (strongest != null) {
      if (grandTotal <= 0) {
        grandTotal = strongest.amount;
        warnings.add('Grand total recovered from the strongest labelled value.');
      } else if (!_close(grandTotal, strongest.amount)) {
        if (strongest.score >= 130) {
          warnings.add(
            'AI total ${grandTotal.toStringAsFixed(2)} was replaced by labelled ${strongest.label} ${strongest.amount.toStringAsFixed(2)}.',
          );
          grandTotal = strongest.amount;
        } else {
          warnings.add(
            'AI total ${grandTotal.toStringAsFixed(2)} conflicts with ${strongest.label} ${strongest.amount.toStringAsFixed(2)}.',
          );
        }
      }
    }
    if (grandTotal > 0 && computed > 0 && !_close(grandTotal, computed)) {
      warnings.add(
        'Arithmetic check: subtotal + tax - discount + charges + round-off is ${computed.toStringAsFixed(2)}, not ${grandTotal.toStringAsFixed(2)}.',
      );
    }
    if (grandTotal <= 0 && computed > 0) {
      grandTotal = computed;
      warnings.add('No reliable labelled total was found; total calculated from components.');
    }

    var confidence = _number(raw['overall_confidence']).clamp(0, 1).toDouble();
    if (confidence == 0) confidence = strongest == null ? .55 : .78;
    if (strongest != null && _close(grandTotal, strongest.amount)) {
      confidence = (confidence + .08).clamp(0, 1).toDouble();
    }
    if (warnings.any((warning) {
      final lower = warning.toLowerCase();
      return lower.contains('conflict') || lower.contains('replaced') || lower.contains('arithmetic');
    })) {
      confidence = confidence.clamp(0, .69).toDouble();
    }
    if (grandTotal <= 0) confidence = confidence.clamp(0, .3).toDouble();

    final evidenceMap = raw['field_evidence'] is Map
        ? Map<String, dynamic>.from(raw['field_evidence'] as Map)
        : <String, dynamic>{};
    if (strongest != null) {
      evidenceMap['grand_total'] = {
        'value': grandTotal,
        'label': strongest.label,
        'source_text': strongest.sourceText,
        'page': strongest.page,
        'confidence': confidence,
      };
    }

    result
      ..['subtotal'] = subtotal
      ..['amount'] = subtotal
      ..['tax_amount'] = tax
      ..['discount_amount'] = discount
      ..['additional_charges'] = charges
      ..['round_off'] = roundOff
      ..['grand_total'] = grandTotal
      ..['total_amount'] = grandTotal
      ..['overall_confidence'] = confidence
      ..['validation_warnings'] = warnings.toSet().toList()
      ..['grand_total_candidates'] = candidates.map((value) => value.toJson()).toList()
      ..['field_evidence'] = evidenceMap
      ..['requires_manual_review'] = confidence < .8 || warnings.isNotEmpty;
    return result;
  }

  static List<_TotalCandidate> _totalCandidates(DocumentEvidence evidence) {
    final candidates = <_TotalCandidate>[];
    if (evidence.regions.isNotEmpty) {
      for (var index = 0; index < evidence.regions.length; index++) {
        final region = evidence.regions[index];
        final candidate = _candidateFromLine(
          region.text,
          index + 1,
          page: region.page,
          positionalBonus: (region.top / 1000).clamp(0, 20).round(),
        );
        if (candidate != null) candidates.add(candidate);
      }
    } else {
      final lines = const LineSplitter().convert(evidence.text);
      for (var index = 0; index < lines.length; index++) {
        final candidate = _candidateFromLine(lines[index], index + 1, page: 1);
        if (candidate != null) candidates.add(candidate);
      }
    }
    final unique = <String, _TotalCandidate>{};
    for (final candidate in candidates) {
      final key = '${candidate.page}|${candidate.label}|${candidate.amount}';
      final current = unique[key];
      if (current == null || candidate.score > current.score) unique[key] = candidate;
    }
    final values = unique.values.toList()
      ..sort((a, b) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
        return b.line.compareTo(a.line);
      });
    return values;
  }

  static _TotalCandidate? _candidateFromLine(
    String input,
    int line, {
    required int page,
    int positionalBonus = 0,
  }) {
    final source = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    final lower = source.toLowerCase();
    if (source.isEmpty || _excludedLabels.any(lower.contains)) return null;
    String? label;
    var weight = 0;
    for (final entry in _labelWeights.entries) {
      if (lower.contains(entry.key) && entry.value > weight) {
        label = entry.key;
        weight = entry.value;
      }
    }
    if (label == null) return null;
    final amounts = _amounts(source);
    if (amounts.isEmpty) return null;
    final amount = amounts.last;
    if (amount <= 0) return null;
    return _TotalCandidate(
      label: label,
      amount: amount,
      sourceText: source,
      line: line,
      page: page,
      score: weight + positionalBonus,
    );
  }

  static List<double> _amounts(String source) {
    final pattern = RegExp(
      r'(?:₹|Rs\.?|INR|USD|EUR|GBP|AED|CAD|AUD|JPY|\$|€|£)?\s*([-+]?\d{1,3}(?:[ ,.]\d{2,3})*(?:[.,]\d{1,2})?|[-+]?\d+(?:[.,]\d{1,2})?)',
      caseSensitive: false,
    );
    return pattern
        .allMatches(source)
        .map((match) => _parseAmount(match.group(1) ?? ''))
        .where((value) => value > 0)
        .toList();
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return _parseAmount(value?.toString() ?? '');
  }

  static double _parseAmount(String value) {
    var normalized = value.replaceAll(RegExp(r'[^0-9,.-]'), '').replaceAll(' ', '');
    final lastComma = normalized.lastIndexOf(',');
    final lastDot = normalized.lastIndexOf('.');
    if (lastComma >= 0 && lastDot >= 0) {
      if (lastComma > lastDot) {
        normalized = normalized.replaceAll('.', '').replaceFirst(',', '.');
      } else {
        normalized = normalized.replaceAll(',', '');
      }
    } else if (lastComma >= 0) {
      final decimals = normalized.length - lastComma - 1;
      normalized = decimals == 2
          ? normalized.replaceFirst(',', '.')
          : normalized.replaceAll(',', '');
    }
    return double.tryParse(normalized) ?? 0;
  }

  static bool _close(double a, double b) {
    final tolerance = (a.abs() * .005).clamp(.5, 5.0);
    return (a - b).abs() <= tolerance;
  }
}

class _TotalCandidate {
  const _TotalCandidate({
    required this.label,
    required this.amount,
    required this.sourceText,
    required this.line,
    required this.page,
    required this.score,
  });

  final String label;
  final double amount;
  final String sourceText;
  final int line;
  final int page;
  final int score;

  Map<String, dynamic> toJson() => {
    'label': label,
    'amount': amount,
    'source_text': sourceText,
    'line': line,
    'page': page,
    'rule_score': score,
  };
}