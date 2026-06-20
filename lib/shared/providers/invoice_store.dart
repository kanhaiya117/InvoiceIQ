import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/invoice.dart';
import '../../core/services/currency_service.dart';

final invoiceStoreProvider = NotifierProvider<InvoiceStore, List<Invoice>>(
  InvoiceStore.new,
);

class InvoiceStore extends Notifier<List<Invoice>> {
  static const _storageKey = 'invoice_records_v1';

  @override
  List<Invoice> build() {
    _load();
    return _seed;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) {
      await _persist();
      return;
    }
    try {
      final values = jsonDecode(raw) as List<dynamic>;
      state =
          values
              .map((value) => Invoice.fromJson(value as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => b.invoiceDate.compareTo(a.invoiceDate));
    } catch (_) {
      // Keep the safe seed data if local storage is malformed.
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(state.map((invoice) => invoice.toJson()).toList()),
    );
  }

  void save(Invoice invoice) {
    final index = state.indexWhere((item) => item.id == invoice.id);
    if (index < 0) {
      state = [invoice, ...state];
    } else {
      final updated = [...state];
      updated[index] = invoice;
      state = updated;
    }
    _persist();
  }

  void delete(String id) {
    state = state.where((invoice) => invoice.id != id).toList();
    _persist();
  }

  void markPaid(String id) {
    state = [
      for (final invoice in state)
        if (invoice.id == id)
          invoice.copyWith(status: InvoiceStatus.paid)
        else
          invoice,
    ];
    _persist();
  }

  Future<void> convertAllTo(String targetCurrency) async {
    final service = CurrencyService();
    final converted = <Invoice>[];
    for (final invoice in state) {
      final sourceCurrency = invoice.originalCurrency ?? invoice.currency;
      final sourceAmount = invoice.originalAmount ?? invoice.amount;
      final sourceTax = invoice.originalTax ?? invoice.tax;
      final sourceTotal = invoice.originalTotal ?? invoice.total;
      try {
        final rate = await service.rate(
          sourceCurrency,
          targetCurrency,
          date: invoice.invoiceDate,
        );
        converted.add(
          invoice.copyWith(
            amount: sourceAmount * rate,
            tax: sourceTax * rate,
            total: sourceTotal * rate,
            currency: targetCurrency,
            originalCurrency: sourceCurrency,
            originalAmount: sourceAmount,
            originalTax: sourceTax,
            originalTotal: sourceTotal,
            exchangeRate: rate,
            conversionDate: DateTime.now(),
          ),
        );
      } catch (_) {
        converted.add(invoice);
      }
    }
    state = converted;
    await _persist();
  }
}

final _seed = <Invoice>[
  Invoice(
    id: '1',
    number: 'INV-2026-112',
    client: 'ABC Pvt Ltd',
    vendor: 'InvoiceVault Services',
    invoiceDate: DateTime(2026, 6, 18),
    dueDate: DateTime(2026, 6, 25),
    amount: 25000,
    tax: 4500,
    total: 29500,
    status: InvoiceStatus.pending,
    notes: 'Website consulting services',
  ),
  Invoice(
    id: '2',
    number: 'INV-2026-111',
    client: 'Mehta Traders',
    vendor: 'InvoiceVault Services',
    invoiceDate: DateTime(2026, 6, 12),
    dueDate: DateTime(2026, 6, 22),
    amount: 15500,
    tax: 2790,
    total: 18290,
    status: InvoiceStatus.paid,
  ),
  Invoice(
    id: '3',
    number: 'INV-2026-110',
    client: 'Sharma & Co.',
    vendor: 'InvoiceVault Services',
    invoiceDate: DateTime(2026, 6, 2),
    dueDate: DateTime(2026, 6, 15),
    amount: 32000,
    tax: 5760,
    total: 37760,
    status: InvoiceStatus.overdue,
  ),
  Invoice(
    id: '4',
    number: 'INV-2026-109',
    client: 'Global Solutions',
    vendor: 'InvoiceVault Services',
    invoiceDate: DateTime(2026, 5, 21),
    dueDate: DateTime(2026, 6, 20),
    amount: 48000,
    tax: 8640,
    total: 56640,
    status: InvoiceStatus.pending,
  ),
  Invoice(
    id: '5',
    number: 'INV-2026-108',
    client: 'Raj Enterprises',
    vendor: 'InvoiceVault Services',
    invoiceDate: DateTime(2026, 4, 8),
    dueDate: DateTime(2026, 4, 22),
    amount: 60000,
    tax: 10800,
    total: 70800,
    status: InvoiceStatus.paid,
  ),
];
