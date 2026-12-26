import 'dart:io';

import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/main.dart';
import 'package:wallit/state/app_state.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallit/core/money.dart';
import 'package:wallit/l10n/en.dart';
import 'package:wallit/l10n/l10n.dart';

void main() {
  sqfliteFfiInit();
  tearDown(() => appLang = 'ar');

  test('كل نص في tr() ليه ترجمة إنجليزي', () {
    final missing = <String>{};
    final lit = RegExp(r"\btr\('((?:[^'\\]|\\.)*)'");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in lit.allMatches(f.readAsStringSync())) {
        final key = m.group(1)!.replaceAll(r'\n', '\n').replaceAll(r"\'", "'");
        if (!enStrings.containsKey(key)) missing.add('${f.path}: $key');
      }
    }
    expect(missing, isEmpty);
  });

  test('tr بيرجع العربي أو الإنجليزي ويحط المتغيرات', () {
    expect(tr('متاح {0}', ['5']), 'متاح 5');
    appLang = 'en';
    expect(tr('متاح {0}', ['5']), '5 available');
    expect(tr('نص مش مترجم'), 'نص مش مترجم');
  });

  test('المبلغ بالعلامة الإنجليزية والناقص قبلها', () {
    String plain(String s) => s.replaceAll(RegExp('[\u2066\u2069]'), '').replaceAll('\u00A0', ' ');
    expect(plain(Money.format(-1234500, 'EGP')), '-E£ 1,234.50');
    expect(plain(Money.format(1234500, 'EGP')), 'E£ 1,234.50');
    expect(plain(Money.format(250000, 'SAR', sign: '+')), '+SAR 250.00');
    expect(plain(Money.format(1000, 'KWD')), 'KWD 1.000');
    expect(plain(Money.format(-5000, 'USD')), '-\$ 5.00');
  });

  testWidgets('تغيير اللغة للإنجليزي بيترجم الواجهة ويتحفظ', (tester) async {
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      await initializeDateFormatting('en');
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      state = AppState(FinanceRepository(db));
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();
    expect(find.text('الرئيسية'), findsOneWidget);

    await tester.runAsync(() => state.setLanguage('en'));
    await tester.pumpAndSettle();
    expect(state.settings.language, 'en');
    expect(find.text('Home'), findsOneWidget);
    expect(find.byTooltip('New transaction'), findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Language'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Language'), findsOneWidget);

    await tester.runAsync(() => state.setLanguage('ar'));
    await tester.pumpAndSettle();
    expect(find.text('اللغة'), findsOneWidget);
  });
}
