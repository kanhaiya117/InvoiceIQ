enum InvoiceStatus { paid, pending, overdue }

class Invoice {
  const Invoice({
    required this.id,
    required this.number,
    required this.client,
    required this.vendor,
    required this.invoiceDate,
    required this.dueDate,
    required this.amount,
    required this.tax,
    required this.total,
    required this.status,
    this.notes = '',
    this.currency = 'INR',
    this.fileName = 'invoice.pdf',
    this.localFilePath = '',
    this.originalCurrency,
    this.originalAmount,
    this.originalTax,
    this.originalTotal,
    this.exchangeRate,
    this.conversionDate,
  });

  final String id;
  final String number;
  final String client;
  final String vendor;
  final DateTime invoiceDate;
  final DateTime dueDate;
  final double amount;
  final double tax;
  final double total;
  final InvoiceStatus status;
  final String notes;
  final String currency;
  final String fileName;
  final String localFilePath;
  final String? originalCurrency;
  final double? originalAmount;
  final double? originalTax;
  final double? originalTotal;
  final double? exchangeRate;
  final DateTime? conversionDate;

  double get pendingAmount => status == InvoiceStatus.paid ? 0 : total;

  Invoice copyWith({
    String? id,
    String? number,
    String? client,
    String? vendor,
    DateTime? invoiceDate,
    DateTime? dueDate,
    double? amount,
    double? tax,
    double? total,
    InvoiceStatus? status,
    String? notes,
    String? currency,
    String? fileName,
    String? localFilePath,
    String? originalCurrency,
    double? originalAmount,
    double? originalTax,
    double? originalTotal,
    double? exchangeRate,
    DateTime? conversionDate,
  }) {
    return Invoice(
      id: id ?? this.id,
      number: number ?? this.number,
      client: client ?? this.client,
      vendor: vendor ?? this.vendor,
      invoiceDate: invoiceDate ?? this.invoiceDate,
      dueDate: dueDate ?? this.dueDate,
      amount: amount ?? this.amount,
      tax: tax ?? this.tax,
      total: total ?? this.total,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      currency: currency ?? this.currency,
      fileName: fileName ?? this.fileName,
      localFilePath: localFilePath ?? this.localFilePath,
      originalCurrency: originalCurrency ?? this.originalCurrency,
      originalAmount: originalAmount ?? this.originalAmount,
      originalTax: originalTax ?? this.originalTax,
      originalTotal: originalTotal ?? this.originalTotal,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      conversionDate: conversionDate ?? this.conversionDate,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'client': client,
    'vendor': vendor,
    'invoiceDate': invoiceDate.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'amount': amount,
    'tax': tax,
    'total': total,
    'status': status.name,
    'notes': notes,
    'currency': currency,
    'fileName': fileName,
    'localFilePath': localFilePath,
    'originalCurrency': originalCurrency,
    'originalAmount': originalAmount,
    'originalTax': originalTax,
    'originalTotal': originalTotal,
    'exchangeRate': exchangeRate,
    'conversionDate': conversionDate?.toIso8601String(),
  };

  factory Invoice.fromJson(Map<String, dynamic> json) => Invoice(
    id: json['id'].toString(),
    number: json['number']?.toString() ?? '',
    client: json['client']?.toString() ?? '',
    vendor: json['vendor']?.toString() ?? '',
    invoiceDate: DateTime.parse(json['invoiceDate'].toString()),
    dueDate: DateTime.parse(json['dueDate'].toString()),
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    tax: (json['tax'] as num?)?.toDouble() ?? 0,
    total: (json['total'] as num?)?.toDouble() ?? 0,
    status: InvoiceStatus.values.firstWhere(
      (value) => value.name == json['status'],
      orElse: () => InvoiceStatus.pending,
    ),
    notes: json['notes']?.toString() ?? '',
    currency: json['currency']?.toString() ?? 'INR',
    fileName: json['fileName']?.toString() ?? 'invoice.pdf',
    localFilePath: json['localFilePath']?.toString() ?? '',
    originalCurrency: json['originalCurrency']?.toString(),
    originalAmount: (json['originalAmount'] as num?)?.toDouble(),
    originalTax: (json['originalTax'] as num?)?.toDouble(),
    originalTotal: (json['originalTotal'] as num?)?.toDouble(),
    exchangeRate: (json['exchangeRate'] as num?)?.toDouble(),
    conversionDate: json['conversionDate'] == null
        ? null
        : DateTime.tryParse(json['conversionDate'].toString()),
  );
}
