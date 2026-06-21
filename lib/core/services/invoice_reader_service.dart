import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:path/path.dart' as p;

import '../errors/app_exception.dart';
import 'invoice_extraction.dart';

class PickedInvoiceFile {
  const PickedInvoiceFile({
    required this.path,
    required this.name,
    required this.size,
    required this.extension,
  });

  final String path;
  final String name;
  final int size;
  final String extension;
}

class InvoiceReaderService {
  static const maxBytes = 25 * 1024 * 1024;

  Future<PickedInvoiceFile?> pick({required bool imageOnly}) async {
    final files = await pickMultiple(imageOnly: imageOnly);
    return files.isEmpty ? null : files.first;
  }

  Future<List<PickedInvoiceFile>> pickMultiple({
    required bool imageOnly,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: imageOnly
          ? ['jpg', 'jpeg', 'png']
          : ['pdf', 'jpg', 'jpeg', 'png'],
      allowMultiple: true,
    );
    if (result == null) return [];
    return result.files.map((file) {
      final path = file.path;
      if (path == null) {
        throw const FileException('A selected file cannot be read.');
      }
      if (file.size > maxBytes) {
        throw FileException('${file.name} is larger than 25 MB.');
      }
      return PickedInvoiceFile(
        path: path,
        name: file.name,
        size: file.size,
        extension: (file.extension ?? '').toLowerCase(),
      );
    }).toList();
  }

  Future<List<PickedInvoiceFile>> pickFolder() async {
    final path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select invoice folder',
    );
    if (path == null) return [];
    final supported = {'pdf', 'jpg', 'jpeg', 'png'};
    final files = <PickedInvoiceFile>[];
    try {
      final directory = Directory(path);
      if (await directory.exists()) {
        await for (final entity in directory.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is! File) continue;
          final extension = p
              .extension(entity.path)
              .replaceFirst('.', '')
              .toLowerCase();
          if (!supported.contains(extension)) continue;
          final size = await entity.length();
          if (size > maxBytes) continue;
          files.add(
            PickedInvoiceFile(
              path: entity.path,
              name: p.basename(entity.path),
              size: size,
              extension: extension,
            ),
          );
        }
      }
    } on FileSystemException {
      // Android's Storage Access Framework may expose a selected folder as a
      // protected document tree rather than a directly readable directory.
    }
    if (files.isNotEmpty) {
      files.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return files;
    }

    // Safe Android scoped-storage fallback: reopen the picker in multi-select
    // mode so the user can select every PDF/image from that folder at once.
    return pickMultiple(imageOnly: false);
  }

  Future<DocumentEvidence> analyze(PickedInvoiceFile file) async {
    if (file.extension == 'pdf') return _analyzePdf(file);
    return _analyzeImage(file);
  }

  Future<String> extractText(PickedInvoiceFile file) async => (await analyze(file)).text;

  Future<DocumentEvidence> _analyzePdf(PickedInvoiceFile file) async {
    try {
      final bytes = await File(file.path).readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final pages = <String>[];
      final regions = <OcrRegion>[];
      for (var index = 0; index < document.pages.count; index++) {
        final lines = extractor.extractTextLines(
          startPageIndex: index,
          endPageIndex: index,
        );
        pages.add(lines.map((line) => line.text).join('\n'));
        for (final line in lines) {
          regions.add(
            OcrRegion(
              text: line.text,
              page: line.pageIndex + 1,
              left: line.bounds.left,
              top: line.bounds.top,
              right: line.bounds.right,
              bottom: line.bounds.bottom,
            ),
          );
        }
      }
      document.dispose();
      final text = pages.join('\n\n--- PAGE BREAK ---\n\n');
      final warnings = <String>[
        if (text.trim().isEmpty)
          'No selectable PDF text was found; Gemini visual document reading is required.',
        if (bytes.length > 14 * 1024 * 1024)
          'The original document is too large for inline visual analysis; OCR evidence will be used.',
      ];
      return DocumentEvidence(
        file: file,
        text: text,
        mimeType: 'application/pdf',
        regions: regions,
        pageTexts: pages,
        warnings: warnings,
      );
    } catch (_) {
      throw const FileException('Unable to read this PDF.');
    }
  }

  Future<DocumentEvidence> _analyzeImage(PickedInvoiceFile file) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(file.path));
      if (result.text.trim().isEmpty) {
        throw const FileException('No readable invoice text was found in this image.');
      }
      final regions = <OcrRegion>[];
      for (final block in result.blocks) {
        for (final line in block.lines) {
          regions.add(OcrRegion(
            text: line.text,
            page: 1,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            right: line.boundingBox.right,
            bottom: line.boundingBox.bottom,
          ));
        }
      }
      return DocumentEvidence(
        file: file,
        text: result.text,
        mimeType: switch (file.extension) {
          'png' => 'image/png',
          _ => 'image/jpeg',
        },
        regions: regions,
        pageTexts: [result.text],
      );
    } finally {
      await recognizer.close();
    }
  }
}