import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// مبلغ داخل شارة بيضاء صغيرة، للكروت الملوّنة في الرئيسية:
/// السالب بالأحمر والموجب بالأخضر الغامق، زي باقي الصفحات، فيبان على أي لون كارت.
class AmountBadge extends StatelessWidget {
  const AmountBadge(this.text, this.value, {super.key, this.style});
  final String text;
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final color = value < 0 ? AppColors.negative : (value > 0 ? AppColors.positive : const Color(0xFF374151));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: (style ?? const TextStyle()).copyWith(color: color)),
    );
  }
}
