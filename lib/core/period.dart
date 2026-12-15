/// حساب "الشهر المالي" للمستخدم.
///
/// المستخدم يختار يوم بداية الشهر المالي (1 إلى 31). نهاية الشهر تكون
/// تلقائياً اليوم السابق لبداية الشهر التالي، فلا توجد فجوات أو تداخل.
/// إذا كان يوم البداية أكبر من عدد أيام الشهر (مثل 31 في فبراير) يُستخدم آخر يوم فيه.
class FinancialPeriod {
  final DateTime start; // شامل
  final DateTime end; // شامل
  const FinancialPeriod(this.start, this.end);

  bool contains(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  static int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

  static DateTime _startIn(int year, int month, int startDay) {
    final normalized = DateTime(year, month, 1);
    final d = startDay.clamp(1, _daysIn(normalized.year, normalized.month));
    return DateTime(normalized.year, normalized.month, d);
  }

  /// الفترة المالية التي يقع فيها [date].
  static FinancialPeriod forDate(DateTime date, int startDay) {
    final day = DateTime(date.year, date.month, date.day);
    var start = _startIn(day.year, day.month, startDay);
    if (day.isBefore(start)) {
      start = _startIn(day.year, day.month - 1, startDay);
    }
    final nextStart = _startIn(start.year, start.month + 1, startDay);
    final end = nextStart.subtract(const Duration(days: 1));
    return FinancialPeriod(start, DateTime(end.year, end.month, end.day));
  }

  FinancialPeriod previous(int startDay) =>
      forDate(start.subtract(const Duration(days: 1)), startDay);

  FinancialPeriod next(int startDay) =>
      forDate(end.add(const Duration(days: 1)), startDay);
}

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}
