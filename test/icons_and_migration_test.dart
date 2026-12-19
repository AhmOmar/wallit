import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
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

  test('ترقية الإصدار 3 إلى 4 تحافظ على الحسابات والحركات وتقبل أنواع التمويل والاستثمار', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v3.db';
    final v3 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            for (final sql in [...schemaV1, ...migrationV2, ...migrationV3]) {
              await db.execute(sql);
            }
            await AppDatabase.seed(db);
          },
        ));
    final now = DateTime.now().toIso8601String();
    final bank = await v3.insert('accounts', {'name': 'البنك', 'type': 'bank', 'opening_balance': 7000, 'created_at': now});
    await v3.insert('transactions', {
      'type': 'transfer', 'amount': 1000, 'date': '2026-05-01', 'account_id': bank, 'to_account_id': 1,
      'created_at': now, 'updated_at': now,
    });
    await v3.close();

    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = FinanceRepository(db);
    // الحركة ما زالت مرتبطة بالحسابين (حذف الجدول القديم لم يُفرّغ المفاتيح الأجنبية)
    final tx = (await db.db.query('transactions')).single;
    expect(tx['account_id'], bank);
    expect(tx['to_account_id'], 1);
    expect((await repo.accountBalances())[bank], 6000);
    expect(await db.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect((await db.db.rawQuery('PRAGMA foreign_keys')).first.values.first, 1);

    final valu = await repo.addAccount('valU', 'financing', openingBalance: -3000, icon: 'installments');
    final fund = await repo.addAccount('ثاندر', 'investment', openingBalance: 2000, icon: 'investment');
    expect(valu, greaterThan(bank));
    expect((await repo.getAccounts()).map((a) => a.type), containsAll(['financing', 'investment']));
    expect(await repo.netWorth(), 6000 + 1000 - 3000 + 2000);
    expect(iconByKey.containsKey('installments'), isTrue);
    expect(fund, greaterThan(valu));
    await db.close();
  });

  test('ترقية الإصدار 7 إلى 8 تحافظ على الميزانيات وتسمح بميزانيات بنود لنفس الفئة', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v7.db';
    final v7 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (db, _) async {
            for (final sql in [...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, ...migrationV6, ...migrationV7]) {
              await db.execute(sql);
            }
            await AppDatabase.seed(db);
          },
        ));
    final food = (await v7.query('categories', where: 'name = ?', whereArgs: ['طعام'])).single['id'] as int;
    await v7.insert('budgets', {'category_id': food, 'amount': 1000000, 'created_at': DateTime.now().toIso8601String()});
    await v7.close();

    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = FinanceRepository(db);
    final period = FinancialPeriod.forDate(DateTime.now(), 1);
    final old = (await repo.getBudgets(period)).single;
    expect(old.limit, 1000000);
    expect(old.isWholeCategory, isTrue);
    final item = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.id == food).items.first;
    await repo.setBudget(food, 300000, itemIds: [item.id]);
    expect((await repo.getBudgets(period)).length, 2);
    expect(await db.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await db.close();
  });
}
