import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../widgets/motion.dart';
import '../widgets/wallpaper.dart';
import '../widgets/period_header.dart';
import '../../l10n/l10n.dart';
import 'home_shell.dart';

Color budgetColor(BuildContext context, BudgetStatus b) {
  final t = LookTheme.of(context);
  return b.isOver ? t.negative : (b.isNear ? t.warning : t.positive);
}

enum _Status { all, under, near, over }

/// الميزانيات الشهرية: حد أقصى لفئة مصروف أو لبند أو أكثر منها، مع شريط تقدم وتنبيه عند 80% و 100%.
class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  _Status _status = _Status.all;

  static _Status _of(BudgetStatus b) => b.isOver ? _Status.over : (b.isNear ? _Status.near : _Status.under);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final shown = s.budgets.where((b) => _status == _Status.all || _of(b) == _status).toList();
    int count(_Status st) => st == _Status.all ? s.budgets.length : s.budgets.where((b) => _of(b) == st).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('الميزانيات')),
        actions: [
          TextButton.icon(
            onPressed: () => showBudgetForm(context),
            icon: const Icon(Icons.add),
            label: Text(tr('ميزانية جديدة')),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const PeriodHeader(),
          if (s.budgets.isEmpty)
            Padding(
              padding: EdgeInsets.all(32),
              child: Text(tr('حدد ميزانية شهرية لأي فئة مصروف أو لبنود منها، وهننبهك لما تقرب من الحد.'), textAlign: TextAlign.center),
            )
          else ...[
            _GaugeCard(s),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                children: [
                  for (final (st, label) in [
                    (_Status.all, tr('الكل')),
                    (_Status.under, tr('تحت الحد')),
                    (_Status.near, tr('قرّب')),
                    (_Status.over, tr('عدّى')),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text('$label (${count(st)})'),
                        selected: _status == st,
                        onSelected: (_) => setState(() => _status = st),
                      ),
                    ),
                ],
              ),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(tr('مفيش ميزانيات هنا'), textAlign: TextAlign.center),
              ),
            for (final (i, b) in shown.indexed) Rise(key: ValueKey(b.id), index: i, child: _BudgetCard(b)),
          ],
          if (s.budgetSuggestions.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
              child: Text(tr('ميزانيات مقترحة من صرفك'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            for (final b in s.budgetSuggestions) _SuggestionCard(b),
          ],
        ],
      ),
    );
  }
}

/// المتبقي من كل الميزانيات في عداد نص دايرة.
class _GaugeCard extends StatelessWidget {
  const _GaugeCard(this.s);
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final t = LookTheme.of(context);
    final text = Theme.of(context).textTheme;
    final limit = s.budgets.fold(0, (a, b) => a + b.limit);
    final spent = s.budgets.fold(0, (a, b) => a + b.spent);
    final left = limit - spent;
    final ratio = limit == 0 ? 0.0 : spent / limit;
    final now = DateTime.now();
    final end = s.period.end;
    final days = s.period.contains(now)
        ? DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays + 1
        : null;
    Widget stat(String label, Widget value) => Expanded(
          child: Column(children: [
            Text(label, style: text.labelMedium, textAlign: TextAlign.center),
            const SizedBox(height: 2),
            value,
          ]),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          children: [
            HalfGauge(
              ratio: ratio,
              color: left < 0 ? t.negative : (ratio >= 0.8 ? t.warning : t.accent),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(42, 0, 42, 0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(left < 0 ? tr('عدّيت بـ') : tr('المتبقي'), style: text.labelMedium),
                    MoneyText(left.abs(), size: 26, color: left < 0 ? t.negative : null),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                stat(tr('إجمالي الميزانيات'), MoneyText(limit)),
                stat(tr('المصروف منها'), MoneyText(spent)),
                if (days != null)
                  stat(tr('باقي على نهاية الشهر'),
                      Text(tr('{0} يوم', [days]), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard(this.b);
  final BudgetStatus b;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final color = budgetColor(context, b);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showBudgetForm(context, existing: b),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconBadge(icon: iconFor(b.icon), color: Color(b.color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration:
                              BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            b.isOver
                                ? tr('عدّى الحد')
                                : tr('متبقي {0}', [s.fmt(b.remaining)]),
                            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    GrowBar(ratio: b.ratio, color: color, height: 9),
                    const SizedBox(height: 6),
                    Text(
                      b.isOver
                          ? tr('تجاوزت الميزانية بـ {0}', [s.fmt(-b.remaining)])
                          : tr('صرفت {0} من {1}', [s.fmt(b.spent), s.fmt(b.limit)]),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: b.isOver ? color : null),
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

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard(this.b);
  final BudgetSuggestion b;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        child: Column(
          children: [
            Row(
              children: [
                IconBadge(icon: iconFor(b.category.icon), color: Color(b.category.color)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.category.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(tr('حوالي {0} في الشهر، حسب متوسط صرفك', [s.fmt(b.amount)]),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => s.run((r) => r.dismissSuggestion(b.key)),
                  child: Text(tr('لأ شكراً')),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
                  onPressed: () => s.run((r) => r.setBudget(b.category.id, b.amount)),
                  child: Text(tr('اعملها ميزانية')),
                ),
              ],
            ),
          ],
        ),
      ),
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
        onTap: () => HomeShellState.open(context, HomeShellState.budgets),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(tr('الميزانيات'), style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Icon(Icons.chevron_right),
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
                                  style: TextStyle(color: budgetColor(context, b), fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            GrowBar(ratio: b.ratio, color: budgetColor(context, b)),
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

  /// البنود المختارة. فاضية = الفئة كلها.
  late final Set<int> _itemIds = {...?widget.existing?.itemIds};

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = Money.parse(_amount.text);
    if (_categoryId == null || amount == null || amount == 0) return;
    final cat = _categoryId!;
    final items = _itemIds.toList();
    final id = widget.existing?.id;
    await context.read<AppState>().run((r) => r.setBudget(cat, amount, itemIds: items, budgetId: id));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    final id = widget.existing!.id;
    await context.read<AppState>().run((r) => r.removeBudget(id));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cats = s.categoriesOf('expense');
    final cat = cats.where((c) => c.id == _categoryId).firstOrNull;
    // البنود المؤرشفة اللي لسه في الميزانية بتفضل ظاهرة عشان تقدر تشيلها.
    final archived = [
      if (widget.existing != null && cat != null)
        for (var i = 0; i < widget.existing!.itemIds.length; i++)
          if (!cat.items.any((it) => it.id == widget.existing!.itemIds[i]))
            (id: widget.existing!.itemIds[i], name: widget.existing!.itemNames[i]),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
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
                      onSelected: (_) => setState(() {
                        if (_categoryId != c.id) _itemIds.clear();
                        _categoryId = c.id;
                      }),
                    ),
                ],
              )
            else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconBadge(icon: iconFor(widget.existing!.icon), color: Color(widget.existing!.color)),
                title: Text(widget.existing!.categoryName),
              ),
            if (cat != null && (cat.items.isNotEmpty || archived.isNotEmpty)) ...[
              const SizedBox(height: 16),
              Text(tr('الميزانية على'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                tr('اختار بند أو أكثر عشان الميزانية تحسب مصروفهم مع بعض بس، أو سيبها على الفئة كلها.'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(tr('الفئة كلها')),
                    selected: _itemIds.isEmpty,
                    onSelected: (_) => setState(_itemIds.clear),
                  ),
                  for (final it in cat.items)
                    FilterChip(
                      avatar: it.icon == null ? null : Icon(iconFor(it.icon!), size: 18, color: Color(it.color ?? cat.color)),
                      label: Text(it.name),
                      selected: _itemIds.contains(it.id),
                      onSelected: (on) => setState(() => on ? _itemIds.add(it.id) : _itemIds.remove(it.id)),
                    ),
                  for (final it in archived)
                    FilterChip(
                      label: Text(it.name),
                      selected: _itemIds.contains(it.id),
                      onSelected: (on) => setState(() => on ? _itemIds.add(it.id) : _itemIds.remove(it.id)),
                    ),
                ],
              ),
            ],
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
      ),
    );
  }
}

/// رسالة تنبيه بعد تسجيل مصروف لو أي ميزانية بيدخل فيها (الفئة أو البند) قربت أو اتجاوزت. ترجع null لو مفيش تنبيه.
String? budgetAlertFor(AppState s, int? categoryId, [int? itemId]) {
  final msgs = [
    for (final b in s.budgets.where((b) => b.covers(categoryId, itemId)))
      if (b.isOver)
        tr('تنبيه: تجاوزت ميزانية {0} بـ {1}', [b.name, s.fmt(-b.remaining)])
      else if (b.isNear)
        tr('تنبيه: استهلكت {0}% من ميزانية {1}', [(b.ratio * 100).round(), b.name]),
  ];
  return msgs.isEmpty ? null : msgs.join('\n');
}
