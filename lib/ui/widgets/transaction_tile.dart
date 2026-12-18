import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'icon_picker.dart';
import 'icons.dart';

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
    final amountColor = sign > 0 ? AppColors.income : (sign < 0 ? scheme.error : scheme.primary);
    final prefix = sign > 0 ? '+ ' : (sign < 0 ? '- ' : '');

    final color = isTransfer ? scheme.primary : Color(t.itemColor ?? t.categoryColor ?? 0xFF757575);
    final icon = switch (t.type) {
      TxType.saving => Icons.savings_outlined,
      TxType.transfer => Icons.swap_horiz,
      _ => iconFor(t.itemIcon ?? t.categoryIcon),
    };
    final title = switch (t.type) {
      TxType.saving => 'إيداع ادخار',
      TxType.transfer when t.accountId == null => 'سداد من مصدر خارجي',
      TxType.transfer => accountId == null
          ? 'تحويل'
          : (accountId == t.toAccountId ? 'تحويل وارد' : 'تحويل صادر'),
      _ => t.itemName ?? t.categoryName ?? '—',
    };
    final subtitle = [
      if (isTransfer) '${t.accountId == null ? 'مصدر خارجي' : (t.accountName ?? '؟')} ← ${t.toAccountName ?? '؟'}',
      if (!isTransfer && t.itemName != null && t.categoryName != null) t.categoryName!,
      if (!isTransfer && accountId == null && t.accountName != null) t.accountName!,
      if (showDate) DateFormat('d MMM yyyy', 'ar').format(t.date),
      if (t.note != null) t.note!,
    ].join(' • ');

    return ListTile(
      leading: IconBadge(icon: icon, color: color),
      title: Text(title),
      subtitle: subtitle.isEmpty ? null : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$prefix${s.fmt(t.amount)}', style: TextStyle(fontWeight: FontWeight.bold, color: amountColor)),
          if (runningBalance != null)
            Text(s.fmt(runningBalance!), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      onTap: onTap,
      onLongPress: onDelete,
    );
  }
}
