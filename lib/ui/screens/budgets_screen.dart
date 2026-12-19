import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../widgets/period_header.dart';
import '../../l10n/l10n.dart';

Color budgetColor(BudgetStatus b) =>
    b.isOver ? AppColors.expense : (b.isNear ? const Color(0xFFF59E0B) : AppColors.income);

/// الميزانيات الشهرية: حد أقصى لكل فئة مصروف، مع شريط تقدم وتنبيه عند 80% و 100%.
class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final totalLimit = s.budgets.fold(0, (a, b) => a + b.limit);
    final totalSpent = s.budgets.fold(0, (a, b) => a + b.spent);
    return Scaffold(
      appBar: AppBar(title: Text(tr('الميزانيات'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showBudgetForm(context),
        icon: const Icon(Icons.add),
        label: Text(tr('ميزانية جديدة')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          const PeriodHeader(),
          if (s.budgets.isEmpty)
            Padding(
              padding: EdgeInsets.all(32),
              child: Text(tr('حدد ميزانية شهرية لأي فئة مصروف، وهننبهك لما تقرب من الحد.'), textAlign: TextAlign.center),
            )
          else ...[
            Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _BudgetBar(
                  title: tr('إجمالي الميزانيات'),
                  spent: totalSpent,
                  limit: totalLimit,
                  color: totalSpent > totalLimit ? AppColors.expense : Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            for (final b in s.budgets)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showBudgetForm(context, existing: b),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        IconBadge(icon: iconFor(b.icon), color: Color(b.color)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _BudgetBar(title: b.name, spent: b.spent, limit: b.limit, color: budgetColor(b)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  const _BudgetBar({required this.title, required this.spent, required this.limit, required this.color});
  final String title;
  final int spent;
  final int limit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final ratio = limit == 0 ? 0.0 : spent / limit;
    final left = limit - spent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Text(
              '${(ratio * 100).round()}%',
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.12),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          left >= 0
              ? tr('صرفت {0} من {1} • متبقي {2}', [s.fmt(spent), s.fmt(limit), s.fmt(left)])
              : tr('تجاوزت الميزانية بـ {0}', [s.fmt(-left)]),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: left < 0 ? AppColors.expense : null),
        ),
      ],
    );
  }
}

/// كارت مختصر للرئيسية: أكثر 3 ميزانيات استهلاكاً.
class BudgetsSummaryCard extends StatelessWidget {
  const BudgetsSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.budgets.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetsScreen())),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(tr('الميزانيات'), style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Icon(Icons.chevron_left),
                ],
              ),
              const SizedBox(height: 4),
              for (final b in s.budgets.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      IconBadge(icon: iconFor(b.icon), color: Color(b.color), size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(b.name)),
                                Text(
                                  '${(b.ratio * 100).round()}%',
                                  style: TextStyle(color: budgetColor(b), fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: b.ratio.clamp(0.0, 1.0),
                                minHeight: 6,
                                color: budgetColor(b),
                                backgroundColor: budgetColor(b).withValues(alpha: 0.12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showBudgetForm(BuildContext context, {BudgetStatus? existing}) async {
  if (!context.read<AppState>().ensurePremium()) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _BudgetForm(existing),
  );
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm(this.existing);
  final BudgetStatus? existing;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : Money.fromMinor(widget.existing!.limit).toStringAsFixed(0),
  );
  late int? _categoryId = widget.existing?.categoryId;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = Money.parse(_amount.text);
    if (_categoryId == null || amount == null || amount == 0) return;
    final cat = _categoryId!;
    await context.read<AppState>().run((r) => r.setBudget(cat, amount));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    final cat = _categoryId!;
    await context.read<AppState>().run((r) => r.removeBudget(cat));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final used = s.budgets.map((b) => b.categoryId).toSet();
    final cats = s.categoriesOf('expense').where((c) => c.id == _categoryId || !used.contains(c.id)).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.existing == null ? tr('ميزانية جديدة') : tr('تعديل الميزانية'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          if (widget.existing == null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in cats)
                  ChoiceChip(
                    avatar: Icon(iconFor(c.icon), size: 18, color: Color(c.color)),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
              ],
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconBadge(icon: iconFor(widget.existing!.icon), color: Color(widget.existing!.color)),
              title: Text(widget.existing!.name),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: widget.existing != null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: tr('الحد الشهري'),
              suffixText: Currencies.byCode(s.settings.currencyCode).symbol,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(tr('حفظ'))),
          if (widget.existing != null)
            TextButton.icon(
              onPressed: _remove,
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('حذف الميزانية')),
            ),
        ],
      ),
    );
  }
}

/// رسالة تنبيه بعد تسجيل مصروف لو الفئة قربت أو تجاوزت ميزانيتها. ترجع null لو مفيش تنبيه.
String? budgetAlertFor(AppState s, int? categoryId) {
  final b = s.budgets.where((b) => b.categoryId == categoryId).firstOrNull;
  if (b == null) return null;
  if (b.isOver) return tr('تنبيه: تجاوزت ميزانية {0} بـ {1}', [b.name, s.fmt(-b.remaining)]);
  if (b.isNear) return tr('تنبيه: استهلكت {0}% من ميزانية {1}', [(b.ratio * 100).round(), b.name]);
  return null;
}
