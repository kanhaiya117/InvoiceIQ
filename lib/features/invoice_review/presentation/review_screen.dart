import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_widgets.dart';
import '../../../core/services/local_document_service.dart';
import '../../../core/services/invoice_reader_service.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/currency_service.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/providers/invoice_store.dart';
import '../../../shared/providers/app_preferences.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({
    super.key,
    this.invoice,
    this.extractedData,
    this.sourceFileName,
    this.sourceFilePath,
    this.returnAfterSave = false,
  });
  final Invoice? invoice;
  final Map<String, dynamic>? extractedData;
  final String? sourceFileName;
  final String? sourceFilePath;
  final bool returnAfterSave;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController number;
  late final TextEditingController client;
  late final TextEditingController vendor;
  late final TextEditingController amount;
  late final TextEditingController tax;
  late final TextEditingController total;
  late final TextEditingController notes;
  late InvoiceStatus status;
  late DateTime invoiceDate;
  late DateTime dueDate;
  late String invoiceCurrency;
  String? originalCurrency;
  double? originalAmount;
  double? originalTax;
  double? originalTotal;
  double? exchangeRate;
  DateTime? conversionDate;
  bool reprocessing = false;
  double extractionConfidence = 1;
  List<String> validationWarnings = const [];
  Map<String, dynamic> fieldEvidence = const {};

  @override
  void initState() {
    super.initState();
    final item = widget.invoice;
    final data = widget.extractedData ?? const <String, dynamic>{};
    number = TextEditingController(
      text: item?.number ?? _text(data['invoice_number']),
    );
    client = TextEditingController(
      text: item?.client ?? _text(data['client_name']),
    );
    vendor = TextEditingController(
      text: item?.vendor ?? _text(data['vendor_name']),
    );
    amount = TextEditingController(
      text: item?.amount.toStringAsFixed(2) ?? _number(data['amount']),
    );
    tax = TextEditingController(
      text: item?.tax.toStringAsFixed(2) ?? _number(data['tax_amount']),
    );
    total = TextEditingController(
      text: item?.total.toStringAsFixed(2) ??
          _number(data['grand_total'] ?? data['total_amount']),
    );
    extractionConfidence = item == null
        ? ((data['overall_confidence'] as num?)?.toDouble() ?? 0)
        : 1;
    validationWarnings = (data['validation_warnings'] as List?)
            ?.map((value) => value.toString())
            .toList() ??
        const [];
    fieldEvidence = data['field_evidence'] is Map
        ? Map<String, dynamic>.from(data['field_evidence'] as Map)
        : const {};
    notes = TextEditingController(text: item?.notes ?? _text(data['notes']));
    status = item?.status ?? _status(data['payment_status']);
    invoiceDate =
        item?.invoiceDate ?? _date(data['invoice_date']) ?? DateTime.now();
    dueDate =
        item?.dueDate ??
        _date(data['due_date']) ??
        invoiceDate.add(const Duration(days: 14));
    invoiceCurrency = item?.currency ?? _text(data['currency']).toUpperCase();
    if (!CurrencyService.supported.containsKey(invoiceCurrency)) {
      invoiceCurrency = 'USD';
    }
    originalCurrency = item?.originalCurrency;
    originalAmount = item?.originalAmount;
    originalTax = item?.originalTax;
    originalTotal = item?.originalTotal;
    exchangeRate = item?.exchangeRate;
    conversionDate = item?.conversionDate;
    if (item == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _offerConversion());
    }
  }

  String _text(dynamic value) => value == null ? '' : value.toString();
  String _number(dynamic value) => value is num ? value.toString() : '0';
  InvoiceStatus _status(dynamic value) =>
      switch (value?.toString().toLowerCase()) {
        'paid' => InvoiceStatus.paid,
        'overdue' => InvoiceStatus.overdue,
        _ => InvoiceStatus.pending,
      };
  DateTime? _date(dynamic value) => DateTime.tryParse(value?.toString() ?? '');

  String? required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  Future<void> _offerConversion() async {
    final target = ref.read(appPreferencesProvider).currency;
    if (!mounted || invoiceCurrency == target) return;
    final convert = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Different invoice currency'),
        content: Text(
          'This invoice uses $invoiceCurrency. Convert it to your app currency $target and save both values?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep original'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Convert'),
          ),
        ],
      ),
    );
    if (convert != true || !mounted) return;
    try {
      final rate = await CurrencyService().rate(
        invoiceCurrency,
        target,
        date: invoiceDate,
      );
      final base = double.tryParse(amount.text) ?? 0;
      final gst = double.tryParse(tax.text) ?? 0;
      setState(() {
        originalCurrency = invoiceCurrency;
        originalAmount = base;
        originalTax = gst;
        originalTotal = double.tryParse(total.text) ?? (base + gst);
        exchangeRate = rate;
        conversionDate = DateTime.now();
        invoiceCurrency = target;
        amount.text = (base * rate).toStringAsFixed(2);
        tax.text = (gst * rate).toStringAsFixed(2);
        total.text = ((originalTotal ?? (base + gst)) * rate).toStringAsFixed(2);
      });
    } catch (_) {
      if (mounted) showMessage(context, 'Currency conversion is unavailable.');
    }
  }

  void _applyData(Map<String, dynamic> data) {
    number.text = _text(data['invoice_number']);
    client.text = _text(data['client_name']);
    vendor.text = _text(data['vendor_name']);
    amount.text = _number(data['amount']);
    tax.text = _number(data['tax_amount']);
    total.text = _number(data['grand_total'] ?? data['total_amount']);
    extractionConfidence = (data['overall_confidence'] as num?)?.toDouble() ?? 0;
    validationWarnings = (data['validation_warnings'] as List?)
            ?.map((value) => value.toString())
            .toList() ??
        const [];
    fieldEvidence = data['field_evidence'] is Map
        ? Map<String, dynamic>.from(data['field_evidence'] as Map)
        : const {};
    notes.text = _text(data['notes']);
    status = _status(data['payment_status']);
    invoiceDate = _date(data['invoice_date']) ?? invoiceDate;
    dueDate = _date(data['due_date']) ?? dueDate;
    invoiceCurrency = _text(data['currency']).toUpperCase();
    setState(() {});
  }

  Future<void> _reprocess() async {
    final path = widget.sourceFilePath ?? widget.invoice?.localFilePath ?? '';
    if (path.isEmpty) {
      showMessage(context, 'The local source document is not available.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Re-process with AI?'),
        content: const Text(
          'Gemini will read the local document again. You can review the new values before saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Re-process'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => reprocessing = true);
    try {
      final name = widget.sourceFileName ?? widget.invoice?.fileName ?? path;
      final extension = name.split('.').last.toLowerCase();
      final evidence = await InvoiceReaderService().analyze(
        PickedInvoiceFile(
          path: path,
          name: name,
          size: await File(path).length(),
          extension: extension,
        ),
      );
      final data = await GeminiService().parseInvoiceDocument(evidence);
      if (!mounted) return;
      _applyData(data);
      await _offerConversion();
      if (mounted) showMessage(context, 'AI values refreshed. Please review.');
    } catch (error) {
      if (mounted) showMessage(context, 'AI re-processing failed.');
    } finally {
      if (mounted) setState(() => reprocessing = false);
    }
  }

  String? _grandTotalEvidence() {
    final evidence = fieldEvidence['grand_total'];
    if (evidence is! Map) return null;
    final label = evidence['label']?.toString();
    final source = evidence['source_text']?.toString();
    final page = evidence['page'];
    final values = <String>[
      if (label != null && label.isNotEmpty) 'Label: $label',
      if (source != null && source.isNotEmpty) 'Source: $source',
      if (page != null) 'Page: $page',
    ];
    return values.isEmpty ? null : values.join(' • ');
  }
  Future<void> save() async {
    if (!formKey.currentState!.validate()) return;
    final base = double.tryParse(amount.text) ?? 0;
    final gst = double.tryParse(tax.text) ?? 0;
    final extractedTotal = double.tryParse(total.text) ?? 0;
    final grandTotal = extractedTotal > 0 ? extractedTotal : base + gst;
    final duplicate = ref
        .read(invoiceStoreProvider)
        .any(
          (item) =>
              item.number.toLowerCase() == number.text.toLowerCase() &&
              item.client.toLowerCase() == client.text.toLowerCase() &&
              item.id != widget.invoice?.id,
        );
    if (duplicate) {
      showMessage(
        context,
        'This invoice number already exists for the client.',
      );
      return;
    }
    final id =
        widget.invoice?.id ?? DateTime.now().millisecondsSinceEpoch.toString();
    var localPath = widget.invoice?.localFilePath ?? '';
    if (widget.sourceFilePath?.isNotEmpty == true) {
      localPath = await LocalDocumentService().retain(
        sourcePath: widget.sourceFilePath!,
        invoiceId: id,
        originalName: widget.sourceFileName ?? 'invoice.pdf',
      );
    }
    ref
        .read(invoiceStoreProvider.notifier)
        .save(
          Invoice(
            id: id,
            number: number.text.trim(),
            client: client.text.trim(),
            vendor: vendor.text.trim(),
            invoiceDate: invoiceDate,
            dueDate: dueDate,
            amount: base,
            tax: gst,
            total: grandTotal,
            status: status,
            notes: notes.text.trim(),
            fileName:
                widget.sourceFileName ??
                widget.invoice?.fileName ??
                'invoice.pdf',
            localFilePath: localPath,
            currency: invoiceCurrency,
            originalCurrency: originalCurrency,
            originalAmount: originalAmount,
            originalTax: originalTax,
            originalTotal: originalTotal,
            exchangeRate: exchangeRate,
            conversionDate: conversionDate,
          ),
        );
    if (!mounted) return;
    showMessage(
      context,
      'Invoice and source document saved privately on device',
    );
    if (widget.returnAfterSave) {
      Navigator.pop(context, true);
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review Invoice')),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Please review the details and make changes if needed.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 14),
            if (widget.invoice == null)
              Card(
                color: extractionConfidence >= .8 && validationWarnings.isEmpty
                    ? Colors.green.withValues(alpha: .06)
                    : Colors.orange.withValues(alpha: .08),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            extractionConfidence >= .8 && validationWarnings.isEmpty
                                ? Icons.verified_outlined
                                : Icons.warning_amber_rounded,
                            color: extractionConfidence >= .8 && validationWarnings.isEmpty
                                ? Colors.green
                                : Colors.orange,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Extraction confidence ${(extractionConfidence * 100).round()}%',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      if (validationWarnings.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        for (final warning in validationWarnings.take(4))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text('• $warning', style: const TextStyle(fontSize: 12)),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            _Field(
              label: 'Invoice Number',
              controller: number,
              validator: required,
            ),
            _Field(
              label: 'Client Name',
              controller: client,
              validator: required,
            ),
            _Field(
              label: 'Vendor Name',
              controller: vendor,
              validator: required,
            ),
            Row(
              children: [
                Expanded(
                  child: _Field(
                    label: 'Amount',
                    controller: amount,
                    numeric: true,
                    validator: required,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Field(
                    label: 'GST / Tax',
                    controller: tax,
                    numeric: true,
                    validator: required,
                  ),
                ),
              ],
            ),
            _Field(
              label: 'Grand Total',
              controller: total,
              numeric: true,
              validator: required,
              helperText: _grandTotalEvidence(),
            ),
            DropdownButtonFormField<String>(
              initialValue: invoiceCurrency,
              decoration: const InputDecoration(labelText: 'Invoice Currency'),
              items: CurrencyService.supported.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text('${entry.key} (${entry.value})'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => invoiceCurrency = value);
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _DateField(
                    label: 'Invoice Date',
                    value: invoiceDate,
                    onChanged: (value) => setState(() => invoiceDate = value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DateField(
                    label: 'Due Date',
                    value: dueDate,
                    onChanged: (value) => setState(() => dueDate = value),
                  ),
                ),
              ],
            ),
            const Text(
              'Payment Status',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 7),
            DropdownButtonFormField<InvoiceStatus>(
              initialValue: status,
              items: InvoiceStatus.values
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value.name)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => status = value!),
            ),
            const SizedBox(height: 16),
            _Field(label: 'Notes (Optional)', controller: notes, lines: 3),
            OutlinedButton.icon(
              onPressed: reprocessing ? null : _reprocess,
              icon: reprocessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                reprocessing ? 'Re-processing…' : 'Re-process with AI',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: save,
                    child: const Text('Save Invoice'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(
          '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}',
        ),
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.validator,
    this.numeric = false,
    this.lines = 1,
    this.helperText,
  });
  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final bool numeric;
  final int lines;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 7),
          TextFormField(
            controller: controller,
            decoration: helperText == null
                ? null
                : InputDecoration(helperText: helperText, helperMaxLines: 3),
            validator: validator,
            maxLines: lines,
            keyboardType: numeric ? TextInputType.number : TextInputType.text,
          ),
        ],
      ),
    );
  }
}
