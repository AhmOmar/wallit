import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import '../core/look.dart';
import 'look_theme.dart';
import 'widgets/wallpaper.dart';

/// الألوان الثابتة: أخضر للدخل، وردي محمر للمصروف. باقي الألوان من الشكل اللي المستخدم اختاره (look_theme.dart).
class AppColors {
  static const income = Color(0xFF10B981);
  static const expense = Color(0xFFF43F5E);
  static const saving = Color(0xFF0EA5E9);

  /// لون الأرقام السالبة، وعلى الخلفيات الغامقة (الكارت البنفسجي وكروت الحسابات) أحمر فاتح يبان عليها.
  static const negative = Color(0xFFE11D48);
  static const negativeOnDark = Color(0xFFFFA3B1);

  /// أخضر غامق للأرقام الموجبة على خلفية فاتحة ثابتة. جوه الشاشات استخدم LookTheme.positive عشان الداكن.
  static const positive = Color(0xFF047857);

  /// اللون اللي يتكتب بيه مبلغ: أحمر لو سالب، وإلا [color].
  static Color? amount(int value, [Color? color, bool onDark = false]) =>
      value < 0 ? (onDark ? negativeOnDark : negative) : color;

  /// تدرج لكارت حساب بناءً على لونه.
  static LinearGradient cardGradient(Color c) => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.35)!],
      );
}

const _font = 'IBMPlexSansArabic';

ThemeData buildTheme(LookTheme look) {
  final dark = look.dark;
  final brightness = dark ? Brightness.dark : Brightness.light;
  final cardStyle = look.look.card;
  final scheme = ColorScheme.fromSeed(
    seedColor: look.palette.hero,
    brightness: brightness,
    primary: look.accent,
    onPrimary: dark ? LookPalette.night : Colors.white,
    error: dark ? const Color(0xFFFF8D9F) : AppColors.negative,
    surface: look.base,
    surfaceContainerLowest: dark ? const Color(0xFF08101C) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF18253A) : Colors.white,
  );
  final radius = BorderRadius.circular(20);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: _font, brightness: brightness);
  return base.copyWith(
    extensions: [look],
    // الخلفية بترسمها Wallpaper ورا كل صفحة.
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: scheme.surfaceContainerLow,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: WallpaperTransitions(FadeForwardsPageTransitionsBuilder(backgroundColor: Colors.transparent)),
      TargetPlatform.iOS: WallpaperTransitions(CupertinoPageTransitionsBuilder()),
      TargetPlatform.macOS: WallpaperTransitions(CupertinoPageTransitionsBuilder()),
      TargetPlatform.windows: WallpaperTransitions(ZoomPageTransitionsBuilder(backgroundColor: Colors.transparent)),
      TargetPlatform.linux: WallpaperTransitions(ZoomPageTransitionsBuilder(backgroundColor: Colors.transparent)),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge
          ?.copyWith(fontFamily: _font, fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: switch (cardStyle) {
        LookCard.glass => Colors.white.withValues(alpha: dark ? 0.10 : 0.64),
        LookCard.solid => scheme.surfaceContainerLow,
        LookCard.outline => Colors.transparent,
      },
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.onSurface.withValues(alpha: cardStyle == LookCard.outline ? 0.34 : 0.12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), scheme.surfaceContainerLow),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: look.palette.hero,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: radius)),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.4)),
  );
}

ThemeMode themeModeFrom(String v) => switch (v) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
