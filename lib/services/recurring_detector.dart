import '../data/models.dart';

/// مصروف بيتكرر كل شهر وممكن يتحول فاتورة.
class RecurringSuggestion {
  const RecurringSuggestion({
    required this.key,
    required this.name,
    required this.amount,
    required this.dayOfMonth,
    required this.nextDue,
    required this.occurrences,
    this.categoryId,
    this.itemId,
    this.accountId,
  });

  /// مفتاح ثابت للمجموعة (عشان "مش دلوقتي" يفضل متذكر).
  final String key;
  final String name;
  final int amount;
  final int dayOfMonth;
  final DateTime nextDue;
  final int occurrences;
  final int? categoryId;
  final int? itemId;
  final int? accountId;
}

/// يدوّر في المصروفات على حاجة بتتدفع كل شهر تقريباً بنفس المبلغ ونفس اليوم.
///
/// المجموعة = نفس البند (أو نفس الفئة ونفس الملاحظة لو مفيش بند). بتتقترح لو:
/// - اتدفعت في [minMonths] شهور مختلفة على الأقل من آخر الشهور، منهم الشهر ده أو اللي قبله؛
/// - المبالغ قريبة من بعض (±[amountTolerance] من الوسيط)؛
/// - أيام الدفع في الشهر قريبة (فرق ≤ [dayTolerance] يوم).
/// اللي متغطي بفاتورة نشطة لنفس البند أو الفئة أو اللي المستخدم رفضه مبيتقترحش.
List<RecurringSuggestion> detectRecurring(
  List<TransactionRecord> expenses, {
  required DateTime today,
  List<Bill> bills = const [],
  Set<String> dismissed = const {},
  int minMonths = 3,
  double amountTolerance = 0.15,
  int dayTolerance = 5,
}) {
  String norm(String? s) => (s ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  String keyOf(TransactionRecord t) =>
      t.itemId != null ? 'i${t.itemId}' : 'c${t.categoryId}|${norm(t.note)}';

  final groups = <String, List<TransactionRecord>>{};
  for (final t in expenses) {
    if (t.type != TxType.expense || t.billId != null || t.categoryId == null) continue;
    groups.putIfAbsent(keyOf(t), () => []).add(t);
  }

  final coveredItems = {for (final b in bills) if (b.isActive && b.itemId != null) b.itemId};
  final coveredCats = {for (final b in bills) if (b.isActive && b.itemId == null && b.categoryId != null) b.categoryId};
  final thisMonth = today.year * 12 + today.month;

  final out = <RecurringSuggestion>[];
  groups.forEach((key, list) {
    if (dismissed.contains(key)) return;
    final first = list.first;
    if (first.itemId != null && coveredItems.contains(first.itemId)) return;
    if (coveredCats.contains(first.categoryId)) return;

    // دفعة واحدة لكل شهر (لو أكتر من دفعة في الشهر يبقى مش اشتراك شهري).
    final byMonth = <int, List<TransactionRecord>>{};
    for (final t in list) {
      byMonth.putIfAbsent(t.date.year * 12 + t.date.month, () => []).add(t);
    }
    if (byMonth.values.any((l) => l.length > 1)) return;
    if (byMonth.length < minMonths) return;
    final months = byMonth.keys.toList()..sort();
    if (thisMonth - months.last > 1) return; // وقف من فترة
    // لازم الشهور تبقى ورا بعض تقريباً (مسموح شهر واحد ناقص).
    if (months.last - months.first + 1 > byMonth.length + 1) return;

    final amounts = list.map((t) => t.amount).toList()..sort();
    final median = amounts[amounts.length ~/ 2];
    if (amounts.any((a) => (a - median).abs() > median * amountTolerance)) return;

    final days = list.map((t) => t.date.day).toList()..sort();
    if (days.last - days.first > dayTolerance) return;
    final day = days[days.length ~/ 2];

    final last = list.reduce((a, b) => a.date.isAfter(b.date) ? a : b);
    final next = DateTime(last.date.year, last.date.month + 1, 1);
    final lastDay = DateTime(next.year, next.month + 1, 0).day;
    final accounts = <int, int>{};
    for (final t in list) {
      if (t.accountId != null) accounts[t.accountId!] = (accounts[t.accountId!] ?? 0) + 1;
    }
    final account = accounts.isEmpty ? null : (accounts.entries.toList()..sort((a, b) => b.value - a.value)).first.key;

    out.add(RecurringSuggestion(
      key: key,
      name: (last.note?.trim().isNotEmpty ?? false) ? last.note!.trim() : (last.itemName ?? last.categoryName ?? 'مصروف شهري'),
      amount: median,
      dayOfMonth: day,
      nextDue: DateTime(next.year, next.month, day > lastDay ? lastDay : day),
      occurrences: list.length,
      categoryId: last.categoryId,
      itemId: last.itemId,
      accountId: account,
    ));
  });
  out.sort((a, b) => b.amount.compareTo(a.amount));
  return out;
}
