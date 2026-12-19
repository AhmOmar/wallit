import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;
  late Category food;
  late Category salary;
  final may = FinancialPeriod.forDate(DateTime(2026, 5, 10), 1);

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
    food = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.name == 'طعام');
    salary = (await repo.getCategories(type: 'income')).firstWhere((c) => c.name == 'راتب');
  });
  tearDown(() => db.close());

  test('الميزانية تحسب المصروف وتنبه عند 80% و 100%', () async {
    await repo.setBudget(food.id, 1000000);
    await repo.addTransaction(type: TxType.expense, amount: 850000, date: DateTime(2026, 5, 3), accountId: 1, categoryId: food.id);
    await repo.addTransaction(type: TxType.expense, amount: 999000, date: DateTime(2026, 6, 3), accountId: 1, categoryId: food.id);
    var b = (await repo.getBudgets(may)).single;
    expect(b.spent, 850000);
    expect(b.isNear, isTrue);
    expect(b.isOver, isFalse);

    await repo.addTransaction(type: TxType.expense, amount: 200000, date: DateTime(2026, 5, 4), accountId: 1, categoryId: food.id);
    b = (await repo.getBudgets(may)).single;
    expect(b.isOver, isTrue);
    expect(b.remaining, -50000);

    await repo.setBudget(food.id, 2000000); // تعديل الحد نفسه
    expect((await repo.getBudgets(may)).single.limit, 2000000);
    await repo.removeBudget(b.id);
    expect(await repo.getBudgets(may), isEmpty);
  });

  test('ميزانية لبند واحد أو أكثر داخل الفئة بتحسب مصروفهم بس', () async {
    final a = food.items[0], b = food.items[1], c = food.items[2];
    final whole = await repo.setBudget(food.id, 5000000);
    final single = await repo.setBudget(food.id, 1000000, itemIds: [a.id]);
    final combined = await repo.setBudget(food.id, 2000000, itemIds: [a.id, b.id]);
    await repo.addTransaction(type: TxType.expense, amount: 300000, date: DateTime(2026, 5, 3), accountId: 1, categoryId: food.id, itemId: a.id);
    await repo.addTransaction(type: TxType.expense, amount: 500000, date: DateTime(2026, 5, 4), accountId: 1, categoryId: food.id, itemId: b.id);
    await repo.addTransaction(type: TxType.expense, amount: 700000, date: DateTime(2026, 5, 5), accountId: 1, categoryId: food.id, itemId: c.id);
    await repo.addTransaction(type: TxType.expense, amount: 100000, date: DateTime(2026, 5, 6), accountId: 1, categoryId: food.id);

    final list = await repo.getBudgets(may);
    expect(list.length, 3);
    BudgetStatus byId(int id) => list.firstWhere((x) => x.id == id);
    expect(byId(whole).spent, 1600000);
    expect(byId(whole).isWholeCategory, isTrue);
    expect(byId(single).spent, 300000);
    expect(byId(single).name, '${a.name} • ${food.name}');
    expect(byId(combined).spent, 800000);
    expect(byId(combined).itemNames, [a.name, b.name]);
    expect(byId(combined).covers(food.id, b.id), isTrue);
    expect(byId(combined).covers(food.id, c.id), isFalse);
    expect(byId(combined).covers(food.id, null), isFalse);

    // نفس البنود بترجع نفس الميزانية بدل ما تتكرر، وتعديل البنود بالمعرّف
    expect(await repo.setBudget(food.id, 2500000, itemIds: [b.id, a.id]), combined);
    await repo.setBudget(food.id, 2500000, itemIds: [c.id], budgetId: combined);
    final edited = (await repo.getBudgets(may)).firstWhere((x) => x.id == combined);
    expect(edited.itemIds, [c.id]);
    expect(edited.spent, 700000);
    expect((await repo.getBudgets(may)).length, 3);
  });

  test('البحث بالنص والنوع والحساب والفئة', () async {
    final bank = await repo.addAccount('البنك الأهلي', 'bank');
    await repo.addTransaction(type: TxType.expense, amount: 1000, date: DateTime(2026, 5, 3), accountId: 1, categoryId: food.id, note: 'عشاء مع الأصحاب');
    await repo.addTransaction(type: TxType.income, amount: 5000, date: DateTime(2026, 4, 3), accountId: bank, categoryId: salary.id);
    await repo.addTransaction(type: TxType.transfer, amount: 700, date: DateTime(2026, 5, 5), accountId: bank, toAccountId: 1);

    expect((await repo.searchTransactions(const TxFilter(query: 'عشاء'))).single.note, 'عشاء مع الأصحاب');
    expect((await repo.searchTransactions(const TxFilter(query: 'الأهلي'))).length, 2); // بالاسم من/إلى
    expect((await repo.searchTransactions(const TxFilter(type: TxType.transfer))).single.amount, 700);
    expect((await repo.searchTransactions(TxFilter(accountId: bank))).length, 2);
    expect((await repo.searchTransactions(TxFilter(categoryId: food.id))).length, 1);
    expect((await repo.searchTransactions(TxFilter(from: DateTime(2026, 5, 1)))).length, 2);
  });

  test('تقرير المصروفات والدخل لكل حساب حسب الفئة', () async {
    final bank = await repo.addAccount('البنك', 'bank');
    final transport = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.id != food.id);
    await repo.addTransaction(type: TxType.expense, amount: 3000, date: DateTime(2026, 5, 3), accountId: 1, categoryId: food.id);
    await repo.addTransaction(type: TxType.expense, amount: 1000, date: DateTime(2026, 5, 4), accountId: bank, categoryId: food.id);
    await repo.addTransaction(type: TxType.expense, amount: 5000, date: DateTime(2026, 5, 5), accountId: bank, categoryId: transport.id);
    await repo.addTransaction(type: TxType.expense, amount: 400, date: DateTime(2026, 5, 6), accountId: bank);
    await repo.addTransaction(type: TxType.income, amount: 9000, date: DateTime(2026, 5, 1), accountId: bank, categoryId: salary.id);
    await repo.addTransaction(type: TxType.transfer, amount: 700, date: DateTime(2026, 5, 5), accountId: bank, toAccountId: 1);
    await repo.addTransaction(type: TxType.expense, amount: 9999, date: DateTime(2026, 6, 5), accountId: bank, categoryId: food.id);

    final all = await repo.categoryTotals(may, 'expense');
    expect(all.map((c) => c.total), [5000, 4000, 400]);
    expect(all.first.categoryId, transport.id);

    final bankExp = await repo.categoryTotals(may, 'expense', accountId: bank);
    expect(bankExp.map((c) => c.total), [5000, 1000, 400]);
    expect(bankExp.last.name, ''); // من غير فئة

    expect((await repo.categoryTotals(may, 'income', accountId: bank)).single.total, 9000);
    expect(await repo.categoryTotals(may, 'income', accountId: 1), isEmpty);

    final t = (await repo.monthlyTotals([may], accountId: bank)).single;
    expect(t.income, 9000);
    expect(t.expense, 6400);
    expect((await repo.monthlyTotals([may], accountId: 1)).single.expense, 3000);
  });

  test('إجماليات الشهور وتصدير CSV', () async {
    await repo.addTransaction(type: TxType.income, amount: 5000000, date: DateTime(2026, 4, 3), accountId: 1, categoryId: salary.id);
    await repo.addTransaction(type: TxType.expense, amount: 1250500, date: DateTime(2026, 5, 3), accountId: 1, categoryId: food.id, note: 'سوق, خضار');
    final totals = await repo.monthlyTotals([may.previous(1), may]);
    expect(totals[0].income, 5000000);
    expect(totals[1].expense, 1250500);

    final csv = await repo.exportCsv();
    final lines = csv.trim().split('\n');
    expect(csv.startsWith('﻿'), isTrue);
    expect(lines.length, 3);
    expect(lines[1], startsWith('2026-04-03,دخل,5000.0,نقدي'));
    expect(lines[2], contains('-1250.5'));
    expect(lines[2], endsWith('"سوق, خضار"'));
  });

  test('النسخة الاحتياطية تسترجع البيانات وترفض الملفات الغريبة', () async {
    final dir = Directory.systemTemp.createTempSync();
    final fileDb = await AppDatabase.open(factory: databaseFactoryFfi, path: '${dir.path}/w.db');
    final r = FinanceRepository(fileDb);
    await r.addAccount('حساب قبل النسخة', 'bank');
    final backup = await File(fileDb.path).readAsBytes();

    await r.addAccount('حساب بعد النسخة', 'bank');
    expect((await r.getAccounts()).length, 3);

    await expectLater(fileDb.restoreFrom('ملف عادي'.codeUnits), throwsFormatException);
    expect((await r.getAccounts()).length, 3, reason: 'الملف الغلط لا يغير البيانات');

    await fileDb.restoreFrom(backup);
    final names = (await r.getAccounts()).map((a) => a.name);
    expect(names, contains('حساب قبل النسخة'));
    expect(names, isNot(contains('حساب بعد النسخة')));
    await fileDb.close();
  });

  test('قفل التطبيق يتحفظ في الإعدادات', () async {
    expect((await repo.getSettings()).appLock, isFalse);
    await repo.updateSettings(appLock: true);
    expect((await repo.getSettings()).appLock, isTrue);
  });
}
