import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/services/bank_sms_parser.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/sms_imports_screen.dart';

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

  final t0 = DateTime(2026, 12, 1, 10);
  final inbox = [
    RawSms('CIB', 'Your credit card ending with 4321 was charged for EGP 250.00 at CARREFOUR on 01/12/26.', t0),
    RawSms('NBE', 'تم خصم مبلغ 80.00 جم من بطاقتكم رقم ****7788 لدى UBER بتاريخ 01/12/2026', t0.add(const Duration(hours: 1))),
    RawSms('CIB', 'Your OTP is 998877', t0.add(const Duration(hours: 2))),
    RawSms('Mom', 'كلمني', t0.add(const Duration(hours: 3))),
  ];

  test('الرسايل تتحفظ مستنية تأكيد، تتطابق بآخر 4 أرقام، ومتتكررش', () async {
    final card = await repo.addAccount('CIB Visa', 'card', cardLast4: '4321, 1111');
    expect((await repo.getAccounts()).firstWhere((a) => a.id == card).cardLast4, ['4321', '1111']);

    expect(await repo.importSms(inbox), 2);
    expect(await repo.importSms(inbox), 0, reason: 'نفس الرسايل متتقريش تاني');
    final pending = await repo.getPendingImports();
    expect(pending.length, 2);
    final cib = pending.firstWhere((p) => p.last4 == '4321');
    expect(cib.accountId, card);
    expect(cib.amount, 250000);
    expect(cib.isDebit, isTrue);
    expect(pending.firstWhere((p) => p.last4 == '7788').accountId, isNull);
    expect(await repo.lastImportedSmsAt(), t0.add(const Duration(hours: 1)).subtract(const Duration(days: 1)));
  });

  test('التأكيد يسجل الحركة ويربط الكارت الجديد بالحساب ويقترح نفس الفئة بعد كده', () async {
    final bank = await repo.addAccount('الأهلي', 'bank');
    await repo.importSms(inbox);
    final uber = (await repo.getPendingImports()).firstWhere((p) => p.last4 == '7788');
    final cat = (await repo.getCategories(type: 'expense'))[2];
    final txId = await repo.confirmImport(uber.id,
        type: TxType.expense, amount: uber.amount, date: uber.receivedAt, accountId: bank,
        categoryId: cat.id, itemId: cat.items.first.id, note: 'UBER');

    expect((await repo.accountBalances())[bank], -80000);
    expect((await repo.getAccounts()).firstWhere((a) => a.id == bank).cardLast4, ['7788']);
    expect(await repo.pendingImportCount(), 1);
    final row = (await db.db.query('sms_imports', where: 'id = ?', whereArgs: [uber.id])).single;
    expect(row['status'], 'added');
    expect(row['transaction_id'], txId);

    // رسالة جديدة من نفس الكارت تتطابق لوحدها، ونفس المحل ياخد نفس الفئة
    await repo.importSms([RawSms('NBE', 'تم خصم مبلغ 95.00 جم من بطاقتكم رقم ****7788 لدى UBER بتاريخ 02/12/2026', t0.add(const Duration(days: 1)))]);
    final next = (await repo.getPendingImports()).firstWhere((p) => p.amount == 95000);
    expect(next.accountId, bank);
    final sug = await repo.suggestionFor('uber');
    expect(sug?.categoryId, cat.id);
    expect(sug?.itemId, cat.items.first.id);

    await repo.ignoreImport(next.id);
    expect((await repo.getPendingImports()).any((p) => p.id == next.id), isFalse);
  });

  test('AppState يقرا من آخر رسالة اتقرت', () async {
    final state = AppState(repo);
    await state.init();
    DateTime? asked;
    expect(await state.importSms((since) async {
      asked = since;
      return inbox;
    }, now: DateTime(2026, 12, 10)), 2);
    expect(asked, DateTime(2026, 10, 26));
    expect(state.pendingImports, 2);
    await state.importSms((since) async {
      asked = since;
      return const [];
    });
    expect(asked, t0.add(const Duration(hours: 1)).subtract(const Duration(days: 1)));
  });

  test('نفس العملية لو وصلت رسالة وإشعار من التطبيق تتسجل مرة واحدة، وآخر قراءة بتتعد', () async {
    final state = AppState(repo);
    await state.init();
    final notif = [
      // إشعار تطبيق البنك لنفس عملية كارفور، بعد الرسالة بدقيقتين.
      RawSms('CIB Mobile', 'CIB - Your credit card ending with 4321 was charged for EGP 250.00 at CARREFOUR', t0.add(const Duration(minutes: 2))),
      // نفس المبلغ بس بعد ساعة: عملية تانية.
      RawSms('CIB Mobile', 'CIB - Your credit card ending with 4321 was charged for EGP 250.00 at CARREFOUR', t0.add(const Duration(hours: 5))),
    ];
    expect(await state.importSms((_) async => [...inbox, ...notif], now: DateTime(2026, 12, 2)), 3);
    expect(state.lastScan!.read, 6);
    expect(state.lastScan!.recognized, 4);
    expect(state.lastScan!.added, 3);
    expect((await repo.getPendingImports()).where((p) => p.amount == 250000).length, 2);
  });

  testWidgets('شاشة الرسايل تعرض العمليات، والتأكيد يفتح الحركة متعبية ويسجلها', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppState state;
    late int card;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      card = await repo.addAccount('CIB Visa', 'card', cardLast4: '4321');
      state = AppState(repo);
      await state.init();
      await state.importSms((_) async => inbox);
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: SmsImportsScreen())),
    ));
    await settleWithDb(tester);
    expect(find.text('CARREFOUR'), findsOneWidget);
    expect(find.text('UBER'), findsOneWidget);
    expect(find.textContaining('مش متاحة'), findsNothing);

    await tester.tap(find.text('CARREFOUR'));
    await settleWithDb(tester);
    expect(find.text('تأكيد عملية من رسالة'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'المبلغ'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
    await tester.tap(find.byType(ChoiceChip).first);
    await tester.pump();
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await settleWithDb(tester);
    expect(state.balanceOf(card), -250000);
    expect(state.pendingImports, 1);
  });
}
