import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/invoice_reader_service.dart';
import '../../../core/services/ad_service.dart';
import '../../../core/services/premium_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/premium_widgets.dart';
import '../../invoice_review/presentation/review_screen.dart';
import '../../premium/presentation/premium_upgrade_screen.dart';

class BatchUploadScreen extends ConsumerStatefulWidget {
  const BatchUploadScreen({super.key});

  @override
  ConsumerState<BatchUploadScreen> createState() => _BatchUploadScreenState();
}

class _BatchUploadScreenState extends ConsumerState<BatchUploadScreen> {
  final reader = InvoiceReaderService();
  final selected = <PickedInvoiceFile>[];

  Future<void> _showPremiumRequired() async {
    final upgrade = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.workspace_premium, color: AppColors.primary, size: 34),
        title: const Text('Premium feature'),
        content: const Text(
          'Multiple invoice upload is available only for Premium users.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('View Premium'),
          ),
        ],
      ),
    );
    if (upgrade == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PremiumUpgradeScreen()),
      );
      await ref.read(premiumServiceProvider.notifier).refresh();
    }
  }
  Future<void> chooseFiles() async {
    final premium = ref.read(premiumServiceProvider);
    if (premium.canBatchImport) {
      _add(await reader.pickMultiple(imageOnly: false));
      return;
    }
    final file = await reader.pick(imageOnly: false);
    if (file != null && mounted) {
      setState(() {
        selected
          ..clear()
          ..add(file);
      });
    }
  }

  Future<void> chooseFolder() async {
    if (!ref.read(premiumServiceProvider).canBatchImport) {
      await _showPremiumRequired();
      return;
    }
    try {
      _add(await reader.pickFolder());
    } on AppException catch (error) {
      if (mounted) showMessage(context, error.message);
    } on FileSystemException {
      if (mounted) {
        showMessage(
          context,
          'Android blocked direct folder access. Select all invoices in the opened file picker.',
        );
      }
    }
  }

  void _add(List<PickedInvoiceFile> files) {
    if (!mounted) return;
    final premium = ref.read(premiumServiceProvider).canBatchImport;
    if (!premium && files.length > 1) {
      showMessage(
        context,
        'Multiple invoice upload is available only for Premium users.',
      );
      files = files.take(1).toList();
    }
    setState(() {
      if (!premium) selected.clear();
      for (final file in files) {
        if (!selected.any((item) => item.path == file.path)) selected.add(file);
      }
    });
    if (files.isEmpty) showMessage(context, 'No supported invoices selected.');
  }

  void extract() {
    if (selected.isEmpty) return;
    final premium = ref.read(premiumServiceProvider);
    if (!premium.canBatchImport && selected.length > 1) {
      showMessage(context, 'Multiple invoice upload is available only for Premium users.');
      _showPremiumRequired();
      return;
    }
    AdService.instance.showInterstitial(
      enabled: premium.shouldShowAds,
      onComplete: () {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BatchExtractionScreen(files: List.of(selected)),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(premiumServiceProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Invoices'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 10),
            child: PremiumAccessBadge(compact: true),
          ),
        ],
      ),
      bottomNavigationBar: const PremiumBanner(),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(
                    Icons.cloud_upload_outlined,
                    size: 62,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    selected.isEmpty
                        ? 'Select invoices or a folder'
                        : '${selected.length} invoice${selected.length == 1 ? '' : 's'} ready',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: selected.isEmpty ? chooseFiles : extract,
                    child: Text(
                      selected.isEmpty
                          ? premium.canBatchImport
                                ? 'Select Multiple Files'
                                : 'Select One File'
                          : 'Extract ${selected.length} Invoice${selected.length == 1 ? '' : 's'}',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: chooseFiles,
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('Add Files'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: chooseFolder,
                  icon: Icon(
                    premium.canBatchImport
                        ? Icons.folder_open
                        : Icons.lock_outline,
                  ),
                  label: Text(
                    premium.canBatchImport ? 'Select Folder' : 'Premium Folder',
                  ),
                ),
              ),
            ],
          ),
          if (selected.isNotEmpty) ...[
            const SectionTitle('Processing Queue'),
            for (var i = 0; i < selected.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(
                    selected[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${(selected[i].size / 1024 / 1024).toStringAsFixed(1)} MB',
                  ),
                  trailing: IconButton(
                    onPressed: () => setState(() => selected.removeAt(i)),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
          ],
          if (!premium.canBatchImport)
            Card(
              color: AppColors.primary.withValues(alpha: .06),
              child: ListTile(
                leading: const Icon(
                  Icons.workspace_premium,
                  color: AppColors.primary,
                ),
                title: const Text('Unlock batch invoice processing'),
                subtitle: const Text(
                  'Select multiple files or an entire folder with Premium.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showPremiumRequired,

              ),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Invoices are processed one by one. A failed file can be retried or skipped without stopping the queue.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class BatchExtractionScreen extends StatefulWidget {
  const BatchExtractionScreen({super.key, required this.files});
  final List<PickedInvoiceFile> files;

  @override
  State<BatchExtractionScreen> createState() => _BatchExtractionScreenState();
}

class _BatchExtractionScreenState extends State<BatchExtractionScreen> {
  int index = 0;
  int step = 0;
  int saved = 0;
  String? error;
  bool finished = false;
  PickedInvoiceFile get current => widget.files[index];

  @override
  void initState() {
    super.initState();
    _process();
  }

  Future<void> _process() async {
    setState(() {
      error = null;
      step = 0;
    });
    try {
      final evidence = await InvoiceReaderService().analyze(current);
      if (!mounted) return;
      setState(() => step = 1);
      final data = await GeminiService().parseInvoiceDocument(evidence);
      if (!mounted) return;
      setState(() => step = 3);
      final result = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ReviewScreen(
            extractedData: data,
            sourceFileName: current.name,
            sourceFilePath: current.path,
            returnAfterSave: true,
          ),
        ),
      );
      if (!mounted) return;
      if (result == true) saved++;
      _next();
    } on AppException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to process ${current.name}.');
    }
  }

  void _next() {
    if (index + 1 >= widget.files.length) {
      setState(() => finished = true);
    } else {
      setState(() => index++);
      _process();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Invoice Queue')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: finished
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.task_alt, size: 76, color: AppColors.success),
                const SizedBox(height: 18),
                Text(
                  '$saved of ${widget.files.length} invoices saved',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text('Return to Dashboard'),
                ),
              ],
            )
          : Column(
              children: [
                Text(
                  'Invoice ${index + 1} of ${widget.files.length}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(current.name, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: (index + ((step + 1) / 4)) / widget.files.length,
                ),
                const SizedBox(height: 28),
                if (error != null) ...[
                  const Icon(
                    Icons.error_outline,
                    size: 52,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: 12),
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton(onPressed: _process, child: const Text('Retry')),
                  TextButton(
                    onPressed: _next,
                    child: const Text('Skip and continue'),
                  ),
                ] else ...[
                  const Icon(
                    Icons.document_scanner_outlined,
                    size: 76,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  for (final entry in const [
                    'Reading document',
                    'Extracting text',
                    'Analyzing with Gemini',
                    'Opening review',
                  ].indexed)
                    ListTile(
                      leading: Icon(
                        entry.$1 <= step
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: entry.$1 <= step
                            ? AppColors.success
                            : AppColors.muted,
                      ),
                      title: Text(entry.$2),
                    ),
                ],
              ],
            ),
    ),
  );
}
