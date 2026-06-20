import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class LocalDocumentService {
  Future<String> retain({
    required String sourcePath,
    required String invoiceId,
    required String originalName,
  }) async {
    if (sourcePath.isEmpty) return '';
    final root = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(root.path, 'private_invoices'));
    await folder.create(recursive: true);
    final extension = p.extension(originalName);
    final target = p.join(folder.path, '$invoiceId$extension');
    await File(sourcePath).copy(target);
    return target;
  }

  Future<void> open(String path) async {
    if (path.isNotEmpty && await File(path).exists()) {
      await OpenFilex.open(path);
    }
  }

  Future<void> share(String path) async {
    if (path.isNotEmpty && await File(path).exists()) {
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    }
  }

  Future<void> delete(String path) async {
    final file = File(path);
    if (path.isNotEmpty && await file.exists()) await file.delete();
  }
}
