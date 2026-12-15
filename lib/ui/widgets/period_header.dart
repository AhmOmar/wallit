import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';

/// شريط اختيار الشهر المالي (السابق / التالي).
class PeriodHeader extends StatelessWidget {
  const PeriodHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = DateFormat('d MMM yyyy', 'ar');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'الشهر السابق',
            icon: const Icon(Icons.chevron_right),
            onPressed: s.goToPreviousPeriod,
          ),
          Expanded(
            child: Column(
              children: [
                Text('الشهر المالي', style: Theme.of(context).textTheme.labelMedium),
                Text('${f.format(s.period.start)} - ${f.format(s.period.end)}',
                    style: Theme.of(context).textTheme.titleSmall, textAlign: TextAlign.center),
              ],
            ),
          ),
          IconButton(
            tooltip: 'الشهر التالي',
            icon: const Icon(Icons.chevron_left),
            onPressed: s.goToNextPeriod,
          ),
        ],
      ),
    );
  }
}
