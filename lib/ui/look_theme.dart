import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/look.dart';

/// ألوان خلفية واحدة: [hero] للكارت الرئيسي والزراير، [glowA] و[glowB] لإضاءة الخلفية، [base] لونها الأساسي.
class LookPalette {
  const LookPalette(this.hero, this.accentDark, this.base, this.glowA, this.glowB, this.darkA, this.darkB);
  final Color hero;

  /// لون العناصر المهمة على الخلفية الداكنة. الفاتح بيستخدم [hero].
  final Color accentDark;
  final Color base;
  final Color glowA;
  final Color glowB;
  final Color darkA;
  final Color darkB;

  /// كحلي الليل: أساس الشكل الداكن في كل الألوان.
  static const night = Color(0xFF0C1726);

  static LookPalette of(LookColor c) => _all[c]!;

  static const _all = {
    LookColor.blue: LookPalette(Color(0xFF0D5CAB), Color(0xFF8CC4FF), Color(0xFFEEF4FA), Color(0xFFA9D2F7), Color(0xFFCFE0FB), Color(0xFF15406F), Color(0xFF1C4C74)),
    LookColor.teal: LookPalette(Color(0xFF0B6F6B), Color(0xFF5FD6CC), Color(0xFFE3E8E4), Color(0xFF8FD0CB), Color(0xFFB9D8CF), Color(0xFF0F4A52), Color(0xFF17545A)),
    LookColor.green: LookPalette(Color(0xFF1B6E3C), Color(0xFF7FDCA0), Color(0xFFF0F5EC), Color(0xFFB2DDB9), Color(0xFFDCEBB5), Color(0xFF1A4A3A), Color(0xFF2B4F3A)),
    LookColor.apricot: LookPalette(Color(0xFFA8431A), Color(0xFFFFB08C), Color(0xFFFDF3EC), Color(0xFFFFCBA8), Color(0xFFFFD9D0), Color(0xFF55332F), Color(0xFF4A2F42)),
    LookColor.rose: LookPalette(Color(0xFFA72560), Color(0xFFFF9FC6), Color(0xFFFCF0F4), Color(0xFFF8BFD6), Color(0xFFF6D3C8), Color(0xFF512A4C), Color(0xFF472C47)),
    LookColor.violet: LookPalette(Color(0xFF4F3FE0), Color(0xFFB4AAFF), Color(0xFFF3F1FC), Color(0xFFCFC8FB), Color(0xFFE4D4FA), Color(0xFF322F7C), Color(0xFF432E6E)),
    LookColor.grey: LookPalette(Color(0xFF2F3B45), Color(0xFFC4D0DA), Color(0xFFF3F5F6), Color(0xFFCBD4DB), Color(0xFFDDE2E6), Color(0xFF2D3A48), Color(0xFF364350)),
    LookColor.night: LookPalette(Color(0xFF24508C), Color(0xFFA9C9FF), night, night, night, Color(0xFF1D3A72), Color(0xFF2A3570)),
  };
}

/// الشكل الحالي داخل الثيم، عشان أي شاشة تقدر ترسم بيه.
class LookTheme extends ThemeExtension<LookTheme> {
  const LookTheme({required this.look, required this.dark, this.photo});
  final Look look;
  final bool dark;
  final Uint8List? photo;

  static LookTheme of(BuildContext context) =>
      Theme.of(context).extension<LookTheme>() ??
      LookTheme(look: const Look(), dark: Theme.of(context).brightness == Brightness.dark);

  LookPalette get palette => LookPalette.of(look.color);
  Color get base => dark ? LookPalette.night : palette.base;
  Color get glowA => dark ? palette.darkA : palette.glowA;
  Color get glowB => dark ? palette.darkB : palette.glowB;
  Color get accent => dark ? palette.accentDark : palette.hero;

  /// صورة متسجلة ناقصة (مثلاً نسخة احتياطية قديمة) بترجع للإضاءة الناعمة.
  LookShape get shape => look.shape == LookShape.photo && photo == null ? LookShape.glow : look.shape;

  LinearGradient get hero => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [palette.hero, Color.lerp(palette.hero, Colors.black, 0.22)!],
      );

  /// خلفية خفيفة لكارت لونه [c] (صافي الثروة وكروت الحسابات).
  LinearGradient softCard(Color c) => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: dark
            ? [Color.lerp(c, LookPalette.night, 0.52)!, Color.lerp(c, LookPalette.night, 0.70)!]
            : [_pastel(c, 0.93), _pastel(c, 0.84)],
      );

  /// نفس اللون بدرجة فاتحة وصافية (من غير ما يبهت للرمادي).
  static Color _pastel(Color c, double lightness) {
    final h = HSLColor.fromColor(c);
    return h.withSaturation(h.saturation > 0.25 ? 0.55 : h.saturation).withLightness(lightness).toColor();
  }

  Color softBorder(Color c) => dark ? Colors.white.withValues(alpha: 0.12) : c.withValues(alpha: 0.22);

  /// لون الكلام والأيقونة فوق [softCard].
  Color softInk(Color c) => dark ? Colors.white : Color.lerp(c, Colors.black, 0.5)!;

  /// أخضر الأرقام الموجبة، مقروء على الفاتح والداكن.
  Color get positive => dark ? const Color(0xFF53DC9F) : const Color(0xFF0A7044);
  Color get warning => dark ? const Color(0xFFFFC766) : const Color(0xFF8A5200);

  Color get negative => dark ? const Color(0xFFFF8D9F) : const Color(0xFFE11D48);

  /// لون مبلغ: أحمر لو سالب، وإلا [color].
  Color? amount(int value, [Color? color]) => value < 0 ? negative : color;

  @override
  LookTheme copyWith({Look? look, bool? dark, Uint8List? photo}) =>
      LookTheme(look: look ?? this.look, dark: dark ?? this.dark, photo: photo ?? this.photo);

  @override
  LookTheme lerp(LookTheme? other, double t) => t < 0.5 || other == null ? this : other;

  @override
  bool operator ==(Object other) =>
      other is LookTheme && other.look == look && other.dark == dark && identical(other.photo, photo);

  @override
  int get hashCode => Object.hash(look, dark, photo);
}
