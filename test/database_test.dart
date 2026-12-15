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

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
  });
  tearDown(() => db.close());

  test('أول تشغيل ينشئ الإعدادات والحساب والفئات الافتراضية', () async {
    final s = await repo.getSettings();
    expect(s.currencyCode, 'EGP');
    expect(s.monthStartDay, 1);
    expect((await repo.getAccounts()).single.name, 'نقدي');
    final income = await repo.getCategories(type: 'income');
    final expense = await repo.getCategories(type: 'expense');
    expect(income.length, 5);
    expect(expense.length, 10);
    final housing = expense.firstWhere((c) => c.name == 'سكن');
    expect(housing.items.map((i) => i.name), contains('كهرباء'));
  });

  test('الحركات والملخص الشهري', () async {
    final cats = await repo.getCategories();
    final salary = cats.firstWhere((c) => c.name == 'راتب');
    final food = cats.firstWhere((c) => c.name == 'طعام');
    await repo.updateSettings(monthStartDay: 25);
    await repo.addTransaction(type: TxType.income, amount: 10000000, date: DateTime(2026, 3, 25), categoryId: salary.id, accountId: 1);
    await repo.addTransaction(type: TxType.expense, amount: 1500000, date: DateTime(2026, 4, 2), categoryId: food.id, itemId: food.items.first.id, accountId: 1);
    await repo.addTransaction(type: TxType.expense, amount: 999000, date: DateTime(2026, 4, 25), categoryId: food.id, accountId: 1); // الشهر التالي

    final period = FinancialPeriod.forDate(DateTime(2026, 4, 1), 25);
    final sum = await repo.getSummary(period);
    expect(sum.income, 10000000);
    expect(sum.expense, 1500000);
    expect(sum.expenseByCategory.single.name, 'طعام');
    expect((await repo.getTransactions(period)).length, 2);
    expect(await repo.accountBalance(1), 10000000 - 1500000 - 999000);
  });

  test('الفواتير: إنشاء التذكيرات، التأخير، والدفع', () async {
    final electricity = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.name == 'سكن');
    final today = DateTime(2026, 5, 20);
    await repo.addBill(name: 'الكهرباء', amount: 450000, firstDueDate: DateTime(2026, 5, 10), categoryId: electricity.id, accountId: 1);
    await repo.generateReminders(today: today);
    final open = await repo.getOpenReminders(today: today);
    expect(open.first.dueDate, DateTime(2026, 5, 10));
    expect(open.first.statusOn(today), ReminderStatus.overdue);
    expect(open.first.daysLate(today), 10);
    expect((await repo.getOverdueReminders(today: today)).length, 1);

    await repo.markReminderPaid(open.first.id, paidOn: today);
    expect(await repo.getOverdueReminders(today: today), isEmpty);
    final sum = await repo.getSummary(FinancialPeriod.forDate(today, 1));
    expect(sum.expense, 450000);

    // حذف حركة الدفع يعيد الفاتورة إلى "غير مدفوعة"
    final tx = (await repo.getTransactions(FinancialPeriod.forDate(today, 1))).single;
    await repo.deleteTransaction(tx.id);
    expect((await repo.getOverdueReminders(today: today)).length, 1);
  });

  test('الادخار والأصول وصافي الثروة', () async {
    final goal = await repo.addSavingsGoal('سيارة', 1000000);
    await repo.contributeToGoal(goal, 400000, accountId: 1);
    await repo.addAsset('شقة', 'real_estate', 5000000);
    final g = (await repo.getSavingsGoals()).single;
    expect(g.savedAmount, 400000);
    expect(g.progress, closeTo(0.4, 0.001));
    // الحساب -400 والادخار +400 والأصل +5000
    expect(await repo.netWorth(), 5000000);
  });

  test('تكرار الفاتورة الشهري يحافظ على آخر يوم في الشهر', () {
    final b = Bill(id: 1, name: 'x', amount: 1, firstDueDate: DateTime(2026, 1, 31), recurrence: 'monthly', remindDaysBefore: 0, isActive: true);
    expect(b.occurrence(1), DateTime(2026, 2, 28));
    expect(b.occurrence(2), DateTime(2026, 3, 31));
  });
}
