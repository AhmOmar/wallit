import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import 'icon_picker.dart';
import 'icons.dart';
import '../../l10n/l10n.dart';

/// سطر حركة. عند تمرير [accountId] تُعرض الإشارة واللون من منظور هذا الحساب
/// (مثلاً التحويل الوارد إليه يظهر +)، ويمكن عرض [runningBalance] تحته.
class TransactionTile extends StatelessWidget {
  const TransactionTile(this.t, {super.key, this.onTap, this.onDelete, this.accountId, this.runningBalance, this.showDate = true});
  final TransactionRecord t;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final int? accountId;
  final int? runningBalance;

  /// يُخفى التاريخ عندما تكون الحركة داخل كارت يوم يعرض التاريخ في رأسه.
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final isTransfer = t.type == TxType.transfer;

    // الإشارة: من منظور الحساب إن وُجد، وإلا فالتحويل محايد.
    final int sign;
    if (accountId != null) {
      final e = t.effectOn(accountId!);
      sign = e > 0 ? 1 : (e < 0 ? -1 : 0);
    } else {
      sign = switch (t.type) { TxType.income => 1, TxType.transfer => 0, _ => -1 };
    }
    final amountColor = sign > 0 ? LookTheme.of(context).positive : (sign < 0 ? scheme.error : scheme.primary);
    final prefix = sign > 0 ? '+ ' : (sign < 0 ? '- ' : '');

    final color = isTransfer ? scheme.primary : Color(t.itemColor ?? t.categoryColor ?? 0xFF757575);
    final icon = switch (t.type) {
      TxType.saving => Icons.savings_outlined,
      TxType.transfer => t.isAssetPurchase ? Icons.diamond_outlined : Icons.swap_horiz,
      _ => iconFor(t.itemIcon ?? t.categoryIcon),
    };
    final title = switch (t.type) {
      TxType.saving => tr('إيداع ادخار'),
      TxType.transfer when t.isAssetPurchase => tr('شراء ذهب أو فضة'),
      TxType.transfer when t.accountId == null => tr('سداد من مصدر خارجي'),
      TxType.transfer => accountId == null
          ? tr('تحويل')
          : (accountId == t.toAccountId ? tr('تحويل وارد') : tr('تحويل صادر')),
      _ => t.itemName ?? t.categoryName ?? '—',
    };
    final muted = scheme.onSurfaceVariant;
    final textTheme = Theme.of(context).textTheme;
    final chips = <Widget>[
      if (!isTransfer && t.itemName != null && t.categoryName != null)
        _Chip(icon: Icons.category_outlined, label: t.categoryName!, color: color),
      if ((!isTransfer || t.isAssetPurchase) && accountId == null && t.accountName != null)
        _Chip(icon: Icons.account_balance_wallet_outlined, label: t.accountName!, color: muted),
      if (isTransfer && !t.isAssetPurchase)
        _Chip(
          icon: Icons.swap_horiz,
          label: '${t.accountId == null ? tr('مصدر خارجي') : (t.accountName ?? tr('؟'))} ← ${t.toAccountName ?? tr('؟')}',
          color: muted,
        ),
    ];

    return InkWell(
      onTap: onTap,
      onLongPress: onDelete,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon: icon, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(title, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            s.fmt(t.amount, sign: prefix.trim()),
                            style: TextStyle(fontWeight: FontWeight.bold, color: amountColor),
                          ),
                          if (showDate)
                            Text(
                              DateFormat('d MMMM', lc).format(t.date),
                              style: textTheme.bodySmall?.copyWith(color: muted),
                            ),
                          if (runningBalance != null)
                            Text(s.fmt(runningBalance!), style: textTheme.bodySmall?.copyWith(color: LookTheme.of(context).amount(runningBalance!, muted))),
                        ],
                      ),
                    ],
                  ),
                  if (chips.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                    ),
                  if (t.note != null && t.note!.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        t.note!,
                        style: textTheme.bodySmall?.copyWith(color: muted, fontSize: 13),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شارة صغيرة ملوّنة لمعلومة من معلومات الحركة (الفئة، الحساب، التحويل).
class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}
