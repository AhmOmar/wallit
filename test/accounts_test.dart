import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/main.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/widgets/day_card.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
  });
  tearDown(() => db.close());

  test('أرصدة الحسابات وحركات كل حساب تشمل التحويلات في الاتجاهين', () async {
    final bank = await repo.addAccount('البنك', 'bank', openingBalance: 5000000);
    final food = (await repo.getCategories(type: 'expense')).first;
    final salary = (await repo.getCategories(type: 'income')).first;
    final d = DateTime(2026, 5, 1);
    await repo.addTransaction(type: TxType.income, amount: 10000000, date: d, accountId: bank, categoryId: salary.id);
    await repo.addTransaction(type: TxType.transfer, amount: 2000000, date: d, accountId: bank, toAccountId: 1);
    await repo.addTransaction(type: TxType.expense, amount: 500000, date: d, accountId: 1, categoryId: food.id);

    final b = await repo.accountBalances();
    expect(b[bank], 13000000);
    expect(b[1], 1500000);
    expect(b[bank], await repo.accountBalance(bank));

    final cashTxs = await repo.getAccountTransactions(1);
    expect(cashTxs.length, 2);
    final transfer = cashTxs.firstWhere((t) => t.type == TxType.transfer);
    expect(transfer.accountName, 'البنك');
    expect(transfer.toAccountName, 'نقدي');
    expect(transfer.effectOn(1), 2000000);
    expect(transfer.effectOn(bank), -2000000);
    expect((await repo.getAccountTransactions(bank)).length, 2);
  });

  test('تطبيق التمويل التزام يُخصم من صافي الثروة، وسداد القسط يقلل المستحق', () async {
    final valu = await repo.addAccount('valU', 'financing', openingBalance: -6000000);
    final fund = await repo.addAccount('صندوق', 'investment', openingBalance: 4000000);
    final food = (await repo.getCategories(type: 'expense')).first;
    final d = DateTime(2026, 5, 1);
    // شراء بالتقسيط يزيد المستحق، ودفع قسط من النقدي يقلله
    await repo.addTransaction(type: TxType.expense, amount: 1200000, date: d, accountId: valu, categoryId: food.id);
    await repo.addTransaction(type: TxType.transfer, amount: 1000000, date: d, accountId: 1, toAccountId: valu);

    final accounts = await repo.getAccounts();
    expect(accounts.firstWhere((a) => a.id == valu).isLiability, isTrue);
    expect(accounts.firstWhere((a) => a.id == fund).isLiability, isFalse);
    final b = await repo.accountBalances();
    expect(b[valu], -6200000);
    expect(await repo.netWorth(), -1000000 - 6200000 + 4000000);
  });

  test('التحويل لنفس الحساب مرفوض', () async {
    expect(
      () => repo.addTransaction(type: TxType.transfer, amount: 1000, date: DateTime(2026), accountId: 1, toAccountId: 1),
      throwsArgumentError,
    );
  });

  test('تعديل الحركة يغير المبلغ والحساب والنوع', () async {
    final bank = await repo.addAccount('البنك', 'bank');
    final food = (await repo.getCategories(type: 'expense')).first;
    final id = await repo.addTransaction(
        type: TxType.expense, amount: 1000000, date: DateTime(2026, 5, 1), accountId: 1, categoryId: food.id);
    await repo.updateTransaction(id,
        type: TxType.expense, amount: 300000, date: DateTime(2026, 5, 2), accountId: bank, categoryId: food.id, note: 'عشاء');
    var b = await repo.accountBalances();
    expect(b[1], 0);
    expect(b[bank], -300000);
    final t = (await repo.getAccountTransactions(bank)).single;
    expect(t.note, 'عشاء');
    expect(t.date, DateTime(2026, 5, 2));

    await repo.updateTransaction(id, type: TxType.transfer, amount: 300000, date: DateTime(2026, 5, 2),
        accountId: bank, toAccountId: 1, categoryId: food.id);
    final tr = (await repo.getAccountTransactions(1)).single;
    expect(tr.type, TxType.transfer);
    expect(tr.categoryId, isNull);
    b = await repo.accountBalances();
    expect(b[1], 300000);
  });

  test('تعديل إيداع الادخار يعدّل رصيد الهدف', () async {
    final goal = await repo.addSavingsGoal('سفر', 1000000);
    await repo.contributeToGoal(goal, 400000, accountId: 1);
    final tx = (await repo.getAccountTransactions(1)).single;
    await repo.updateTransaction(tx.id, type: TxType.saving, amount: 1000000, date: tx.date, accountId: 1);
    final g = (await repo.getSavingsGoals()).single;
    expect(g.savedAmount, 1000000);
    expect(g.isCompleted, isTrue);
  });

  testWidgets('شاشة الحسابات تفتح حركات الحساب وتعدّل حركة', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final food = (await repo.getCategories(type: 'expense')).first;
      await repo.addTransaction(
          type: TxType.expense, amount: 250000, date: DateTime.now(), accountId: 1, categoryId: food.id, note: 'فطار');
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('الحسابات'));
    await tester.pumpAndSettle();
    expect(find.text('حساباتي'), findsOneWidget);

    await tester.tap(find.text('نقدي').first);
    await settleWithDb(tester);
    expect(find.text('الرصيد الحالي'), findsOneWidget);
    expect(find.textContaining('فطار'), findsOneWidget);

    await tester.tap(find.textContaining('فطار'));
    await tester.pumpAndSettle();
    expect(find.text('تعديل الحركة'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'المبلغ'), '300');
    await tester.tap(find.text('حفظ التعديل'));
    await settleWithDb(tester);
    expect(state.balanceOf(1), -300000);
  });

  testWidgets('حركات الحساب تظهر في كارت لكل يوم مع إجمالي اليوم', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final food = (await repo.getCategories(type: 'expense')).first;
      final salary = (await repo.getCategories(type: 'income')).first;
      await repo.addTransaction(type: TxType.expense, amount: 36000, date: now, accountId: 1, categoryId: food.id);
      await repo.addTransaction(type: TxType.income, amount: 250000, date: now, accountId: 1, categoryId: salary.id);
      await repo.addTransaction(type: TxType.expense, amount: 17000, date: yesterday, accountId: 1, categoryId: food.id);
      await repo.addTransaction(type: TxType.expense, amount: 9000, date: yesterday, accountId: 1, categoryId: food.id);
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الحسابات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نقدي').first);
    await settleWithDb(tester);

    expect(find.textContaining('اليوم •'), findsOneWidget);
    expect(find.textContaining('أمس •'), findsOneWidget);
    // إجمالي اليوم: وارد ٢٬٥٠٠ وصادر ٣٦٠، وأمس صادر ٢٦٠ فقط.
    expect(find.text('+ ${state.fmt(250000)}'), findsWidgets);
    expect(find.text('- ${state.fmt(36000)}'), findsWidgets);
    expect(find.text('- ${state.fmt(26000)}'), findsOneWidget);
  });

  testWidgets('صفحة الحركات تعرض كارت لكل يوم مع إجمالي الداخل والخارج', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final bank = await repo.addAccount('البنك', 'bank');
      final food = (await repo.getCategories(type: 'expense')).first;
      final salary = (await repo.getCategories(type: 'income')).first;
      await repo.addTransaction(type: TxType.expense, amount: 36000, date: now, accountId: 1, categoryId: food.id);
      await repo.addTransaction(type: TxType.income, amount: 250000, date: now, accountId: 1, categoryId: salary.id);
      // التحويل بين الحسابات مش دخل ولا مصروف، فمايدخلش في إجمالي اليوم.
      await repo.addTransaction(type: TxType.transfer, amount: 50000, date: now, accountId: bank, toAccountId: 1);
      await repo.addTransaction(type: TxType.expense, amount: 17000, date: yesterday, accountId: 1, categoryId: food.id);
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الحركات'));
    await tester.pumpAndSettle();

    expect(find.byType(DayCard), findsNWidgets(now.month == yesterday.month ? 2 : 1));
    expect(find.textContaining('اليوم •'), findsOneWidget);
    // مرة في رأس الكارت ومرة في سطر الحركة نفسها.
    expect(find.text('+ ${state.fmt(250000)}'), findsNWidgets(2));
    expect(find.text('- ${state.fmt(36000)}'), findsNWidgets(2));
    expect(find.text('+ ${state.fmt(300000)}'), findsNothing);
  });
}

/// يترك استعلامات قاعدة البيانات الحقيقية تكتمل بين إطارات الاختبار.
Future<void> settleWithDb(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}
