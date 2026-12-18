import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/accounts_screen.dart';
import 'package:wallit/ui/screens/debt_panel.dart';

import 'accounts_test.dart' show settleWithDb;

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
  });
  tearDown(() => db.close());

  test('بطاقة الائتمان وتطبيق التمويل حسابات دين بحد ائتماني', () async {
    final card = await repo.addAccount('CIB Visa', 'card', openingBalance: -2000000, creditLimit: 10000000);
    final valu = await repo.addAccount('valU', 'financing', creditLimit: 5000000);
    final bank = await repo.addAccount('البنك', 'bank', creditLimit: 999);
    final accounts = {for (final a in await repo.getAccounts()) a.id: a};
    expect(accounts[card]!.isLiability, isTrue);
    expect(accounts[valu]!.isLiability, isTrue);
    expect(accounts[bank]!.isLiability, isFalse);
    expect(accounts[bank]!.creditLimit, isNull, reason: 'الحد للحسابات الدين بس');

    final c = CreditStatus.of(accounts[card]!, -8500000);
    expect(c.owed, 8500000);
    expect(c.available, 1500000);
    expect(c.isNear, isTrue);
    expect(CreditStatus.of(accounts[card]!, -10500000).isOver, isTrue);
    expect(CreditStatus.of(accounts[valu]!, 0).available, 5000000);

    await repo.updateAccount(valu, name: 'valU', type: 'financing', openingBalance: 0, icon: 'x', color: 1);
    expect((await repo.getAccounts()).firstWhere((a) => a.id == valu).creditLimit, isNull);
  });

  test('السداد من مصدر خارجي يقلل الدين ولا يُحسب دخلاً أو مصروفاً', () async {
    final valu = await repo.addAccount('valU', 'financing', openingBalance: -3000000);
    final d = DateTime(2026, 10, 5);
    await repo.addTransaction(type: TxType.transfer, amount: 1000000, date: d, toAccountId: valu, note: 'من فلوس برّه');

    expect((await repo.accountBalances())[valu], -2000000);
    final summary = await repo.getSummary(FinancialPeriod.forDate(d, 1));
    expect(summary.income, 0);
    expect(summary.expense, 0);
    final t = (await repo.getAccountTransactions(valu)).single;
    expect(t.accountId, isNull);
    expect(t.effectOn(valu), 1000000);
    expect(await repo.exportCsv(), contains('مصدر خارجي'));

    expect(
      () => repo.addTransaction(type: TxType.transfer, amount: 1, date: d, accountId: valu),
      throwsArgumentError,
    );
  });

  test('الشراء بالتقسيط: مصروف واحد، أقساط مجموعها مضبوط، والسداد تحويل', () async {
    final valu = await repo.addAccount('valU', 'financing', creditLimit: 20000000);
    final bank = await repo.addAccount('البنك', 'bank', openingBalance: 9000000);
    final cat = (await repo.getCategories(type: 'expense')).first;
    final planId = await repo.addInstallmentPlan(
      debtAccountId: valu,
      name: 'موبايل',
      totalAmount: 10000000,
      months: 3,
      firstDueDate: DateTime(2026, 1, 31),
      purchaseDate: DateTime(2026, 1, 1),
      categoryId: cat.id,
      payFromAccountId: bank,
    );

    expect((await repo.accountBalances())[valu], -10000000);
    final reminders = await db.db.query('reminders', where: 'bill_id = ?', whereArgs: [planId], orderBy: 'due_date');
    expect(reminders.map((r) => r['due_date']), ['2026-01-31', '2026-02-28', '2026-03-31']);
    expect(reminders.map((r) => r['amount']), [3333333, 3333333, 3333334]);

    // توليد التذكيرات مرة تانية ما يكررش ولا يغيّر القسط الأخير
    await repo.generateReminders(today: DateTime(2026, 1, 1), horizonDays: 400);
    expect((await db.db.query('reminders', where: 'bill_id = ?', whereArgs: [planId])).length, 3);

    var plan = (await repo.getInstallmentPlans(valu)).single;
    expect(plan.count, 3);
    expect(plan.total, 10000000);
    expect(plan.nextDue, DateTime(2026, 1, 31));
    expect(plan.nextAmount, 3333333);

    final open = await repo.getOpenReminders(today: DateTime(2026, 1, 25), days: 10);
    expect(open.single.isInstallment, isTrue);
    expect(open.single.billAccountId, bank);

    // القسط الأول من البنك، والتاني من مصدر خارجي
    await repo.markReminderPaid(reminders[0]['id'] as int, paidOn: DateTime(2026, 1, 30));
    await repo.markReminderPaid(reminders[1]['id'] as int, paidOn: DateTime(2026, 2, 27), external: true);
    final b = await repo.accountBalances();
    expect(b[valu], -3333334);
    expect(b[bank], 9000000 - 3333333);

    final jan = await repo.getSummary(FinancialPeriod.forDate(DateTime(2026, 1, 15), 1));
    expect(jan.expense, 10000000, reason: 'المشتريات مصروف مرة واحدة');
    final feb = await repo.getSummary(FinancialPeriod.forDate(DateTime(2026, 2, 15), 1));
    expect(feb.expense, 0, reason: 'سداد القسط مش مصروف');

    plan = (await repo.getInstallmentPlans(valu)).single;
    expect(plan.paidCount, 2);
    expect(plan.remaining, 3333334);
    expect(plan.nextDue, DateTime(2026, 3, 31));

    // حذف حركة السداد يرجّع القسط غير مدفوع
    final payTx = (await repo.getAccountTransactions(valu)).firstWhere((t) => t.accountId == null);
    await repo.deleteTransaction(payTx.id);
    expect((await repo.getInstallmentPlans(valu)).single.paidCount, 1);

    await repo.cancelInstallmentPlan(planId);
    expect(await repo.getInstallmentPlans(valu), isEmpty);
    expect((await repo.accountBalances())[valu], -3333334 - 3333333);
  });

  test('خطة قديمة بدون تسجيل المشتريات تتابع الأقساط بس', () async {
    final card = await repo.addAccount('Contact', 'financing', openingBalance: -6000000);
    await repo.addInstallmentPlan(
      debtAccountId: card,
      name: 'تلاجة',
      totalAmount: 6000000,
      months: 12,
      firstDueDate: DateTime(2026, 11, 10),
      recordPurchase: false,
    );
    expect((await repo.accountBalances())[card], -6000000);
    final plan = (await repo.getInstallmentPlans(card)).single;
    expect(plan.count, 12);
    expect(plan.bill.endDate, DateTime(2027, 10, 10));
    expect(plan.nextAmount, 500000);
  });

  test('ترقية الإصدار 4 إلى 5 تحافظ على البيانات وتضيف الحد الائتماني والأقساط', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v4.db';
    final v4 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, _) async {
            for (final sql in [...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4]) {
              await db.execute(sql);
            }
            await AppDatabase.seed(db);
          },
        ));
    final now = DateTime.now().toIso8601String();
    final card = await v4.insert(
        'accounts', {'name': 'بطاقة', 'type': 'card', 'opening_balance': -5000, 'created_at': now});
    await v4.insert('bills', {
      'name': 'كهرباء', 'amount': 100, 'first_due_date': '2026-05-01', 'created_at': now,
    });
    await v4.close();

    final db5 = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final r = FinanceRepository(db5);
    final a = (await r.getAccounts()).firstWhere((a) => a.id == card);
    expect(a.isLiability, isTrue);
    expect(a.creditLimit, isNull);
    expect((await r.getBills()).single.isInstallment, isFalse);
    await r.updateAccount(card, name: 'بطاقة', type: 'card', openingBalance: -5000, icon: 'card', color: 1, creditLimit: 9000);
    expect((await r.getAccounts()).firstWhere((a) => a.id == card).creditLimit, 9000);
    await db5.close();
  });

  testWidgets('صفحة حساب الدين تعرض المتاح والقسط الجاي وخطة الأقساط', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    late int valu;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      valu = await repo.addAccount('valU', 'financing', creditLimit: 20000000);
      final cat = (await repo.getCategories(type: 'expense')).first;
      final next = DateTime.now().add(const Duration(days: 10));
      await repo.addInstallmentPlan(
        debtAccountId: valu,
        name: 'لابتوب',
        totalAmount: 12000000,
        months: 6,
        firstDueDate: next,
        categoryId: cat.id,
      );
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: MaterialApp(
        locale: const Locale('ar'),
        home: Directionality(textDirection: TextDirection.rtl, child: AccountDetailScreen(valu)),
      ),
    ));
    await settleWithDb(tester);

    expect(find.text('المبلغ المستحق عليك'), findsOneWidget);
    expect(find.textContaining('المتاح للاستخدام'), findsOneWidget);
    expect(find.textContaining('القسط الجاي'), findsOneWidget);
    // خطة الأقساط داخل لوحة الدين (الملاحظة تظهر كمان تحت حركة الشراء).
    expect(find.descendant(of: find.byType(DebtPanel), matching: find.text('لابتوب')), findsOneWidget);
    expect(find.textContaining('مدفوع 0 من 6'), findsOneWidget);
    expect(find.text('سداد'), findsOneWidget);
    expect(find.text('شراء بالتقسيط'), findsOneWidget);
    expect(state.creditOf(state.accountById(valu)!).available, 8000000);
  });
}
