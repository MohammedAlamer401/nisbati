import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// يحفظ الملف في المجلد المؤقت ثم يفتح قائمة المشاركة في النظام.
/// على الويب يُشارَك من الذاكرة مباشرة (لا مجلد مؤقت في المتصفح).
///
/// يعيد `false` إذا أغلق المستخدم القائمة دون مشاركة.
Future<bool> shareFile(Uint8List bytes, String fileName, String mimeType) async {
  final XFile file;
  if (kIsWeb) {
    file = XFile.fromData(bytes, name: fileName, mimeType: mimeType);
  } else {
    final dir = await getTemporaryDirectory();
    final saved = File('${dir.path}/$fileName');
    await saved.writeAsBytes(bytes, flush: true);
    file = XFile(saved.path, mimeType: mimeType);
  }
  final result = await SharePlus.instance.share(
    ShareParams(files: [file], subject: fileName),
  );
  return result.status != ShareResultStatus.dismissed;
}
