import 'package:material_ui/material_ui.dart';

import '../look_theme.dart';

/// مبلغ فوق إطار خفيف شفاف، للكروت الملوّنة في الرئيسية والحسابات:
/// السالب بالأحمر والموجب بالأخضر، زي باقي الصفحات.
class AmountBadge extends StatelessWidget {
  const AmountBadge(this.text, this.value, {super.key, this.style});
  final String text;
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final color = value == 0 ? Theme.of(context).colorScheme.onSurface : look.amount(value, look.positive);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: look.dark ? 0.10 : 0.5), borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: (style ?? const TextStyle()).copyWith(color: color)),
    );
  }
}
