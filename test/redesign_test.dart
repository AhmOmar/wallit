import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/look.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/data/seed_data.dart';
import 'package:wallit/main.dart';
import 'package:wallit/services/merchant_rules.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/look_theme.dart';
import 'package:wallit/ui/widgets/day_card.dart';
import 'package:wallit/ui/widgets/motion.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;

  setUp(() async {
    await initializeDateFormatting('ar');
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
  });
  tearDown(() => db.close());

  test('ترقية الإصدار 8 إلى 9: البيانات زي ما هي والشكل الأساسي أزرق', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v8.db';
    final v8 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 8,
          onCreate: (d, _) async {
            for (final sql in [...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, ...migrationV6, ...migrationV7, ...migrationV8]) {
              await d.execute(sql);
            }
            await AppDatabase.seed(d);
          },
        ));
    await v8.update('settings', {'month_start_day': 25, 'theme_mode': 'dark'});
    await v8.close();
    final up = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final r = FinanceRepository(up);
    final s = await r.getSettings();
    expect(s.look, const Look());
    expect(s.look.color, LookColor.blue);
    expect((s.monthStartDay, s.themeMode), (25, 'dark'));
    expect(await r.getWallpaper(), isNull);
    await up.close();
  });

  test('الشكل والصورة بيتحفظوا، والقيمة المجهولة بترجع للأساسي', () async {
    const look = Look(color: LookColor.violet, shape: LookShape.photo, card: LookCard.outline, tx: LookTx.day);
    await repo.updateSettings(look: look);
    await repo.setWallpaper(Uint8List.fromList([1, 2]));
    await repo.setWallpaper(Uint8List.fromList([3, 4, 5]));
    expect((await repo.getSettings()).look, look);
    expect(await repo.getWallpaper(), [3, 4, 5]);
    expect(Look.fromMap({'look_color': 'neon'}).color, LookColor.blue);
    // صورة مختارة ومش موجودة: إضاءة ناعمة بدل شاشة فاضية.
    expect(const LookTheme(look: look, dark: false).shape, LookShape.glow);
  });

  test('حذف حركة وتراجع: كل حاجة ترجع زي ما كانت', () async {
    final food = (await repo.getCategories(type: 'expense')).first;
    final id = await repo.addTransaction(
        type: TxType.expense, amount: 45000, date: DateTime(2026, 12, 3), accountId: 1, categoryId: food.id, note: 'غدا');
    Future<Map<String, Object?>?> row() async =>
        (await db.db.query('transactions', where: 'id = ?', whereArgs: [id])).firstOrNull;
    final before = await row();
    final balance = await repo.accountBalances();
    final deleted = await repo.deleteForUndo(id);
    expect(await row(), isNull);
    await repo.restoreTransaction(deleted!);
    expect(await row(), before);
    expect(await repo.accountBalances(), balance);
    expect(await repo.deleteForUndo(999), isNull);
  });

  test('التراجع عن حذف حركة ادخار بيرجّع المبلغ المحقق في الهدف', () async {
    final goal = await repo.addSavingsGoal('عربية', 1000000);
    await repo.contributeToGoal(goal, 200000, accountId: 1);
    Future<Object?> saved() async => (await db.db.query('savings_goals')).single['saved_amount'];
    expect(await saved(), 200000);
    final id = (await db.db.query('transactions')).single['id'] as int;
    final d = await repo.deleteForUndo(id);
    expect(await saved(), 0);
    await repo.restoreTransaction(d!);
    expect(await saved(), 200000);
  });

  test('الميزانيات المقترحة من متوسط شهرين على الأقل، والمرفوض ميرجعش', () async {
    final cats = await repo.getCategories(type: 'expense');
    final now = FinancialPeriod.forDate(DateTime(2026, 12, 15), 1);
    Future<void> spend(int cat, int amount, int month) => repo.addTransaction(
        type: TxType.expense, amount: amount, date: DateTime(2026, month, 5), accountId: 1, categoryId: cat);
    await spend(cats[0].id, 900000, 10);
    await spend(cats[0].id, 1010000, 11);
    await spend(cats[1].id, 500000, 11); // شهر واحد بس
    final list = await repo.budgetSuggestions(now, 1);
    expect(list.map((b) => (b.category.id, b.amount)), [(cats[0].id, 1000000)]); // 955 لأقرب 50 لفوق
    await repo.dismissSuggestion(list.single.key);
    expect(await repo.budgetSuggestions(now, 1), isEmpty);
  });

  test('المحلات المعروفة بتتصنف من أول مرة، وكل القواعد على فئات وبنود موجودة', () async {
    final names = {for (final c in seedExpenseCategories) c.name: c.items};
    for (final (m, cat, item) in [
      ('CARREFOUR MAADI', 'طعام', 'بقالة وسوبرماركت'),
      ('UBER TRIP', 'مواصلات', 'تاكسي وتطبيقات'),
      ('Talabat', 'طعام', 'مطاعم'),
      ('صيدلية العزبي', 'صحة', 'أدوية'),
    ]) {
      expect(MerchantRules.match(m), (cat, item), reason: m);
      expect(names[cat]!.map((i) => i.toString()).join('|'), contains(item));
      final sug = await repo.suggestionFor(m);
      final c = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.id == sug!.categoryId);
      expect(c.name, cat);
      expect(c.items.firstWhere((i) => i.id == sug!.itemId).name, item);
    }
    expect(await repo.suggestionFor('AHMED STORE XYZ'), isNull);
  });

  group('الشاشات', () {
    late AppState state;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        final cats = await repo.getCategories(type: 'expense');
        final now = DateTime.now();
        await repo.addTransaction(type: TxType.expense, amount: 11000, date: now, accountId: 1, categoryId: cats[0].id);
        await repo.addTransaction(type: TxType.expense, amount: 22000, date: now, accountId: 1, categoryId: cats[1].id);
        state = AppState(repo);
        await state.init();
      });
      await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
      await tester.pumpAndSettle();
    }

    testWidgets('السحب بيظهر الحذف، والتراجع بيرجّع الحركة', (tester) async {
      await open(tester);
      await tester.tap(find.text('الحركات'));
      await tester.pumpAndSettle();
      expect(find.byType(SwipeActions), findsNWidgets(2));
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      await tester.drag(find.byType(SwipeActions).first, const Offset(160, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await settle(tester);
      expect(state.transactions.length, 1);
      await tester.tap(find.text('تراجع'));
      await settle(tester);
      expect(state.transactions.length, 2);
      expect(find.byType(SwipeActions), findsNWidgets(2));
    });

    for (final (tx, scale) in [(LookTx.each, 1.0), (LookTx.each, 1.6), (LookTx.day, 1.0)]) {
      testWidgets('رأس اليوم على سطرين واليوم والتاريخ باينين كاملين: ${tx.name} ×$scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(() async {
          for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            final bytes = File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync();
            await (FontLoader('IBMPlexSansArabic')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
          }
          await repo.updateSettings(look: Look(tx: tx, card: LookCard.outline));
          await repo.addTransaction(type: TxType.income, amount: 7904487, date: DateTime.now(), accountId: 1);
          await repo.addTransaction(type: TxType.expense, amount: 752891, date: DateTime.now(), accountId: 1);
        });
        await open(tester);
        await tester.tap(find.text('الحركات'));
        await settle(tester);
        final header = find.byType(DayHeader);
        final texts = find.descendant(of: header, matching: find.byType(RichText));
        expect(texts, findsNWidgets(4));
        for (final e in texts.evaluate()) {
          expect((e.renderObject! as RenderParagraph).didExceedMaxLines, isFalse);
        }
        final day = tester.getRect(find.descendant(of: header, matching: find.textContaining('اليوم •')));
        final date = tester.getRect(
            find.descendant(of: header, matching: find.text(DateFormat('d MMMM', 'ar').format(DateTime.now()))));
        expect(date.top, greaterThanOrEqualTo(day.bottom));
        expect(tester.takeException(), isNull);
        //SHOT
      });
    }

    testWidgets('يوم وأسبوع وسنة، والبحث بيرجع للشهر لما يتقفل', (tester) async {
      await open(tester);
      await tester.tap(find.text('الحركات'));
      await tester.pumpAndSettle();
      for (final r in ['يوم', 'أسبوع']) {
        await tester.tap(find.text(r));
        await settle(tester);
        expect(find.byType(SwipeActions), findsNWidgets(2), reason: r);
      }
      await tester.tap(find.byTooltip('السابق'));
      await settle(tester);
      expect(find.text('لا توجد حركات في المدة دي'), findsOneWidget);
      await tester.tap(find.text('سنة'));
      await settle(tester);
      await tester.tap(find.text('2 حركة'));
      await settle(tester);
      expect(find.byKey(const Key('period-dropdown')), findsOneWidget);
      expect(find.byType(DayHeader), findsOneWidget);

      await tester.tap(find.byTooltip('بحث وفلترة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'مفيش كده');
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.text('لا توجد نتائج'), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق البحث'));
      await settle(tester);
      expect(find.byType(SwipeActions), findsNWidgets(2));
    });

    testWidgets('فئة من الرئيسية بتفتح حركاتها بس', (tester) async {
      await open(tester);
      final cat = find.textContaining('1 حركة', findRichText: true);
      while (cat.evaluate().isEmpty) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(cat.first);
      await tester.pumpAndSettle();
      await tester.tap(cat.first);
      await tester.pumpAndSettle();
      expect(find.byType(SwipeActions), findsOneWidget);
      await tester.tap(find.byTooltip('مسح الفلاتر'));
      await tester.pumpAndSettle();
      expect(find.byType(SwipeActions), findsNWidgets(2));
    });

    testWidgets('المظهر: تغيير اللون والكروت، وليل داكن دايماً', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('المزيد'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('المظهر'), 150, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('المظهر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المظهر'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(LookColor.violet)));
      await settle(tester);
      expect(state.settings.look.color, LookColor.violet);
      await tester.tap(find.text('مليان'));
      await settle(tester);
      expect(state.settings.look.card, LookCard.solid);
      await tester.runAsync(() => state.setThemeMode('light'));
      await tester.tap(find.byKey(const ValueKey(LookColor.night)));
      await settle(tester);
      expect(Theme.of(tester.element(find.text('الكروت'))).brightness, Brightness.dark);
    });

    testWidgets('خط الموبايل الكبير والإنجليزي من غير تداخل', (tester) async {
      await open(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(() async {
        final cats = await repo.getCategories(type: 'expense');
        await repo.setBudget(cats[0].id, 12000);
        await state.setLanguage('en');
      });
      await tester.pumpAndSettle();
      for (final tab in ['Transactions', 'Budgets', 'Accounts', 'Home']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
      await tester.runAsync(() => state.setLanguage('ar'));
    });
  });
}
