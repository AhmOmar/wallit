import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import '../../l10n/l10n.dart';

class IconChoice {
  final String icon;
  final int color;
  const IconChoice(this.icon, this.color);
}

/// أيقونة داخل مربع ملوّن بحواف دائرية، الشكل الموحد لكل عناصر التطبيق.
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, required this.color, this.size = 44, this.onTap});
  final IconData icon;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.25 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      // الألوان الغامقة (زي البرجاندي) مش بتبان على الداكن فبنفتّحها، والفاتحة (زي الأصفر) بنغمّقها على الفاتح.
      child: Icon(icon,
          color: dark
              ? Color.lerp(color, Colors.white, 0.4)
              : color.computeLuminance() > 0.4
                  ? Color.lerp(color, Colors.black, 0.4)
                  : color,
          size: size * 0.52),
    );
    return onTap == null ? box : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(size * 0.32), child: box);
  }
}

/// يفتح منتقي الأيقونة واللون. يرجع null عند الإلغاء.
Future<IconChoice?> showIconPicker(BuildContext context, {required String icon, required int color, String? title}) =>
    showModalBottomSheet<IconChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _IconPickerSheet(icon, color, title ?? tr('اختر الأيقونة واللون')),
    );

class _IconPickerSheet extends StatefulWidget {
  const _IconPickerSheet(this.initialIcon, this.initialColor, this.title);
  final String initialIcon;
  final int initialColor;
  final String title;

  @override
  State<_IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<_IconPickerSheet> {
  late String _icon = widget.initialIcon;
  late int _color = widget.initialColor;
  String? _group; // null = الكل
  String _query = '';

  List<IconOption> get _visible {
    final q = _query.trim().toLowerCase();
    final groups = _group == null ? iconGroups : iconGroups.where((g) => g.id == _group);
    final seen = <String>{};
    return [
      for (final g in groups)
        for (final o in g.icons)
          if ((q.isEmpty || o.label.contains(q) || o.key.contains(q) || g.name.contains(q)) && seen.add(o.key)) o,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _visible;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  IconBadge(icon: iconFor(_icon), color: Color(_color), size: 52),
                  const SizedBox(width: 12),
                  Expanded(child: Text(widget.title, style: theme.textTheme.titleMedium)),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, IconChoice(_icon, _color)),
                    child: Text(tr('تم')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final c in paletteColors)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _color == c ? theme.colorScheme.onSurface : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: _color == c
                              ? Icon(Icons.check,
                                  size: 18, color: inkOn(Color(c)))
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: tr('ابحث: أكل، بنزين، كهرباء...'),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(tr('الكل')),
                      selected: _group == null,
                      onSelected: (_) => setState(() => _group = null),
                    ),
                  ),
                  for (final g in iconGroups)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(tr(g.name)),
                        selected: _group == g.id,
                        onSelected: (_) => setState(() => _group = g.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? Center(child: Text(tr('لا توجد نتائج')))
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 64,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                      ),
                      itemCount: visible.length,
                      itemBuilder: (_, i) {
                        final o = visible[i];
                        final selected = o.key == _icon;
                        return Tooltip(
                          message: o.label,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => _icon = o.key),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              decoration: BoxDecoration(
                                color: selected ? Color(_color) : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(o.icon, color: selected ? Colors.white : theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
