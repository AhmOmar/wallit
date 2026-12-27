import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/ui/widgets/expense_pie.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  setUpAll(() async {
    await initializeDateFormatting('ar');
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final bytes = File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync();
      await (FontLoader('IBMPlexSansArabic')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  PieLayout layout(List<(String, int)> data, {double width = 326, double scale = 1}) => PieLayout.compute(
        width: width,
        slices: [for (final (n, v) in data) PieSlice(n, v, Colors.blue)],
        style: const TextStyle(fontFamily: 'IBMPlexSansArabic'),
        outsideColor: Colors.black,
        scaler: TextScaler.linear(scale),
        direction: TextDirection.rtl,
      );

  test('النسبة: من غير كسور، والصغير جداً مش صفر', () {
    String clean(int v, int t) => piePercent(v, t).replaceAll(RegExp('[\u2066\u2069\u200e\u200f]'), '');
    expect(clean(11000, 22958), '48%');
    expect(clean(1, 1000), '<1%');
    expect(clean(5, 5), '100%');
  });

  const month = [
    ('تعليم', 11000000), ('عام للبيت', 4300000), ('مصروف البيت', 2628200), ('مصروف آخر', 1871490),
    ('أقساط وديون', 1158510), ('مواصلات', 800000), ('ترفيه', 750000), ('طعام', 330000), ('صحة', 120000),
  ];
  final cases = {
    'شهر عادي': month,
    'فئة واحدة': [('تعليم', 100)],
    'فئتين': [('تعليم', 999), ('طعام', 1)],
    'فئات كتير متساوية': [for (var i = 0; i < 16; i++) ('فئة رقم $i', 100)],
    'فئة كبيرة وفتافيت': [('سكن', 100000), for (var i = 0; i < 20; i++) ('فئة رقم $i', 10)],
    'أسماء طويلة': [for (var i = 0; i < 6; i++) ('اسم فئة طويل جداً مالوش آخر $i', 600 - i * 90)],
  };
  for (final MapEntry(key: name, value: data) in cases.entries) {
    for (final (width, scale) in [(326.0, 1.0), (256.0, 1.0), (326.0, 1.6)]) {
      test('كل فئة ليها اسم ونسبة جوه الكارت ومن غير تداخل: $name $width ×$scale', () {
        final l = layout(data, width: width, scale: scale);
        expect(l.labels.length, data.length);
        expect(l.radius, greaterThan(50));
        final area = Rect.fromLTWH(0, 0, width, l.height).inflate(0.5);
        for (final (i, a) in l.labels.indexed) {
          expect(area.contains(a.rect.topLeft) && area.contains(a.rect.bottomRight), isTrue, reason: '${a.rect} في $area');
          expect(a.lines.last.didExceedMaxLines, isFalse);
          for (final b in l.labels.skip(i + 1)) {
            expect(a.rect.deflate(0.5).overlaps(b.rect.deflate(0.5)), isFalse, reason: '${a.rect} ${b.rect}');
          }
          if (a.leader != null) {
            final dx = math.max(0.0, math.max(a.rect.left - l.center.dx, l.center.dx - a.rect.right));
            expect(dx, greaterThan(l.radius));
          }
        }
      });
    }
  }

  test('ترقية الإصدار 9 إلى 10: لون تعليم الافتراضي بيتغير، واللون اللي المستخدم اختاره لأ', () async {
    for (final (before, after) in [(0xFF8E24AA, 0xFF388E3C), (0xFFD946EF, 0xFFD946EF)]) {
      final path = '${Directory.systemTemp.createTempSync().path}/v9.db';
      final v9 = await databaseFactoryFfi.openDatabase(path,
          options: OpenDatabaseOptions(
            version: 9,
            onCreate: (d, _) async {
              for (final sql in [
                ...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5,
                ...migrationV6, ...migrationV7, ...migrationV8, ...migrationV9,
              ]) {
                await d.execute(sql);
              }
              await AppDatabase.seed(d);
            },
          ));
      await v9.update('categories', {'color': before}, where: "icon = 'education'");
      await v9.close();
      final up = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
      expect((await up.db.query('categories', where: "icon = 'education'")).single['color'], after);
      await up.close();
    }
  });
}
