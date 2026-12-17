import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/add_transaction_screen.dart';

import 'accounts_test.dart' show settleWithDb;

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;
  late int bank;
  late Category transport;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
    bank = await repo.addAccount('البنك', 'bank');
    final cats = await repo.getCategories(type: 'expense');
    transport = cats.firstWhere((c) => c.name == 'مواصلات');
    final fun = cats.firstWhere((c) => c.name == 'ترفيه');
    Future<void> add(String note, int amount, int day, Category c, {int? account}) => repo.addTransaction(
        type: TxType.expense, amount: amount, date: DateTime(2026, 12, day), accountId: account ?? 1, categoryId: c.id, note: note);
    await add('جراج', 50000, 1, transport, account: bank);
    await add('جراج', 60000, 5, transport, account: bank);
    await add('جيم', 800000, 2, fun);
    await add('برجر', 200000, 3, fun);
  });
  tearDown(() => db.close());

  test('الحركات السابقة تتجمع، والبحث يطابق أول حرف ويتجاهل الهمزات', () async {
    final all = await repo.transactionTemplates();
    expect(all.length, 3);
    final garage = all.firstWhere((t) => t.label == 'جراج');
    expect(garage.count, 2);
    expect(garage.amount, 60000, reason: 'مبلغ آخر مرة');
    expect(garage.accountId, bank);

    final j = TxTemplate.match(all, 'ج');
    expect(j.map((t) => t.label), ['جراج', 'جيم', 'برجر'], reason: 'اللي بيبدأ بالحرف الأول، والأكتر استخداماً قبل');
    expect(TxTemplate.match(all, 'جي').single.label, 'جيم');
    expect(TxTemplate.match(all, 'مواصلات').single.label, 'جراج', reason: 'يدوّر في الفئة كمان');
    expect(TxTemplate.fold('إيجار الشقة'), 'ايجار الشقه');
    expect(TxTemplate.match(all, ''), isEmpty);
  });

  testWidgets('كتابة "ج" تقترح، والاختيار يملا الفئة والحساب والمبلغ', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: AddTransactionScreen())),
    ));
    await settleWithDb(tester);

    await tester.enterText(find.byType(TextField).at(1), 'ج');
    await tester.pumpAndSettle();
    expect(find.text('جيم'), findsOneWidget);
    expect(find.text('برجر'), findsOneWidget);
    await tester.tap(find.text('جراج').last);
    await tester.pumpAndSettle();

    expect(find.text('60'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await settleWithDb(tester);
    final last = (await tester.runAsync(() => repo.getAccountTransactions(bank)))!.first;
    expect(last.note, 'جراج');
    expect(last.categoryId, transport.id);
    expect(last.amount, 60000);
  });
}
