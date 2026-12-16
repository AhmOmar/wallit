import 'package:material_ui/material_ui.dart' show Key, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/main.dart';
import 'package:wallit/state/app_state.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('التطبيق يفتح ويعرض الشاشات الأربع', (tester) async {
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      state = AppState(FinanceRepository(db));
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('period-dropdown')), findsOneWidget);

    // القائمة المنسدلة بتبدأ من فترة سبتمبر 2026، واختيارها بيغيّر الفترة.
    await tester.tap(find.byKey(const Key('period-dropdown')));
    await tester.pumpAndSettle();
    expect(state.availablePeriods.first.nameMonth, DateTime(2026, 9));
    await tester.scrollUntilVisible(find.text('سبتمبر ٢٠٢٦'), 100,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('أغسطس ٢٠٢٦'), findsNothing);
    await tester.tap(find.text('سبتمبر ٢٠٢٦'));
    await tester.pumpAndSettle();
    expect(state.period.nameMonth, DateTime(2026, 9));
    expect(find.text('حركة جديدة'), findsOneWidget);

    await tester.tap(find.text('الحركات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفواتير'));
    await tester.pumpAndSettle();
    expect(find.text('الفواتير والالتزامات'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('يوم بداية الشهر المالي'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('يوم بداية الشهر المالي'), findsOneWidget);
  });
}
