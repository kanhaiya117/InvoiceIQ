import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/invoice_reader_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../invoice_review/presentation/review_screen.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final reader = InvoiceReaderService();
  PickedInvoiceFile? selected;

  Future<void> choose(String source, {bool imageOnly = false}) async {
    try {
      final file = await reader.pick(imageOnly: imageOnly);
      if (file == null || !mounted) return;
      setState(() => selected = file);
      showMessage(context, '${file.name} selected from $source');
    } on AppException catch (error) {
      if (mounted) showMessage(context, error.message);
    }
  }

  void process() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ExtractionScreen(file: selected!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upload Invoice')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 46),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Icon(
                    selected == null
                        ? Icons.cloud_upload_outlined
                        : Icons.picture_as_pdf,
                    size: 66,
                    color: selected == null
                        ? AppColors.primary
                        : AppColors.danger,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    selected?.name ?? 'Select an Invoice',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    selected == null
                        ? 'PDF or scanned image'
                        : '${(selected!.size / 1024 / 1024).toStringAsFixed(1)} MB • Ready to process',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: selected == null
                        ? () => choose('Files')
                        : process,
                    child: Text(
                      selected == null ? 'Select File' : 'Extract Invoice Data',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const Text('Import from', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.6,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                _Source(
                  icon: Icons.image_outlined,
                  label: 'Gallery',
                  onTap: () => choose('Gallery', imageOnly: true),
                ),
                _Source(
                  icon: Icons.folder_outlined,
                  label: 'Files',
                  onTap: () => choose('Files'),
                ),
                _Source(
                  icon: Icons.add_to_drive_outlined,
                  label: 'Google Drive',
                  onTap: () => choose('Google Drive'),
                ),
                _Source(
                  icon: Icons.share_outlined,
                  label: 'Shared Files',
                  onTap: () => choose('Shared Files'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Supported: PDF, JPG, PNG • Maximum 25 MB',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon),
    label: Text(label),
  );
}

class ExtractionScreen extends StatefulWidget {
  const ExtractionScreen({super.key, required this.file});
  final PickedInvoiceFile file;

  @override
  State<ExtractionScreen> createState() => _ExtractionScreenState();
}

class _ExtractionScreenState extends State<ExtractionScreen> {
  int step = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    _process();
  }

  Future<void> _process() async {
    try {
      final evidence = await InvoiceReaderService().analyze(widget.file);
      if (!mounted) return;
      setState(() => step = 1);
      final data = await GeminiService().parseInvoiceDocument(evidence);
      if (!mounted) return;
      setState(() => step = 3);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ReviewScreen(
            extractedData: data,
            sourceFileName: widget.file.name,
            sourceFilePath: widget.file.path,
          ),
        ),
      );
    } on AppException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Invoice processing failed. Please try another file.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = [
      'Reading document',
      'Extracting text',
      'Analyzing with Gemini',
      'Ready for review',
    ];
    return Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const SizedBox(height: 20),
            const Text(
              'Extracting Data',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              widget.file.name,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 42),
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.document_scanner_outlined,
                size: 76,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 36),
            if (error == null) LinearProgressIndicator(value: (step + 1) / 4),
            const SizedBox(height: 24),
            if (error != null) ...[
              const Icon(
                Icons.error_outline,
                size: 44,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(error!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Choose Another File'),
              ),
            ] else
              for (var i = 0; i < labels.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    i <= step
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: i <= step ? AppColors.success : AppColors.border,
                  ),
                  title: Text(labels[i]),
                ),
          ],
        ),
      ),
    );
  }
}
