import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../core/period.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../../l10n/l10n.dart';

/// التقارير: مقارنة الدخل والمصروف لحد 6 شهور مالية حوالين الشهر المختار، والمتوسطات، وأعلى فئات المصروف.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<MonthTotals>? _months;
  FinancialPeriod? _loadedFor;

  Future<void> _load(AppState s) async {
    final startDay = s.settings.monthStartDay;
    final selected = s.period;
    _loadedFor = selected;
    final latest = FinancialPeriod.forDate(DateTime.now(), startDay);
    final periods = FinancialPeriod.reportWindow(startDay, selected, latest);
    final m = await s.repo.monthlyTotals(periods);
    if (mounted && _loadedFor == selected) setState(() => _months = m);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (_loadedFor != s.period) _load(s);
    final months = _months;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('التقارير'))),
      body: months == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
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
                          _Legend(tr('الدخل'), AppColors.income),
                          SizedBox(width: 16),
                          _Legend(tr('المصروف'), AppColors.expense),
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
                              color: m.income >= m.expense ? AppColors.income : AppColors.expense,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if ((s.summary?.expenseByCategory ?? const []).isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text(tr('أعلى المصروفات في {0}', [DateFormat('MMMM', lc).format(s.period.nameMonth)]),
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        for (final c in s.summary!.expenseByCategory.take(5))
                          ListTile(
                            leading: IconBadge(icon: iconFor(c.icon), color: Color(c.color), size: 36),
                            title: Text(c.name),
                            trailing: Text(s.fmt(c.total), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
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
      tile(tr('متوسط الدخل'), s.fmt(avgIn), AppColors.income, Icons.south_west),
      tile(tr('متوسط المصروف'), s.fmt(avgOut), AppColors.expense, Icons.north_east),
      tile(tr('نسبة التوفير'), '\u2066$rate%\u2069', AppColors.amount(rate, Theme.of(context).colorScheme.primary)!, Icons.savings_outlined),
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
                color: AppColors.income,
                width: 10,
                borderRadius: BorderRadius.circular(4),
              ),
              BarChartRodData(
                toY: Money.fromMinor(months[i].expense),
                color: AppColors.expense,
                width: 10,
                borderRadius: BorderRadius.circular(4),
              ),
            ]),
        ],
      ),
    );
  }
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
