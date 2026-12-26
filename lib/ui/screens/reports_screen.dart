import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../core/period.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../../l10n/l10n.dart';

/// التقارير: تحليل المصروفات والدخل حسب الفئة لكل حساب أو لكل الحسابات، ومقارنة الدخل والمصروف
/// لحد 6 شهور مالية حوالين الشهر المختار، والمتوسطات.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<MonthTotals>? _months;
  List<CategoryTotal>? _cats;

  /// الحساب اللي التقرير عنه (null = كل الحسابات)، ونوع التحليل: 'expense' أو 'income'.
  int? _accountId;
  String _type = 'expense';

  /// مدة التحليل: null = الشهر المختار في التطبيق، وإلا شهر تاني أو كذا شهر أو من تاريخ لتاريخ.
  FinancialPeriod? _range;
  _RangeKind _rangeKind = _RangeKind.month;

  /// آخر طلب اتحمّل، عشان نحمّل تاني بس لما الفترة أو الحساب أو النوع يتغير، أو البيانات تتحدث.
  String? _loadedKey;

  String _key(AppState s) => '${s.period.start}|${_range?.start}|${_range?.end}|$_accountId|$_type|${identityHashCode(s.summary)}';

  Future<void> _load(AppState s) async {
    final key = _key(s);
    _loadedKey = key;
    final startDay = s.settings.monthStartDay;
    final selected = s.period;
    final latest = FinancialPeriod.forDate(DateTime.now(), startDay);
    final periods = FinancialPeriod.reportWindow(startDay, selected, latest);
    final m = await s.repo.monthlyTotals(periods, accountId: _accountId);
    final c = await s.repo.categoryTotals(_range ?? selected, _type, accountId: _accountId);
    if (mounted && _loadedKey == key) {
      setState(() {
        _months = m;
        _cats = c;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    // حساب اتأرشف أو اتمسح: نرجع لكل الحسابات.
    if (_accountId != null && !s.accounts.any((a) => a.id == _accountId)) _accountId = null;
    if (_loadedKey != _key(s)) _load(s);
    final months = _months;
    final cats = _cats;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('التقارير'))),
      body: months == null || cats == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _accountPicker(s),
                const SizedBox(height: 12),
                _analysis(s, cats, theme),
                const SizedBox(height: 12),
                _averages(s, months),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('الدخل والمصروف شهريًا'),
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        Row(children: [
                          _Legend(tr('الدخل'), LookTheme.of(context).positive),
                          SizedBox(width: 16),
                          _Legend(tr('المصروف'), LookTheme.of(context).negative),
                        ]),
                        const SizedBox(height: 16),
                        SizedBox(height: 220, child: _chart(months, theme)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      for (final m in months.reversed)
                        ListTile(
                          selected: m.period == s.period,
                          title: Text(DateFormat('MMMM yyyy', lc).format(m.period.nameMonth)),
                          subtitle: Text(tr('دخل {0} • مصروف {1}', [s.fmt(m.income), s.fmt(m.expense)])),
                          trailing: Text(
                            s.fmt(m.income - m.expense),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: m.income >= m.expense ? LookTheme.of(context).positive : LookTheme.of(context).negative,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// اختيار الحساب: "كل الحسابات" وبعدها كل حساب بأيقونته ولونه.
  Widget _accountPicker(AppState s) {
    Widget chip(String label, IconData icon, Color color, int? id) {
      final selected = _accountId == id;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          avatar: Icon(icon, size: 18, color: selected ? Colors.white : color),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: color,
          labelStyle: TextStyle(color: selected ? Colors.white : null, fontWeight: FontWeight.w600),
          onSelected: (_) => setState(() => _accountId = id),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(tr('كل الحسابات'), Icons.account_balance_wallet_outlined, Theme.of(context).colorScheme.primary, null),
          for (final a in s.accounts) chip(a.name, iconFor(a.icon), Color(a.color), a.id),
        ],
      ),
    );
  }

  /// تحليل المصروفات أو الدخل حسب الفئة للحساب المختار في الشهر المختار: دونات بالنسب وقائمة بالمبالغ.
  Widget _analysis(AppState s, List<CategoryTotal> cats, ThemeData theme) {
    final isExpense = _type == 'expense';
    final total = cats.fold(0, (a, c) => a + c.total);
    // أعلى 5 فئات، والباقي يتجمع في "الفئات الأخرى" عشان الدونات تفضل مقروءة.
    final slices = <_Slice>[
      for (final c in cats.take(cats.length > 6 ? 5 : 6))
        _Slice(c.name.isEmpty ? tr('بدون فئة') : c.name, Color(c.color), c.total),
      if (cats.length > 6)
        _Slice(tr('الفئات الأخرى'), theme.colorScheme.outline, cats.skip(5).fold(0, (a, c) => a + c.total),
            ),
    ];
    String pct(int v, {int digits = 0}) =>
        '\u2066${NumberFormat.decimalPercentPattern(locale: lc, decimalDigits: digits).format(total == 0 ? 0 : v / total)}\u2069';
    final amountColor = isExpense ? LookTheme.of(context).negative : LookTheme.of(context).positive;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'expense', label: Text(tr('المصروفات')), icon: const Icon(Icons.north_east)),
                ButtonSegment(value: 'income', label: Text(tr('الدخل')), icon: const Icon(Icons.south_west)),
              ],
              showSelectedIcon: false,
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isExpense ? tr('تحليل المصروفات') : tr('تحليل الدخل'),
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      _rangeButton(s, theme),
                    ],
                  ),
                ),
                Text(s.fmt(total), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: amountColor)),
              ],
            ),
            if (slices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  isExpense ? tr('مفيش مصروفات مسجلة في المدة دي') : tr('مفيش دخل مسجل في المدة دي'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 48,
                    sectionsSpace: 2,
                    startDegreeOffset: -90,
                    sections: [
                      for (final sl in slices)
                        PieChartSectionData(
                          value: sl.total.toDouble(),
                          color: sl.color,
                          radius: 48,
                          title: total == 0 || sl.total / total < 0.05 ? '' : pct(sl.total),
                          titleStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            shadows: [Shadow(color: Colors.black38, blurRadius: 2)],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final sl in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(color: sl.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: sl.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            TextSpan(
                              text: '  ${pct(sl.total, digits: 1)}',
                              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ]),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(s.fmt(sl.total), style: TextStyle(fontWeight: FontWeight.w700, color: amountColor)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// اسم مدة التحليل الحالية: "ديسمبر 2026"، أو "أكتوبر 2026 – ديسمبر 2026"، أو "1 ديس 2026 – 15 ديس 2026".
  String _rangeLabel(AppState s) {
    final r = _range ?? s.period;
    final month = DateFormat('MMMM yyyy', lc);
    switch (_rangeKind) {
      case _RangeKind.month:
        return month.format(r.nameMonth);
      case _RangeKind.months:
        final from = FinancialPeriod.forDate(r.start, s.settings.monthStartDay).nameMonth;
        return '\u2067${month.format(from)} – ${month.format(r.nameMonth)}\u2069';
      case _RangeKind.dates:
        final d = DateFormat('d MMM yyyy', lc);
        return '\u2067${d.format(r.start)} – ${d.format(r.end)}\u2069';
    }
  }

  /// زرار المدة تحت عنوان التحليل: يفتح قائمة (شهر واحد، أكتر من شهر، بين تاريخين).
  Widget _rangeButton(AppState s, ThemeData theme) => PopupMenuButton<_RangeKind>(
        key: const Key('report-range'),
        tooltip: tr('اختار المدة'),
        onSelected: (k) => _pickRange(s, k),
        itemBuilder: (_) => [
          PopupMenuItem(value: _RangeKind.month, child: Text(tr('شهر واحد'))),
          PopupMenuItem(value: _RangeKind.months, child: Text(tr('أكتر من شهر'))),
          PopupMenuItem(value: _RangeKind.dates, child: Text(tr('من تاريخ لتاريخ'))),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.date_range, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(_rangeLabel(s),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
            ),
            Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.primary),
          ]),
        ),
      );

  Future<void> _pickRange(AppState s, _RangeKind kind) async {
    final periods = s.availablePeriods.reversed.toList(); // الأحدث الأول
    final current = _range ?? s.period;
    FinancialPeriod? picked;
    switch (kind) {
      case _RangeKind.month:
        picked = await showDialog<FinancialPeriod>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(tr('اختار الشهر')),
            children: [
              for (final p in periods)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, p),
                  child: Text(DateFormat('MMMM yyyy', lc).format(p.nameMonth),
                      style: TextStyle(fontWeight: p == current ? FontWeight.w800 : null)),
                ),
            ],
          ),
        );
      case _RangeKind.months:
        picked = await showDialog<FinancialPeriod>(
          context: context,
          builder: (_) => _MonthsRangeDialog(periods: periods.reversed.toList(), selected: s.period),
        );
      case _RangeKind.dates:
        final r = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime.now().add(const Duration(days: 366)),
          initialDateRange: DateTimeRange(start: current.start, end: current.end),
          helpText: tr('من تاريخ لتاريخ'),
        );
        if (r != null) picked = FinancialPeriod(r.start, DateTime(r.end.year, r.end.month, r.end.day));
    }
    if (picked == null || !mounted) return;
    setState(() {
      _rangeKind = kind;
      // الشهر المختار في التطبيق نفسه: نرجع نمشي معاه لو اتغير من الشاشة الرئيسية.
      _range = kind == _RangeKind.month && picked == s.period ? null : picked;
    });
  }

  Widget _averages(AppState s, List<MonthTotals> months) {
    final active = months.where((m) => m.income > 0 || m.expense > 0).toList();
    final n = active.isEmpty ? 1 : active.length;
    final avgIn = active.fold(0, (a, m) => a + m.income) ~/ n;
    final avgOut = active.fold(0, (a, m) => a + m.expense) ~/ n;
    final rate = avgIn == 0 ? 0 : ((avgIn - avgOut) * 100 / avgIn).round();
    Widget tile(String label, String value, Color color, IconData icon) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge(icon: icon, color: color, size: 32),
                  const SizedBox(height: 8),
                  Text(label, style: Theme.of(context).textTheme.labelSmall),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                  ),
                ],
              ),
            ),
          ),
        );
    return Row(children: [
      tile(tr('متوسط الدخل'), s.fmt(avgIn), LookTheme.of(context).positive, Icons.south_west),
      tile(tr('متوسط المصروف'), s.fmt(avgOut), LookTheme.of(context).negative, Icons.north_east),
      tile(tr('نسبة التوفير'), '\u2066$rate%\u2069', LookTheme.of(context).amount(rate, Theme.of(context).colorScheme.primary)!, Icons.savings_outlined),
    ]);
  }

  Widget _chart(List<MonthTotals> months, ThemeData theme) {
    final maxV = months.fold<int>(0, (a, m) => [a, m.income, m.expense].reduce((x, y) => x > y ? x : y));
    final top = maxV == 0 ? 1.0 : Money.fromMinor(maxV) * 1.15;
    return BarChart(
      BarChartData(
        maxY: top,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: top / 4,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(DateFormat('MMM', lc).format(months[months.length - 1 - v.toInt()].period.nameMonth),
                    style: theme.textTheme.labelSmall),
              ),
            ),
          ),
        ),
        barGroups: [
          // الأحدث على اليسار حتى يُقرأ الزمن من اليمين لليسار مثل باقي الواجهة العربية.
          for (var i = months.length - 1; i >= 0; i--)
            BarChartGroupData(x: months.length - 1 - i, barsSpace: 4, barRods: [
              BarChartRodData(
                toY: Money.fromMinor(months[i].income),
                color: LookTheme.of(context).positive,
                width: 10,
                borderRadius: BorderRadius.circular(4),
              ),
              BarChartRodData(
                toY: Money.fromMinor(months[i].expense),
                color: LookTheme.of(context).negative,
                width: 10,
                borderRadius: BorderRadius.circular(4),
              ),
            ]),
        ],
      ),
    );
  }
}

enum _RangeKind { month, months, dates }

/// اختيار كذا شهر مالي ورا بعض: من شهر لحد شهر.
class _MonthsRangeDialog extends StatefulWidget {
  const _MonthsRangeDialog({required this.periods, required this.selected});

  /// كل الشهور المتاحة من الأقدم للأحدث.
  final List<FinancialPeriod> periods;
  final FinancialPeriod selected;

  @override
  State<_MonthsRangeDialog> createState() => _MonthsRangeDialogState();
}

class _MonthsRangeDialogState extends State<_MonthsRangeDialog> {
  late int _from;
  late int _to;

  @override
  void initState() {
    super.initState();
    final i = widget.periods.indexOf(widget.selected);
    _to = i < 0 ? widget.periods.length - 1 : i;
    _from = (_to - 2).clamp(0, _to); // افتراضياً آخر 3 شهور
  }

  Widget _dropdown(String label, int value, ValueChanged<int> onChanged) => DropdownButtonFormField<int>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (var i = 0; i < widget.periods.length; i++)
            DropdownMenuItem(value: i, child: Text(DateFormat('MMMM yyyy', lc).format(widget.periods[i].nameMonth))),
        ],
        onChanged: (v) => onChanged(v!),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('أكتر من شهر')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _dropdown(tr('من شهر'), _from, (v) => setState(() {
                _from = v;
                if (_to < v) _to = v;
              })),
          const SizedBox(height: 12),
          _dropdown(tr('لحد شهر'), _to, (v) => setState(() {
                _to = v;
                if (_from > v) _from = v;
              })),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(
                context, FinancialPeriod(widget.periods[_from].start, widget.periods[_to].end)),
            child: Text(tr('عرض')),
          ),
        ],
      );
}

class _Slice {
  const _Slice(this.name, this.color, this.total);
  final String name;
  final Color color;
  final int total;
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label),
      ]);
}
