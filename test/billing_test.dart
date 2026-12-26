import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/billing/billing.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/main.dart';
import 'package:wallit/state/app_state.dart';
import 'package:wallit/ui/screens/paywall_screen.dart';

/// متجر وهمي: يبدأ بدون اشتراك، والشراء يفعّل تجربة مجانية.
class FakeStore extends Billing {
  bool premium = false;
  bool trial = false;
  @override
  bool get isPremium => premium;
  @override
  bool get inTrial => trial;
  @override
  Future<void> init() async {}
  @override
  Future<List<Plan>> plans() async => const [
        Plan(id: 'annual', title: 'سنوي', priceString: '600 ج.م', annual: true, trialDays: 7),
        Plan(id: 'monthly', title: 'شهري', priceString: '70 ج.م', annual: false, trialDays: 7),
      ];
  @override
  Future<PurchaseOutcome> purchase(Plan plan) async {
    premium = true;
    trial = true;
    notifyListeners();
    return PurchaseOutcome.success;
  }

  @override
  Future<bool> restore() async => premium;
}

void main() {
  sqfliteFfiInit();

  test('تحويل مدة المتجر لأيام', () {
    expect(isoPeriodDays('P1W'), 7);
    expect(isoPeriodDays('P7D'), 7);
    expect(isoPeriodDays('P1M'), 30);
    expect(isoPeriodDays('P1Y'), 365);
    expect(isoPeriodDays('garbage'), isNull);
    expect(isoPeriodDays(null), isNull);
  });

  test('بدون اشتراك: العرض مسموح والتعديل ممنوع ويفتح شاشة الاشتراك', () async {
    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    final store = FakeStore();
    var asked = 0;
    final s = AppState(FinanceRepository(db), billing: store)..onPremiumRequired = () => asked++;
    await s.init();
    expect(s.readOnly, isTrue);
    expect(s.accounts, isNotEmpty, reason: 'البيانات تظهر عادي');

    final food = s.categoriesOf('expense').first;
    await expectLater(
      s.run((r) => r.addTransaction(type: TxType.expense, amount: 1000, date: DateTime.now(), accountId: 1, categoryId: food.id)),
      throwsA(isA<PremiumRequired>()),
    );
    expect(asked, 1);
    expect(await s.repo.searchTransactions(const TxFilter(type: TxType.expense)), isEmpty);

    await store.purchase((await store.plans()).first);
    expect(s.readOnly, isFalse);
    await s.run((r) => r.addTransaction(type: TxType.expense, amount: 1000, date: DateTime.now(), accountId: 1, categoryId: food.id));
    expect(s.transactions.length, 1);
    await db.close();
  });

  testWidgets('شاشة الاشتراك تظهر للمستخدم الجديد وتعرض التجربة وتفعّل الاشتراك', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = FakeStore();
    late AppState state;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      state = AppState(FinanceRepository(db), billing: store);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();

    // تظهر تلقائياً عند الفتح
    expect(find.text('Walletak Premium'), findsOneWidget);
    expect(find.text('ابدأ 7 أيام مجاناً'), findsOneWidget);
    expect(find.textContaining('ثم 600 ج.م سنوياً'), findsOneWidget);

    // يقفلها ويتصفح في وضع العرض فقط
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.textContaining('وضع العرض فقط'), findsOneWidget);

    // زر الإضافة يفتح شاشة الاشتراك بدل النموذج
    state.onPremiumRequired = () => openPaywallFor(tester);
    await tester.tap(find.byTooltip('حركة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('ابدأ 7 أيام مجاناً'), findsOneWidget);

    await tester.tap(find.text('ابدأ 7 أيام مجاناً'));
    await tester.pumpAndSettle();
    expect(state.readOnly, isFalse);
    expect(find.textContaining('وضع العرض فقط'), findsNothing);
  });
}

void openPaywallFor(WidgetTester tester) => openPaywall(appNavigatorKey.currentContext!);
