import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/bills_screen.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime.now();
  DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);

  late AppDatabase db;
  Future<FinanceRepository> openRepo() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    return FinanceRepository(db);
  }

  tearDown(() => db.close());

  test('إلغاء موعد واحد: الباقي يفضل، والموعد ميرجعش مع التوليد، والتراجع يرجّعه', () async {
    final repo = await openRepo();
    await repo.addBill(name: 'جمعية', amount: 1100000, firstDueDate: day(1), recurrence: 'weekly', accountId: 1);
    final before = await repo.getOpenReminders();
    await repo.skipReminder(before.first.id);
    await repo.generateReminders();
    final after = await repo.getOpenReminders();
    expect(after.map((r) => r.dueDate), before.skip(1).map((r) => r.dueDate));
    expect(await repo.accountBalance(1), 0);
    await repo.unskipReminder(before.first.id);
    expect((await repo.getOpenReminders()).length, before.length);
  });

  test('إيقاف الفاتورة: المتأخر والجاي يختفوا، والمدفوع يفضل، والفاتورة التانية متتأثرش', () async {
    final repo = await openRepo();
    final id = await repo.addBill(name: 'جمعية', amount: 1100000, firstDueDate: day(-14), recurrence: 'weekly', accountId: 1);
    await repo.addBill(name: 'بواب', amount: 20000, firstDueDate: day(5), recurrence: 'once', accountId: 1);
    await repo.markReminderPaid((await repo.getOpenReminders()).first.id);
    await repo.deactivateBill(id);
    await repo.generateReminders();
    expect((await repo.getOpenReminders()).map((r) => r.billName), ['بواب']);
    expect((await repo.getTransactions(FinancialPeriod.forDate(now, 1))).single.amount, 1100000);
  });

  Future<AppState> pumpScreen(WidgetTester tester, Future<void> Function(FinanceRepository) seed) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final repo = await openRepo();
      await seed(repo);
      state = AppState(repo);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: BillsScreen()),
      ),
    ));
    await tester.pumpAndSettle();
    return state;
  }

  /// يستنى قاعدة البيانات (خارج ساعة الاختبار الوهمية) وبعدها الواجهة.
  Future<void> settleDb(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('من قائمة الفاتورة: إلغاء موعد بس وتراجع، وبعدها إيقافها كلها بتأكيد', (tester) async {
    final state = await pumpScreen(
        tester, (r) => r.addBill(name: 'جمعية', amount: 1100000, firstDueDate: day(7), accountId: 1));
    expect(state.openReminders.length, 1);

    await tester.tap(find.byTooltip('خيارات الفاتورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('إلغاء موعد'));
    await settleDb(tester);
    expect(state.openReminders, isEmpty);

    await tester.tap(find.text('تراجع'));
    await settleDb(tester);
    expect(state.openReminders.length, 1);

    await tester.tap(find.byTooltip('خيارات الفاتورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إيقاف الفاتورة كلها'));
    await tester.pumpAndSettle();
    expect(state.openReminders.length, 1); // لسه مستني التأكيد
    await tester.tap(find.widgetWithText(FilledButton, 'إيقاف الفاتورة'));
    await settleDb(tester);
    expect(state.openReminders, isEmpty);
    expect(await tester.runAsync(state.repo.getBills), isEmpty);
  });

  testWidgets('ضغطتين على حفظ يعملوا فاتورة واحدة', (tester) async {
    final state = await pumpScreen(tester, (_) async {});
    await tester.tap(find.text('فاتورة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'جمعية');
    await tester.enterText(find.byType(TextField).at(1), '11000');
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pump();
    await tester.tap(find.text('حفظ'), warnIfMissed: false);
    await settleDb(tester);
    expect((await tester.runAsync(state.repo.getBills))!.length, 1);
    expect(find.text('حفظ'), findsNothing);
  });
}
