import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/core/period.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/services/bullion_dealers.dart';
import 'package:wallit/services/metal_prices.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/savings_assets_screen.dart';

const gold24 = (metal: 'gold', purity: 24);

Map<String, Object?> goldJson({num sell = 6411, String at = '2026-12-27T21:59:00Z'}) => {
      'checked_at': at,
      'currency': 'EGP',
      'unit': 'gram',
      'prices': {
        '24': {'buy': 6434, 'sell': sell},
        '21': {'buy': 5630, 'sell': 5610},
        'gold_pound': {'buy': 45040, 'sell': 44880},
      },
    };

const silverJson = {
  'xau': {'price': 193672.84, 'currency': 'EGP', 'unit': 'troy_oz'},
  'silver_usd_oz': 41.914501,
  'fx_rate': 53.881528,
  'price_as_of': '2026-12-28T23:00:22.000Z',
};

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;
  late List<Uri> calls;
  late http.Response Function(Uri) reply;

  setUp(() async {
    await initializeDateFormatting('ar');
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
    calls = [];
    reply = (u) => http.Response(jsonEncode(u.host == 'xaus.com' ? silverJson : goldJson()), 200);
  });
  tearDown(() => db.close());

  Future<AppState> makeState() async {
    final client = MockClient((r) async {
      calls.add(r.url);
      return reply(r.url);
    });
    final s = AppState(repo, metalService: MetalPriceService(client: client));
    await s.init();
    return s;
  }

  Future<void> addBar({int purity = 24, int? paid = 50000000}) => repo.saveMetalAsset(
      name: 'سبيكة', type: 'gold', currency: 'EGP', weight: 10000, purity: purity, purchaseValue: paid);

  test('سعر الذهب: البيع مش الشراء، والفضة من الأونصة والدولار', () {
    final g = MetalPriceService.parseGold(goldJson());
    expect({for (final q in g) q.key.purity: q.price}, {24: 6411000, 21: 5610000});
    final f = {for (final q in MetalPriceService.parseSilver(silverJson)) q.key.purity: q.price};
    expect(f[999], closeTo(72537, 5)); // 41.9145 × 53.8815 ÷ 31.1035 × 0.999
    expect(f[925], closeTo(f[999]! * 925 / 999, 2));
    expect(() => MetalPriceService.parseGold({...goldJson(), 'currency': 'USD'}), throwsFormatException);
  });

  test('من غير سبايك مفيش أي اتصال بالنت', () async {
    final s = await makeState();
    await repo.addAsset('ذهب قديم', 'gold', 1000000); // من غير وزن
    expect(await s.refreshMetalPrices(), isTrue);
    expect(calls, isEmpty);
  });

  test('تحديث السعر يحسب القيمة والمكسب وصافي الثروة، ومرة كل ساعة', () async {
    final s = await makeState();
    await addBar();
    await s.refreshMetalPrices();
    await s.refreshMetalPrices();
    expect(calls.length, 1);
    final a = (await repo.getAssets()).single;
    expect(a.currentValue, 64110000);
    expect(a.gain, 14110000);
    expect(s.netWorth, 64110000);
  });

  test('السعر اليدوي ليه الأولوية، والرجوع للتلقائي، والسعر القديم والفاشل مبيغيرش حاجة', () async {
    final s = await makeState();
    await addBar();
    await repo.setManualMetalPrice('EGP', gold24, 6000000);
    await s.refreshMetalPrices(force: true);
    expect((await repo.getAssets()).single.currentValue, 60000000);
    await repo.setManualMetalPrice('EGP', gold24, null);
    expect((await repo.getAssets()).single.currentValue, 64110000);

    reply = (_) => http.Response(jsonEncode(goldJson(sell: 1, at: '2026-12-20T00:00:00Z')), 200);
    await s.refreshMetalPrices(force: true);
    reply = (_) => http.Response('oops', 500);
    expect(await s.refreshMetalPrices(force: true), isFalse);
    expect((await repo.getAssets()).single.currentValue, 64110000);
  });

  test('بعملة غير الجنيه مفيش سعر من النت', () async {
    final s = await makeState();
    await addBar();
    await s.setCurrency('SAR');
    await s.refreshMetalPrices(force: true);
    expect(calls, isEmpty);
  });

  test('ترقية الإصدار 10 تحافظ على الأصول وتقبل الفضة', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v10.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 10,
          onCreate: (d, _) async {
            for (final sql in [
              ...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, //
              ...migrationV6, ...migrationV7, ...migrationV8, ...migrationV9, ...migrationV10,
            ]) {
              await d.execute(sql);
            }
            await AppDatabase.seed(d);
            await d.insert('assets', {
              'id': 7, 'name': 'سبيكة', 'type': 'gold', 'current_value': 5000, 'purchase_value': 4000,
              'note': 'ن', 'created_at': 'x', 'updated_at': 'x', //
            });
          },
        ));
    await old.close();
    final up = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final r = FinanceRepository(up);
    final a = (await r.getAssets()).single;
    expect((a.id, a.name, a.currentValue, a.purchaseValue, a.note, a.weight), (7, 'سبيكة', 5000, 4000, 'ن', null));
    await r.saveMetalAsset(name: 'ف', type: 'silver', currency: 'EGP', weight: 1000, purity: 999);
    expect((await r.getAssets()).length, 2);
    await up.close();
  });

  /// يستنى شغل قاعدة البيانات والنت الوهمي يخلص. كل لفة بتستنى دورها في طابور القاعدة، فالانتظار بعدد
  /// الخطوات مش بالوقت، ومش بيقصّر على جهاز بطيء (زي ما حصل على GitHub مع انتظار ثابت بالمللي ثانية).
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 60; i++) {
      await t.runAsync(() => db.db.rawQuery('SELECT 1'));
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  Future<AppState> pumpScreen(WidgetTester t) async {
    final s = (await t.runAsync(makeState))!;
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: s,
      child: const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: SavingsAssetsScreen())),
    ));
    await settle(t);
    return s;
  }

  Future<void> openForm(WidgetTester t, String metal) async {
    await t.tap(find.byIcon(Icons.add).last);
    await t.pumpAndSettle();
    await t.tap(find.text(metal).last);
    await settle(t);
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('إضافة سبيكة بالوزن من الشاشة، وبعدها سعر يدوي', (t) async {
    await pumpScreen(t);
    await openForm(t, 'ذهب');
    await t.enterText(field('الوزن بالجرام'), '10');
    await t.enterText(field('إجمالي سعر الشراء (اختياري)'), '70000');
    await t.pump();
    expect(find.textContaining('والقيمة'), findsOneWidget);
    await t.ensureVisible(find.text('حفظ'));
    await t.tap(find.text('حفظ'));
    await settle(t);
    var a = (await t.runAsync(repo.getAssets))!.single;
    expect((a.name, a.currentValue, a.gain), ('ذهب 10 جم', 64110000, -5890000));
    expect(find.textContaining('خسارة'), findsOneWidget);
    // من غير اختيار حساب = شراء قديم: مفيش خصم ولا حركة
    expect(a.paidAccountId, isNull);
    expect(await t.runAsync(() => repo.accountBalance(1)), 0);
    expect(find.textContaining('gramaty.app'), findsOneWidget);

    await t.tap(find.byIcon(Icons.edit_outlined));
    await t.pumpAndSettle();
    await t.enterText(field('سعر الجرام'), '7500');
    await t.tap(find.text('حفظ'));
    await settle(t);
    a = (await t.runAsync(repo.getAssets))!.single;
    expect(a.currentValue, 75000000);
    expect(find.textContaining('مكسب'), findsOneWidget);
    expect(find.text('سعر كتبته بنفسك'), findsOneWidget);
  });

  testWidgets('من غير نت: النموذج يطلب سعر الجرام', (t) async {
    reply = (_) => http.Response('', 503);
    await pumpScreen(t);
    await openForm(t, 'فضة');
    await t.enterText(field('الوزن بالجرام'), '100');
    await t.pump();
    await t.ensureVisible(find.text('حفظ'));
    await t.tap(find.text('حفظ'));
    await t.pump();
    expect(find.text('اكتب سعر الجرام النهارده'), findsOneWidget);
    await t.enterText(field('سعر الجرام النهارده'), '73');
    await t.ensureVisible(find.text('حفظ'));
    await t.tap(find.text('حفظ'));
    await settle(t);
    expect((await t.runAsync(repo.getAssets))!.single.currentValue, 7300000);
  });

  test('الكاش باك المعلن حسب الشركة والوزن', () {
    expect(knownCashback('BTC', gold24, 10000), 28500);
    expect(knownCashback('Gold Era', gold24, 250000), 12000);
    expect(knownCashback('Sam', gold24, 250000), isNull); // مش معروف: المستخدم يكتبه
    expect(knownCashback('BTC', (metal: 'silver', purity: 999), 50000), 2500);
    expect(knownCashback('Gold Era', (metal: 'gold', purity: 21), 8000), isNull);
  });

  Future<void> pick(WidgetTester t, String dealer) async {
    await t.ensureVisible(find.text('الشركة'));
    await t.tap(find.byType(DropdownButtonFormField<String?>));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(dealer).last);
    await t.pumpAndSettle();
    await t.tap(find.text(dealer).last);
    await t.pumpAndSettle();
  }

  Future<void> save(WidgetTester t) async {
    await t.ensureVisible(find.text('حفظ'));
    await t.tap(find.text('حفظ'));
    await settle(t);
  }

  testWidgets('اختيار شركة يضيف الكاش باك، وتاجر المستخدم بفرق بالسالب بيظهر المرة الجاية', (t) async {
    await pumpScreen(t);
    await openForm(t, 'ذهب');
    await t.enterText(field('الوزن بالجرام'), '10');
    await pick(t, 'Gold Era');
    expect(t.widget<TextField>(field('الكاش باك للجرام')).controller!.text, '28');
    await save(t);
    var a = (await t.runAsync(repo.getAssets))!.single;
    expect((a.dealer, a.extraPerGram, a.currentValue), ('Gold Era', 28000, 64390000));

    await openForm(t, 'ذهب');
    await t.enterText(field('الوزن بالجرام'), '1');
    await pick(t, 'شركة أو تاجر تاني...');
    await t.enterText(field('اسم الشركة أو التاجر'), 'محل الحاج');
    await t.enterText(field('الكاش باك للجرام'), '-20');
    await save(t);
    a = (await t.runAsync(repo.getAssets))!.last;
    expect((a.dealer, a.currentValue), ('محل الحاج', 6391000));

    await openForm(t, 'ذهب');
    await t.enterText(field('الوزن بالجرام'), '2');
    await pick(t, 'محل الحاج');
    expect(t.widget<TextField>(field('الكاش باك للجرام')).controller!.text, '-20');
  });

  test('كاش باك الجنيهات حسب الشركة والعملة', () {
    expect(knownCoinCashback('Gold Era', 8000), 24000);
    expect(knownCoinCashback('Negm Eldin Gold', 2000), 40000);
    expect(knownCoinCashback('BTC', 40000), 24000);
    expect(knownCoinCashback('Gold Era', 40000), isNull);
    expect(knownCoinCashback('ME Gold', 8000), isNull);
  });

  test('ترقية الإصدار 11 تحافظ على السبايك', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v11.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 11,
          onCreate: (d, _) async {
            for (final sql in [
              ...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, ...migrationV6, //
              ...migrationV7, ...migrationV8, ...migrationV9, ...migrationV10, ...migrationV11,
            ]) {
              await d.execute(sql);
            }
            await AppDatabase.seed(d);
            await d.insert('assets', {
              'name': 'سبيكة', 'type': 'gold', 'current_value': 5000, 'weight': 10000, 'purity': 24, //
              'dealer': 'BTC', 'extra_per_gram': 28500, 'created_at': 'x', 'updated_at': 'x',
            });
          },
        ));
    await old.close();
    final up = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final a = (await FinanceRepository(up).getAssets()).single;
    expect((a.weight, a.dealer, a.extraPerGram, a.coinWeight, a.coinCount), (10000, 'BTC', 28500, null, null));
    await up.close();
  });

  testWidgets('إضافة 3 جنيهات ذهب من Gold Era، وتعديل العدد', (t) async {
    await pumpScreen(t);
    await openForm(t, 'ذهب');
    await t.tap(find.byType(DropdownButtonFormField<int?>).first);
    await t.pumpAndSettle();
    await t.tap(find.text('جنيه ذهب').last);
    await t.pumpAndSettle();
    expect(field('الوزن بالجرام'), findsNothing);
    await t.enterText(field('العدد'), '1.5');
    await save(t);
    expect(find.text('اكتب عدد الجنيهات، زي 1 أو 3'), findsOneWidget);
    await t.enterText(field('العدد'), '3');
    await pick(t, 'Gold Era');
    await save(t);
    var a = (await t.runAsync(repo.getAssets))!.single;
    // 24 جم × (5610 + 24)
    expect((a.name, a.weight, a.purity, a.coinCount, a.currentValue), ('3 × جنيه ذهب', 24000, 21, 3, 135216000));

    await t.tap(find.text('3 × جنيه ذهب'));
    await settle(t);
    await t.enterText(field('العدد'), '2');
    await save(t);
    a = (await t.runAsync(repo.getAssets))!.single;
    expect((a.name, a.coinCount, a.currentValue), ('2 × جنيه ذهب', 2, 90144000));
  });

  /// تطبيق استثمار فيه 12,000 محوّلة من الكاش.
  Future<int> investmentApp() async {
    final id = await repo.addAccount('ثاندر', 'investment');
    await repo.addTransaction(type: TxType.transfer, amount: 12000000, date: DateTime.now(), accountId: 1, toAccountId: id);
    return id;
  }

  Future<void> buy(int account, {int? id, int paid = 5000000}) => repo.saveMetalAsset(
      id: id, name: 'جرامات', type: 'gold', currency: 'EGP', weight: 1000, purity: 24, currentValue: 5000000,
      purchaseValue: paid, paidAccountId: account); //

  test('الشراء من حساب: يقلل الرصيد، مش مصروف، وصافي الثروة مبيتحسبش مرتين', () async {
    final app = await investmentApp();
    final before = await repo.netWorth();
    await buy(app);
    expect(await repo.accountBalance(app), 7000000);
    expect((await repo.accountBalances())[app], 7000000);
    expect(await repo.netWorth(), before);
    final sum = await repo.getSummary(FinancialPeriod.forDate(DateTime.now(), 1));
    expect((sum.income, sum.expense), (0, 0));
    final tx = (await repo.getAccountTransactions(app)).firstWhere((t) => t.isAssetPurchase);
    expect((tx.amount, tx.note, tx.effectOn(app)), (5000000, 'جرامات', -5000000));
    // مش بيظهر كاقتراح في "حركة جديدة"
    expect((await repo.transactionTemplates()).where((t) => t.label == 'جرامات'), isEmpty);
    expect(await repo.exportCsv(), contains('ذهب أو فضة'));
  });

  test('تعديل الشراء وإلغاء الخصم والمسح بيرجّعوا الرصيد صح', () async {
    final app = await investmentApp();
    await buy(app);
    var a = (await repo.getAssets()).single;
    expect((a.paidAccountId, a.paidAccountName), (app, 'ثاندر'));
    await buy(app, id: a.id, paid: 6000000);
    expect(await repo.accountBalance(app), 6000000);
    await buy(1, id: a.id);
    expect((await repo.accountBalance(app), await repo.accountBalance(1)), (12000000, -17000000));
    await repo.saveMetalAsset(id: a.id, name: 'x', type: 'gold', currency: 'EGP', weight: 1000, purity: 24, purchaseValue: 1);
    expect(await repo.accountBalance(1), -12000000);

    await buy(app, id: a.id);
    await repo.deleteAsset(a.id, refund: true);
    expect(await repo.accountBalance(app), 12000000);

    await buy(app);
    a = (await repo.getAssets()).single;
    await repo.deleteAsset(a.id);
    expect(await repo.accountBalance(app), 7000000);
    final left = (await repo.getAccountTransactions(app)).first;
    expect((left.isAssetPurchase, left.assetId), (true, null));
    await expectLater(repo.saveMetalAsset(name: 'x', type: 'gold', currency: 'EGP', paidAccountId: app), throwsArgumentError);
  });

  test('ترقية الإصدار 12 تحافظ على الحركات والأصول', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/v12.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 12,
          onCreate: (d, _) async {
            for (final sql in [
              ...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, ...migrationV6, //
              ...migrationV7, ...migrationV8, ...migrationV9, ...migrationV10, ...migrationV11, ...migrationV12,
            ]) {
              await d.execute(sql);
            }
            await AppDatabase.seed(d);
            await d.insert('assets',
                {'name': 'سبيكة', 'type': 'gold', 'purchase_value': 4000, 'created_at': 'x', 'updated_at': 'x'});
            await d.insert('transactions', {
              'type': 'income', 'amount': 9000, 'date': '2026-12-01', 'account_id': 1, 'created_at': 'x', 'updated_at': 'x', //
            });
          },
        ));
    await old.close();
    final up = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final r = FinanceRepository(up);
    final a = (await r.getAssets()).single;
    expect((a.purchaseValue, a.paidAccountId, await r.accountBalance(1)), (4000, null, 9000));
    await r.saveMetalAsset(id: a.id, name: a.name, type: 'gold', currency: 'EGP', purchaseValue: 4000, paidAccountId: 1);
    expect(await r.accountBalance(1), 5000);
    await up.close();
  });

  testWidgets('من الشاشة: اتدفع من تطبيق الاستثمار، وبعدها المسح بيرجّع المبلغ', (t) async {
    late int app;
    await t.runAsync(() async => app = await investmentApp());
    final s = await pumpScreen(t);
    await openForm(t, 'ذهب');
    await t.enterText(field('الوزن بالجرام'), '1');
    final paidFrom = find.byKey(const ValueKey('paidFrom'));
    await t.ensureVisible(paidFrom);
    await t.pumpAndSettle();
    await t.tap(paidFrom);
    await t.pumpAndSettle();
    await t.tap(find.text('ثاندر').last);
    await t.pumpAndSettle();
    await save(t);
    expect(find.text('اكتب إجمالي سعر الشراء عشان نخصمه من الحساب'), findsOneWidget);
    await t.enterText(field('إجمالي سعر الشراء (اختياري)'), '5000');
    await t.pump();
    expect(find.textContaining('الرصيد بعد الشراء'), findsOneWidget);
    await save(t);
    expect(s.balanceOf(app), 7000000);

    await t.longPress(find.text('ذهب 1 جم'));
    await t.pumpAndSettle();
    await t.tap(find.text('امسح ورجّع المبلغ'));
    await settle(t);
    expect(s.balanceOf(app), 12000000);
    expect(await t.runAsync(repo.getAssets), isEmpty);
  });
}
