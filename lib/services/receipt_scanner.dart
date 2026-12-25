import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_parser.dart';

/// تصوير إيصال (أو اختياره من المعرض) وقراءته على الموبايل نفسه من غير نت (ML Kit).
/// القراءة بتدعم الحروف اللاتينية والأرقام، فالإجمالي والتاريخ بيتقروا حتى في الإيصال العربي.
class ReceiptScanner {
  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// يرجّع null لو المستخدم لغى.
  static Future<ParsedReceipt?> scan({required bool fromCamera}) async {
    final photo = await ImagePicker().pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 90,
    );
    if (photo == null) return null;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(photo.path));
      // نرتّب السطور من فوق لتحت عشان اسم المحل يبقى الأول والإجمالي في الآخر.
      final lines = [for (final b in result.blocks) ...b.lines]
        ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));
      return ReceiptParser.parse(_mergeRows(lines));
    } finally {
      await recognizer.close();
    }
  }

  /// الكلمة والمبلغ بتوعها ممكن يطلعوا سطرين منفصلين على نفس الارتفاع: نجمعهم في سطر واحد.
  static String _mergeRows(List<TextLine> lines) {
    final rows = <List<TextLine>>[];
    for (final l in lines) {
      final row = rows.isEmpty ? null : rows.last;
      final ref = row?.first.boundingBox;
      if (ref != null && (l.boundingBox.center.dy - ref.center.dy).abs() < ref.height * 0.6) {
        row!.add(l);
      } else {
        rows.add([l]);
      }
    }
    return rows
        .map((r) => (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left))).map((l) => l.text).join('  '))
        .join('\n');
  }
}
