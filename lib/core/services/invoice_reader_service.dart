import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:path/path.dart' as p;

import '../errors/app_exception.dart';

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

  Future<String> extractText(PickedInvoiceFile file) async {
    if (file.extension == 'pdf') return _extractPdf(file.path);
    return _extractImage(file.path);
  }

  Future<String> _extractPdf(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      document.dispose();
      if (text.trim().isEmpty) {
        throw const FileException(
          'This PDF contains no selectable text. Upload a JPG/PNG scan for OCR.',
        );
      }
      return text;
    } on FileException {
      rethrow;
    } catch (_) {
      throw const FileException('Unable to read this PDF.');
    }
  }

  Future<String> _extractImage(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      if (result.text.trim().isEmpty) {
        throw const FileException(
          'No readable invoice text was found in this image.',
        );
      }
      return result.text;
    } finally {
      await recognizer.close();
    }
  }
}
