import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/reports_screen.dart';
import 'package:wallit/core/look.dart';
import 'package:wallit/ui/look_theme.dart';
import 'package:wallit/ui/theme.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('تقرير الحساب: اختيار الحساب ومدة أكتر من شهر', (tester) async {
    late AppState state;
    late FinanceRepository repo;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      repo = FinanceRepository(db);
      final food = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.name == 'طعام');
      final bank = await repo.addAccount('البنك', 'bank');
      state = AppState(repo);
      await state.init();
      final p = state.period;
      final prev = p.previous(state.settings.monthStartDay);
      await repo.addTransaction(type: TxType.expense, amount: 10000, date: p.start, accountId: bank, categoryId: food.id);
      await repo.addTransaction(type: TxType.expense, amount: 5000, date: prev.start, accountId: bank, categoryId: food.id);
      await repo.addTransaction(type: TxType.expense, amount: 700, date: p.start, accountId: 1, categoryId: food.id);
      await state.refresh();
    });
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: MaterialApp(
        theme: buildTheme(const LookTheme(look: Look(), dark: false)),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const ReportsScreen(),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await tester.pumpAndSettle();
      }
    }

    String total(int minor) => state.fmt(minor);
    await settle();
    expect(find.text(total(10700)), findsWidgets); // كل الحسابات، الشهر المختار

    await tester.ensureVisible(find.text('البنك'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('البنك'));
    await settle();
    expect(find.text(total(10000)), findsWidgets);

    await tester.tap(find.byKey(const Key('report-range')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أكتر من شهر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض'));
    await settle();
    expect(find.text(total(15000)), findsWidgets); // الشهر المختار واللي قبله
  });
}
