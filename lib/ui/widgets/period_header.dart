import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/period.dart';
import '../../state/app_state.dart';
import '../../l10n/l10n.dart';

/// اسم الفترة بشهر نهايتها، مثلاً "يناير 2027".
String periodName(FinancialPeriod p) => DateFormat('MMMM yyyy', lc).format(p.nameMonth);

/// تاريخ الفترة، مثلاً "من 25 ديسمبر 2026 إلى 24 يناير 2027".
String periodRange(FinancialPeriod p) {
  final f = DateFormat('d MMMM yyyy', lc);
  return tr('من {0} إلى {1}', [f.format(p.start), f.format(p.end)]);
}

/// شريط اختيار الشهر المالي: قائمة منسدلة بالفترات + أسهم السابق / التالي.
class PeriodHeader extends StatelessWidget {
  const PeriodHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    // الأحدث فوق.
    final periods = s.availablePeriods.reversed.toList();

    Widget label(FinancialPeriod p, {bool selected = false}) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: selected ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Text(periodName(p), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text(periodRange(p), style: theme.textTheme.bodySmall),
          ],
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: tr('الشهر السابق'),
            icon: const Icon(Icons.chevron_left),
            onPressed: s.canGoPrevious ? s.goToPreviousPeriod : null,
          ),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<FinancialPeriod>(
                key: const Key('period-dropdown'),
                value: periods.contains(s.period) ? s.period : null,
                isExpanded: true,
                itemHeight: null,
                alignment: Alignment.center,
                borderRadius: BorderRadius.circular(16),
                menuMaxHeight: 420,
                selectedItemBuilder: (_) => [
                  for (final p in periods) Center(child: label(p, selected: true)),
                ],
                items: [
                  for (final p in periods)
                    DropdownMenuItem(
                      value: p,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: label(p),
                      ),
                    ),
                ],
                onChanged: (p) {
                  if (p != null && p != s.period) s.goToPeriod(p);
                },
              ),
            ),
          ),
          IconButton(
            tooltip: tr('الشهر التالي'),
            icon: const Icon(Icons.chevron_right),
            onPressed: s.canGoNext ? s.goToNextPeriod : null,
          ),
        ],
      ),
    );
  }
}
