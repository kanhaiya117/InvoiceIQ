import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/invoice_reader_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../invoice_review/presentation/review_screen.dart';

class BatchUploadScreen extends StatefulWidget {
  const BatchUploadScreen({super.key});

  @override
  State<BatchUploadScreen> createState() => _BatchUploadScreenState();
}

class _BatchUploadScreenState extends State<BatchUploadScreen> {
  final reader = InvoiceReaderService();
  final selected = <PickedInvoiceFile>[];

  Future<void> chooseFiles() async =>
      _add(await reader.pickMultiple(imageOnly: false));
  Future<void> chooseFolder() async => _add(await reader.pickFolder());

  void _add(List<PickedInvoiceFile> files) {
    if (!mounted) return;
    setState(() {
      for (final file in files) {
        if (!selected.any((item) => item.path == file.path)) selected.add(file);
      }
    });
    if (files.isEmpty) showMessage(context, 'No supported invoices selected.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Upload Invoices')),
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
                  onPressed: selected.isEmpty
                      ? chooseFiles
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                BatchExtractionScreen(files: List.of(selected)),
                          ),
                        ),
                  child: Text(
                    selected.isEmpty
                        ? 'Select Multiple Files'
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
                icon: const Icon(Icons.folder_open),
                label: const Text('Select Folder'),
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
      final text = await InvoiceReaderService().extractText(current);
      if (!mounted) return;
      setState(() => step = 1);
      final data = await GeminiService().parseInvoice(text);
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
