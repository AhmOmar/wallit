import 'package:material_ui/material_ui.dart';

import '../look_theme.dart';

/// المبلغ الأساسي فوق الكروت الملوّنة في الرئيسية والحسابات:
/// السالب بالأحمر والموجب بالأخضر، زي باقي الصفحات.
class AmountText extends StatelessWidget {
  const AmountText(this.text, this.value, {super.key, this.style});
  final String text;
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final color = value == 0 ? Theme.of(context).colorScheme.onSurface : look.amount(value, look.positive);
    return Text(text, style: (style ?? const TextStyle()).copyWith(color: color));
  }
}
