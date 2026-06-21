import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/invoice.dart';
import '../../core/services/currency_service.dart';
import '../../core/services/notification_service.dart';

final invoiceStoreProvider = NotifierProvider<InvoiceStore, List<Invoice>>(
  InvoiceStore.new,
);

class InvoiceStore extends Notifier<List<Invoice>> {
  static const _storageKey = 'invoice_records_v1';
  static const _legacyDemoIds = {'1', '2', '3', '4', '5'};

  @override
  List<Invoice> build() {
    _load();
    return const [];
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return;
    try {
      final values = jsonDecode(raw) as List<dynamic>;
      final loaded = values
          .map((value) => Invoice.fromJson(value as Map<String, dynamic>))
          .where((invoice) => !_isLegacyDemoInvoice(invoice))
          .toList()
        ..sort((a, b) => b.invoiceDate.compareTo(a.invoiceDate));
      state = loaded;
      await _persist();
    } catch (_) {
      state = const [];
    }
  }

  bool _isLegacyDemoInvoice(Invoice invoice) =>
      _legacyDemoIds.contains(invoice.id) &&
      invoice.vendor == 'InvoiceIQ Services' &&
      invoice.localFilePath.isEmpty;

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
    NotificationService.scheduleFromPreferences(invoice);
  }

  void delete(String id) {
    NotificationService.cancelInvoice(id);
    state = state.where((invoice) => invoice.id != id).toList();
    _persist();
  }

  void markPaid(String id) {
    NotificationService.cancelInvoice(id);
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