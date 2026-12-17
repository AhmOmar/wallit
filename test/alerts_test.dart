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

  test('تنبيهات الميزانية والحد الائتماني', () async {
    final cats = await repo.getCategories(type: 'expense');
    final food = cats[0], fun = cats[1], health = cats[2];
    await repo.setBudget(food.id, 1000000);
    await repo.setBudget(fun.id, 1000000);
    await repo.setBudget(health.id, 1000000);
    final card = await repo.addAccount('Visa', 'card', creditLimit: 5000000);
    await repo.addAccount('valU', 'financing', creditLimit: 5000000, openingBalance: -1000000);
    final now = DateTime.now();
    await repo.addTransaction(type: TxType.expense, amount: 850000, date: now, accountId: 1, categoryId: food.id);
    await repo.addTransaction(type: TxType.expense, amount: 1200000, date: now, accountId: 1, categoryId: fun.id);
    await repo.addTransaction(type: TxType.expense, amount: 300000, date: now, accountId: 1, categoryId: health.id);
    await repo.addTransaction(type: TxType.expense, amount: 4200000, date: now, accountId: card, categoryId: health.id);

    final s = AppState(repo);
    await s.init();
    final alerts = s.alerts;
    expect(alerts.length, 4, reason: 'ميزانية قرّبت + ميزانية اتخطت + الصحة اتخطت + الكارت قرّب. valU بعيد');
    expect(alerts.where((a) => a.accountId == card).single.message, contains('84%'));
    expect(alerts.where((a) => a.categoryId == fun.id).single.severe, isTrue);
    expect(alerts.where((a) => a.categoryId == food.id).single.severe, isFalse);
    expect(s.creditAlert(s.accountById(1)!), isNull);
  });

  testWidgets('الرئيسية تعرض تنبيه الحد الائتماني', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final card = await repo.addAccount('Visa', 'card', creditLimit: 1000000);
      final food = (await repo.getCategories(type: 'expense')).first;
      await repo.addTransaction(
          type: TxType.expense, amount: 1100000, date: DateTime.now(), accountId: card, categoryId: food.id);
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await settleWithDb(tester);
    expect(find.textContaining('Visa عدّى الحد الائتماني'), findsOneWidget);
  });
}
