import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/seed_data.dart';
import 'package:wallit/ui/widgets/icons.dart';

void main() {
  sqfliteFfiInit();

  test('مكتبة الأيقونات كبيرة ومفاتيحها فريدة وتغطي الأيقونات الافتراضية', () {
    final keys = [for (final g in iconGroups) for (final o in g.icons) o.key];
    expect(keys.length, greaterThanOrEqualTo(300));
    expect(keys.toSet().length, keys.length);
    for (final c in [...seedIncomeCategories, ...seedExpenseCategories]) {
      expect(iconByKey.containsKey(c.icon), isTrue, reason: c.icon);
    }
    for (final k in ['cash', 'bank', 'wallet', 'savings', 'other']) {
      expect(iconByKey.containsKey(k), isTrue, reason: k);
    }
  });

  test('ترقية قاعدة بيانات الإصدار 1 تحافظ على البيانات وتضيف أيقونات البنود', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v1.db';
    // إنشاء قاعدة بإصدار 1 كما كانت عند المستخدمين الحاليين
    final v1 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            for (final sql in schemaV1) {
              await db.execute(sql);
            }
            await AppDatabase.seed(db);
          },
        ));
    await v1.close();

    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = FinanceRepository(db);
    final food = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.name == 'طعام');
    final item = food.items.first;
    expect(item.icon, isNull);
    await repo.updateItem(item.id, name: 'سوبرماركت', icon: 'grocery', color: 0xFF10B981);
    await repo.updateCategory(food.id, name: 'أكل', icon: 'pizza', color: 0xFFF97316);
    final updated = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.id == food.id);
    expect(updated.name, 'أكل');
    expect(updated.icon, 'pizza');
    expect(updated.items.first.icon, 'grocery');
    expect(updated.items.first.color, 0xFF10B981);
    await db.close();
  });
}
