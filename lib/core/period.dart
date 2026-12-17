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

  /// الشهر اللي بتتسمّى بيه الفترة = شهر نهايتها.
  /// مثلاً من 25 ديسمبر 2026 إلى 24 يناير 2027 اسمها "يناير 2027".
  DateTime get nameMonth => DateTime(end.year, end.month);

  /// أول فترة في التطبيق: فترة سبتمبر 2026 (اللي بتنتهي في سبتمبر 2026).
  static final DateTime firstMonth = DateTime(2026, 9);

  /// أول فترة مالية متاحة حسب يوم البداية.
  static FinancialPeriod first(int startDay) => forDate(firstMonth, startDay);

  /// كل الفترات من فترة سبتمبر 2026 لحد [last] (شامل)، من الأقدم للأحدث.
  static List<FinancialPeriod> range(int startDay, FinancialPeriod last) {
    final out = <FinancialPeriod>[];
    var p = first(startDay);
    while (!p.start.isAfter(last.start)) {
      out.add(p);
      p = p.next(startDay);
    }
    return out;
  }

  /// شهور التقارير: لحد [count] فترة فيها [selected]، وتنتهي عنده لو فيه شهور كفاية قبله.
  /// لو الشهور اللي قبله أقل (زي سبتمبر 2026)، بنكمّل بالشهور اللي بعده لحد [latest].
  static List<FinancialPeriod> reportWindow(
    int startDay,
    FinancialPeriod selected,
    FinancialPeriod latest, {
    int count = 6,
  }) {
    final last = selected.start.isAfter(latest.start) ? selected : latest;
    final all = range(startDay, last);
    var idx = all.indexOf(selected);
    if (idx < 0) idx = all.length - 1;
    var end = idx + 1;
    final start = (end - count).clamp(0, all.length);
    if (end - start < count) end = (start + count).clamp(0, all.length);
    return all.sublist(start, end);
  }

  @override
  bool operator ==(Object other) =>
      other is FinancialPeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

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
