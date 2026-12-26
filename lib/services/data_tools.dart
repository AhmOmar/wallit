import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_database.dart';
import '../data/finance_repository.dart';
import '../l10n/l10n.dart';

/// التصدير والنسخ الاحتياطي عبر قائمة المشاركة في الهاتف
/// (Google Drive، واتساب، البريد، الملفات...) بدون أي خادم.
class DataTools {
  DataTools(this.repo);
  final FinanceRepository repo;

  static String _stamp() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)}';
  }

  Future<File> _temp(String name) async => File('${(await getTemporaryDirectory()).path}/$name');

  /// الويب مفيهوش ملفات مؤقتة: بنشارك المحتوى نفسه، ولو المشاركة مش متاحة المتصفح بينزّله.
  Future<void> _shareBytes(String name, Uint8List bytes, String mimeType, String subject) =>
      SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, name: name, mimeType: mimeType)],
        fileNameOverrides: [name],
        subject: subject,
      ));

  /// يصدّر كل الحركات (أو فترة) لملف CSV يفتح في Excel و Google Sheets.
  Future<void> shareCsv({DateTime? from, DateTime? to}) async {
    final csv = await repo.exportCsv(from: from, to: to);
    final name = 'walletak-transactions-${_stamp()}.csv';
    if (kIsWeb) return _shareBytes(name, utf8.encode(csv), 'text/csv', tr('حركات Walletak'));
    final f = await _temp(name);
    await f.writeAsString(csv, encoding: utf8, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/csv')], subject: tr('حركات Walletak')));
  }

  /// نسخة احتياطية كاملة: نسخة من ملف قاعدة البيانات.
  Future<void> shareBackup() async {
    final AppDatabase db = repo.database;
    final name = 'walletak-backup-${_stamp()}.wallit';
    if (kIsWeb) {
      return _shareBytes(
          name, await db.readBytes(), 'application/octet-stream', tr('نسخة احتياطية Walletak {0}', [_stamp()]));
    }
    final f = await _temp(name);
    await File(db.path).copy(f.path);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'application/octet-stream')],
      subject: tr('نسخة احتياطية Walletak {0}', [_stamp()]),
    ));
  }

  /// يختار ملف نسخة احتياطية. يرجع محتواه أو null لو المستخدم ألغى.
  Future<List<int>?> pickBackup() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return null;
    // xFile يقرأ المحتوى سواء كان مساراً عادياً أو content:// على أندرويد.
    return files.first.xFile.readAsBytes();
  }

  /// يستبدل كل البيانات الحالية بالنسخة. يرمي [FormatException] لو الملف غير صالح.
  Future<void> restore(List<int> bytes) => repo.database.restoreFrom(bytes);
}
