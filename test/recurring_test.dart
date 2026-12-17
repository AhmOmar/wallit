import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/data/models.dart';
import 'package:wallit/services/recurring_detector.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FinanceRepository repo;
  late Category cat;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = FinanceRepository(db);
    cat = (await repo.getCategories(type: 'expense')).firstWhere((c) => c.name == 'اتصالات');
  });
  tearDown(() => db.close());

  Future<void> pay(int amount, DateTime d, {int? item, String? note, int? category}) => repo.addTransaction(
      type: TxType.expense, amount: amount, date: d, accountId: 1, categoryId: category ?? cat.id, itemId: item, note: note);

  final today = DateTime(2026, 12, 17);

  test('اشتراك بيتدفع كل شهر نفس اليوم تقريباً يتقترح فاتورة', () async {
    final net = cat.items.firstWhere((i) => i.name == 'إنترنت');
    await pay(450000, DateTime(2026, 9, 3), item: net.id);
    await pay(450000, DateTime(2026, 10, 5), item: net.id);
    await pay(470000, DateTime(2026, 11, 4), item: net.id);
    await pay(450000, DateTime(2026, 12, 2), item: net.id);

    final r = (await repo.recurringSuggestions(today: today)).single;
    expect(r.name, 'إنترنت');
    expect(r.amount, 450000);
    expect(r.itemId, net.id);
    expect(r.accountId, 1);
    expect(r.occurrences, 4);
    expect(r.nextDue.month, 1);
    expect(r.nextDue.year, 2027);

    await repo.billFromSuggestion(r);
    expect(await repo.recurringSuggestions(today: today), isEmpty, reason: 'بقت فاتورة');
    expect((await repo.getBills()).single.name, 'إنترنت');
  });

  test('بالملاحظة لو مفيش بند، و"لأ شكراً" يخفيه', () async {
    for (final m in [9, 10, 11]) {
      await pay(150000, DateTime(2026, m, 20), note: 'Netflix');
    }
    final r = (await repo.recurringSuggestions(today: today)).single;
    expect(r.name, 'Netflix');
    await repo.dismissSuggestion(r.key);
    expect(await repo.recurringSuggestions(today: today), isEmpty);
  });

  test('مبيتقترحش لو المبلغ أو اليوم بيتغير كتير أو المصروف بيتكرر في نفس الشهر أو وقف', () {
    TransactionRecord t(int id, int amount, DateTime d, {String note = 'x'}) => TransactionRecord(
        id: id, type: TxType.expense, amount: amount, date: d, accountId: 1, categoryId: 5, note: note);
    final varying = [t(1, 100, DateTime(2026, 9, 1)), t(2, 300, DateTime(2026, 10, 1)), t(3, 100, DateTime(2026, 11, 1))];
    final scattered = [t(1, 100, DateTime(2026, 9, 1)), t(2, 100, DateTime(2026, 10, 15)), t(3, 100, DateTime(2026, 11, 28))];
    final groceries = [
      for (final m in [9, 10, 11]) ...[t(m, 100, DateTime(2026, m, 2)), t(m + 20, 100, DateTime(2026, m, 4))],
    ];
    final stopped = [for (final m in [5, 6, 7]) t(m, 100, DateTime(2026, m, 1))];
    final two = [t(1, 100, DateTime(2026, 11, 1)), t(2, 100, DateTime(2026, 12, 1))];
    for (final list in [varying, scattered, groceries, stopped, two]) {
      expect(detectRecurring(list, today: today), isEmpty);
    }
  });
}
