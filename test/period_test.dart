import 'package:flutter_test/flutter_test.dart';
import 'package:wallit/core/money.dart';
import 'package:wallit/core/period.dart';

void main() {
  test('الشهر المالي يبدأ يوم 1', () {
    final p = FinancialPeriod.forDate(DateTime(2026, 2, 15), 1);
    expect(p.start, DateTime(2026, 2, 1));
    expect(p.end, DateTime(2026, 2, 28));
  });

  test('الشهر المالي يبدأ يوم 25 (يوم الراتب)', () {
    final before = FinancialPeriod.forDate(DateTime(2026, 3, 10), 25);
    expect(before.start, DateTime(2026, 2, 25));
    expect(before.end, DateTime(2026, 3, 24));
    final after = FinancialPeriod.forDate(DateTime(2026, 3, 25), 25);
    expect(after.start, DateTime(2026, 3, 25));
    expect(after.end, DateTime(2026, 4, 24));
  });

  test('يوم بداية 31 في فبراير يُستخدم آخر يوم', () {
    final p = FinancialPeriod.forDate(DateTime(2026, 3, 5), 31);
    expect(p.start, DateTime(2026, 2, 28));
    expect(p.end, DateTime(2026, 3, 30));
  });

  test('عبور السنة والتنقل بين الشهور', () {
    final p = FinancialPeriod.forDate(DateTime(2026, 1, 3), 10);
    expect(p.start, DateTime(2025, 12, 10));
    expect(p.end, DateTime(2026, 1, 9));
    expect(p.next(10).start, DateTime(2026, 1, 10));
    expect(p.previous(10).start, DateTime(2025, 11, 10));
  });

  test('تحويل المبالغ والأرقام العربية', () {
    expect(Money.parse('١٢٫٥'), 12500);
    expect(Money.parse('1,250.75'), 1250750);
    expect(Money.parse('abc'), isNull);
    expect(Money.fromMinor(1500), 1.5);
  });

  test('اسم الفترة = شهر نهايتها', () {
    final p = FinancialPeriod.forDate(DateTime(2026, 12, 30), 25);
    expect(p.start, DateTime(2026, 12, 25));
    expect(p.end, DateTime(2027, 1, 24));
    expect(p.nameMonth, DateTime(2027, 1));
    expect(FinancialPeriod.forDate(DateTime(2026, 9, 10), 1).nameMonth, DateTime(2026, 9));
  });

  test('أول فترة في التطبيق هي فترة سبتمبر 2026', () {
    for (final day in [1, 2, 10, 25, 31]) {
      final first = FinancialPeriod.first(day);
      expect(first.nameMonth, DateTime(2026, 9), reason: 'startDay=$day');
      expect(first.previous(day).nameMonth, DateTime(2026, 8));
    }
    final list = FinancialPeriod.range(25, FinancialPeriod.forDate(DateTime(2027, 1, 1), 25));
    expect(list.map((p) => p.nameMonth.month).toList(), [9, 10, 11, 12, 1]);
    expect(list.first.start, DateTime(2026, 8, 25));
    expect(list.last.end, DateTime(2027, 1, 24));
  });

  group('شهور التقارير', () {
    FinancialPeriod m(int y, int mo) => FinancialPeriod.forDate(DateTime(y, mo, 15), 1);
    List<int> months(List<FinancialPeriod> ps) => ps.map((p) => p.nameMonth.month).toList();

    test('لما المختار سبتمبر، بنكمّل بالشهور اللي بعده لحد الشهر الحالي', () {
      final w = FinancialPeriod.reportWindow(1, m(2026, 9), m(2026, 12));
      expect(months(w), [9, 10, 11, 12]);
    });

    test('بتنتهي عند الشهر المختار لو قبله شهور كفاية', () {
      final w = FinancialPeriod.reportWindow(1, m(2027, 5), m(2027, 8));
      expect(w.length, 6);
      expect(w.first, m(2026, 12));
      expect(w.last, m(2027, 5));
    });

    test('شهر مختار في المستقبل بيظهر برضه', () {
      final w = FinancialPeriod.reportWindow(1, m(2027, 1), m(2026, 12));
      expect(months(w), [9, 10, 11, 12, 1]);
    });
  });
}
