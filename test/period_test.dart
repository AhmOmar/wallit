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
}
