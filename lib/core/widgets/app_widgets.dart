import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/local_document_service.dart';
import '../localization/app_localizations.dart';
import '../theme/app_theme.dart';
import '../../shared/models/invoice.dart';
import '../../shared/providers/app_preferences.dart';
import '../../shared/providers/invoice_store.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 54});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        'app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

class AppBrandTitle extends StatelessWidget {
  const AppBrandTitle({super.key, this.fontSize = 24});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        children: const [
          TextSpan(text: 'InvoiceIQ '),
          TextSpan(
            text: 'AI',
            style: TextStyle(color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

class PremiumActionButton extends StatelessWidget {
  const PremiumActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(46),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    icon: Icon(icon, size: 19),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.onTap,
  });
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: color),
                  const Spacer(),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final InvoiceStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      InvoiceStatus.paid => AppColors.success,
      InvoiceStatus.pending => AppColors.warning,
      InvoiceStatus.overdue => AppColors.danger,
    };
    final text = context.tr(switch (status) {
      InvoiceStatus.paid => 'Paid',
      InvoiceStatus.pending => 'Pending',
      InvoiceStatus.overdue => 'Overdue',
    });
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class InvoiceTile extends ConsumerWidget {
  const InvoiceTile({super.key, required this.invoice, this.onTap});
  final Invoice invoice;
  final VoidCallback? onTap;

  Future<void> _openDocument(BuildContext context) async {
    if (invoice.localFilePath.isEmpty) {
      showMessage(context, 'The original invoice file is not available.');
      return;
    }
    try {
      await LocalDocumentService().open(invoice.localFilePath);
    } catch (_) {
      if (context.mounted) showMessage(context, 'Unable to open the invoice file.');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete invoice?'),
        content: Text('Delete ${invoice.number} and its locally saved document?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await LocalDocumentService().delete(invoice.localFilePath);
    ref.read(invoiceStoreProvider.notifier).delete(invoice.id);
    if (context.mounted) showMessage(context, 'Invoice deleted.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(appPreferencesProvider).currency;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        leading: InkWell(
          onTap: invoice.localFilePath.isEmpty ? null : () => _openDocument(context),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              invoice.localFilePath.isEmpty
                  ? Icons.description_outlined
                  : Icons.picture_as_pdf_outlined,
              color: AppColors.primary,
            ),
          ),
        ),
        title: Text(invoice.number, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          '${invoice.client}\n${DateFormat('dd MMM yyyy').format(invoice.invoiceDate)}',
        ),
        isThreeLine: true,
        trailing: SizedBox(
          width: 132,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyService.format(invoice.total, currency),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    StatusBadge(invoice.status),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Invoice actions',
                onSelected: (value) {
                  if (value == 'open') _openDocument(context);
                  if (value == 'delete') _delete(context, ref);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'open',
                    enabled: invoice.localFilePath.isNotEmpty,
                    child: const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.open_in_new),
                      title: Text('Open document'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline, color: AppColors.danger),
                      title: Text('Delete invoice'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          if (action != null)
            TextButton(onPressed: onTap, child: Text(action!)),
        ],
      ),
    );
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
