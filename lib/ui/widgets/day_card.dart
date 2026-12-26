import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/look.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

/// يقسّم الحركات (المرتبة الأحدث أولاً) إلى مجموعات، مجموعة لكل يوم.
List<List<TransactionRecord>> groupByDay(List<TransactionRecord> txs) {
  final groups = <List<TransactionRecord>>[];
  DateTime? current;
  for (final t in txs) {
    final d = DateTime(t.date.year, t.date.month, t.date.day);
    if (current == null || d != current) {
      groups.add([]);
      current = d;
    }
    groups.last.add(t);
  }
  return groups;
}

/// حركات يوم: رأس وتحته يا كارت واحد فيه حركات اليوم، يا كارت لكل حركة، حسب اختيار المستخدم.
class DayCard extends StatelessWidget {
  const DayCard({super.key, required this.date, this.accountId, required this.txs, required this.children});
  final DateTime date;
  final int? accountId;
  final List<TransactionRecord> txs;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final header = DayHeader(date: date, accountId: accountId, txs: txs);
    if (LookTheme.of(context).look.tx == LookTx.each) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            for (final c in children)
              Card(margin: const EdgeInsets.only(bottom: 8), clipBehavior: Clip.antiAlias, child: c),
          ],
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(color: scheme.onSurface.withValues(alpha: 0.06), child: header),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 16, endIndent: 16, color: scheme.outlineVariant.withValues(alpha: 0.5)),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// رأس اليوم على سطرين: اسمه وتحته تاريخه، وقصادهم إجمالي الوارد وتحته الصادر.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, required this.date, this.accountId, required this.txs});
  final DateTime date;

  /// لو موجود، الإجمالي من منظور الحساب ده (التحويل الوارد يتحسب داخل).
  /// ولو null (صفحة الحركات العامة) الدخل داخل والمصروف والادخار خارج، والتحويل مش محسوب.
  final int? accountId;
  final List<TransactionRecord> txs;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    var dayIn = 0, dayOut = 0;
    for (final t in txs) {
      final e = accountId != null
          ? t.effectOn(accountId!)
          : switch (t.type) {
              TxType.income => t.amount,
              TxType.expense || TxType.saving => -t.amount,
              TxType.transfer => 0,
            };
      if (e > 0) dayIn += e;
      if (e < 0) dayOut -= e;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;
    final weekday = DateFormat('EEEE', lc).format(date);
    final label = switch (diff) {
      0 => tr('اليوم • {0}', [weekday]),
      1 => tr('أمس • {0}', [weekday]),
      _ => weekday,
    };
    final dateText = DateFormat(date.year == now.year ? 'd MMMM' : 'd MMMM yyyy', lc).format(date);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  dateText,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (dayIn > 0)
                Text(
                  s.fmt(dayIn, sign: '+'),
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: LookTheme.of(context).positive, fontWeight: FontWeight.bold),
                ),
              if (dayOut > 0)
                Text(
                  s.fmt(-dayOut),
                  style: theme.textTheme.labelMedium?.copyWith(color: scheme.error, fontWeight: FontWeight.bold),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
