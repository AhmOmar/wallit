import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/look.dart';
import '../../l10n/l10n.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/wallpaper.dart';

/// اختيار شكل التطبيق: لون الخلفية وشكلها والكروت ومربع الحركات وفاتح أو داكن. كل اختيار بيبان فوراً.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  /// أكبر من كده أندرويد مش بيقدر يقراها من قاعدة البيانات (حد الصف الواحد 2 ميجا).
  static const _maxPhotoBytes = 1500 * 1024;

  static Future<void> _pickPhoto(BuildContext context) async {
    final s = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 2400, imageQuality: 80);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        messenger.showSnackBar(SnackBar(content: Text(tr('الصورة كبيرة، اختار صورة أصغر'))));
        return;
      }
      await s.setWallpaper(bytes);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('مقدرناش نفتح الصورة'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final look = s.settings.look;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    Widget title(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          child: Text(t, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(tr('المظهر'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          _Preview(look: look),
          title(tr('لون الخلفية')),
          Wrap(
            spacing: 6,
            runSpacing: 12,
            children: [
              for (final (c, label) in [
                (LookColor.blue, tr('أزرق')),
                (LookColor.teal, tr('فيروزي')),
                (LookColor.green, tr('أخضر')),
                (LookColor.apricot, tr('مشمشي')),
                (LookColor.rose, tr('وردي')),
                (LookColor.violet, tr('بنفسجي')),
                (LookColor.grey, tr('رمادي هادي')),
                (LookColor.night, tr('ليل')),
              ])
                _Swatch(
                  key: ValueKey(c),
                  color: c,
                  label: label,
                  selected: look.color == c,
                  onTap: () => s.setLook(look.copyWith(color: c)),
                ),
            ],
          ),
          title(tr('شكل الخلفية')),
          Row(
            children: [
              for (final (shape, label) in [
                (LookShape.glow, tr('إضاءة ناعمة')),
                (LookShape.gradient, tr('تدريجي')),
                (LookShape.waves, tr('موجات')),
                (LookShape.photo, tr('صورة')),
              ])
                Expanded(
                  child: _ShapeTile(
                    key: ValueKey(shape),
                    theme: LookTheme(look: look.copyWith(shape: shape), dark: dark, photo: s.wallpaper),
                    label: label,
                    selected: LookTheme.of(context).shape == shape,
                    placeholder: shape == LookShape.photo && s.wallpaper == null,
                    onTap: () => shape == LookShape.photo && s.wallpaper == null
                        ? _pickPhoto(context)
                        : s.setLook(look.copyWith(shape: shape)),
                  ),
                ),
            ],
          ),
          if (s.wallpaper != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => _pickPhoto(context),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(tr('غيّر الصورة')),
              ),
            ),
          title(tr('الكروت')),
          _Choice(
            options: [
              (LookCard.glass, tr('شفاف')),
              (LookCard.outline, tr('إطار بس')),
              (LookCard.solid, tr('مليان')),
            ],
            value: look.card,
            onChanged: (v) => s.setLook(look.copyWith(card: v)),
          ),
          title(tr('مربع الحركات')),
          _Choice(
            options: [(LookTx.each, tr('كارت لكل حركة')), (LookTx.day, tr('كارت لليوم كله'))],
            value: look.tx,
            onChanged: (v) => s.setLook(look.copyWith(tx: v)),
          ),
          title(tr('فاتح أو داكن')),
          if (look.alwaysDark)
            Text(tr('لون "ليل" داكن دايماً. اختار لون تاني عشان تقدر تخليه فاتح.'), style: theme.textTheme.bodyMedium)
          else
            _Choice(
              options: [('light', tr('فاتح')), ('dark', tr('داكن')), ('system', tr('تلقائي'))],
              value: s.settings.themeMode,
              onChanged: s.setThemeMode,
            ),
        ],
      ),
    );
  }
}

class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [for (final (v, label) in options) ButtonSegment(value: v, label: Text(label))],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      );
}

class _Swatch extends StatelessWidget {
  const _Swatch({super.key, required this.color, required this.label, required this.selected, required this.onTap});
  final LookColor color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = LookPalette.of(color);
    final night = color == LookColor.night;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: night ? [p.darkA, LookPalette.night] : [p.glowA, p.hero],
                  ),
                  border: Border.all(
                      color: selected ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.18), width: selected ? 3 : 1),
                ),
                child: selected ? const Icon(Icons.check, color: Colors.white) : null,
              ),
              const SizedBox(height: 4),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShapeTile extends StatelessWidget {
  const _ShapeTile({
    super.key,
    required this.theme,
    required this.label,
    required this.selected,
    required this.placeholder,
    required this.onTap,
  });
  final LookTheme theme;
  final String label;
  final bool selected;
  final bool placeholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              Container(
                height: 116,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: selected ? scheme.primary : scheme.onSurface.withValues(alpha: 0.2), width: selected ? 3 : 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: Wallpaper(
                  theme: theme,
                  child: Center(
                    child: placeholder ? Icon(Icons.add_photo_alternate_outlined, color: scheme.primary) : null,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

/// حركتين مثال بنفس الشكل المختار.
class _Preview extends StatelessWidget {
  const _Preview({required this.look});
  final Look look;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final t = LookTheme.of(context);
    Widget row(IconData icon, Color color, String name, int amount) => ListTile(
          leading: IconBadge(icon: icon, color: color),
          title: Text(name),
          trailing: Text(s.fmt(amount, sign: amount > 0 ? '+' : null),
              style: TextStyle(fontWeight: FontWeight.w700, color: t.amount(amount, t.positive))),
        );
    final rows = [
      row(Icons.shopping_cart_outlined, const Color(0xFFF97316), tr('مثال: سوبر ماركت'), -25000),
      row(Icons.payments_outlined, const Color(0xFF10B981), tr('مثال: مرتب'), 1000000),
    ];
    return look.tx == LookTx.each
        ? Column(children: [
            for (final r in rows) Card(margin: const EdgeInsets.only(bottom: 8), child: r),
          ])
        : Card(margin: EdgeInsets.zero, child: Column(children: [rows[0], const Divider(height: 1), rows[1]]));
  }
}
