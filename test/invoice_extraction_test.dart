import 'package:flutter_test/flutter_test.dart';
import 'package:invoice_vault_ai/core/services/invoice_extraction.dart';
import 'package:invoice_vault_ai/core/services/invoice_reader_service.dart';

void main() {
  DocumentEvidence evidence(String text) => DocumentEvidence(
        file: const PickedInvoiceFile(path: '', name: 'test.pdf', size: 0, extension: 'pdf'),
        text: text,
        mimeType: 'application/pdf',
      );

  test('labelled grand total wins over subtotal and tax rows', () {
    final result = InvoiceExtractionValidator.validate({
      'subtotal': 10000,
      'tax_amount': 1800,
      'grand_total': 11800,
      'overall_confidence': .95,
    }, evidence('Subtotal 10,000\nTotal Tax 1,800\nGrand Total ₹11,800'));
    expect(result['grand_total'], 11800);
  });

  test('paid invoice keeps invoice total when amount due is zero', () {
    final result = InvoiceExtractionValidator.validate({
      'subtotal': 5000,
      'tax_amount': 900,
      'grand_total': 5900,
      'amount_due': 0,
      'payment_status': 'Paid',
      'overall_confidence': .94,
    }, evidence('Invoice Total ₹5,900\nAmount Paid ₹5,900\nAmount Due ₹0'));
    expect(result['grand_total'], 5900);
  });

  test('discount charges and round off validate without replacing final total', () {
    final result = InvoiceExtractionValidator.validate({
      'subtotal': 1000,
      'tax_amount': 180,
      'discount_amount': 100,
      'additional_charges': 20,
      'round_off': 0,
      'grand_total': 1100,
      'overall_confidence': .93,
    }, evidence('Subtotal 1,000\nTax 180\nDiscount 100\nShipping 20\nNet Payable ₹1,100'));
    expect(result['grand_total'], 1100);
    expect(result['validation_warnings'], isEmpty);
  });

  test('conflicting labelled total forces manual review', () {
    final result = InvoiceExtractionValidator.validate({
      'subtotal': 1000,
      'tax_amount': 180,
      'grand_total': 1200,
      'overall_confidence': .95,
    }, evidence('Subtotal 1,000\nTax 180\nGrand Total ₹1,180'));
    expect(result['requires_manual_review'], isTrue);
    expect((result['overall_confidence'] as num).toDouble(), lessThan(.8));
  });
}