import 'package:material_ui/material_ui.dart';

/// هوية WaLLIt البصرية: بنفسجي/نيلي عصري، أخضر للدخل، وردي محمر للمصروف.
class AppColors {
  static const brand = Color(0xFF5B4BF5);
  static const brandDeep = Color(0xFF3B2FC9);
  static const accent = Color(0xFF8B5CF6);
  static const income = Color(0xFF10B981);
  static const expense = Color(0xFFF43F5E);
  static const saving = Color(0xFF0EA5E9);

  /// لون الأرقام السالبة، وعلى الخلفيات الغامقة (الكارت البنفسجي وكروت الحسابات) أحمر فاتح يبان عليها.
  static const negative = Color(0xFFE11D48);
  static const negativeOnDark = Color(0xFFFFA3B1);

  /// أخضر غامق للأرقام الموجبة في صفحة الحسابات بدل الأخضر الفاقع.
  static const positive = Color(0xFF047857);

  /// اللون اللي يتكتب بيه مبلغ: أحمر لو سالب، وإلا [color].
  static Color? amount(int value, [Color? color, bool onDark = false]) =>
      value < 0 ? (onDark ? negativeOnDark : negative) : color;

  static const heroGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF6D5DFC), Color(0xFF4338CA), Color(0xFF312E81)],
  );

  /// تدرج لكارت حساب بناءً على لونه.
  static LinearGradient cardGradient(Color c) => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.35)!],
      );
}

const _font = 'IBMPlexSansArabic';

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    brightness: brightness,
    primary: dark ? const Color(0xFF9D92FF) : AppColors.brand,
    error: AppColors.expense,
    surface: dark ? const Color(0xFF0E1222) : const Color(0xFFF5F6FB),
    surfaceContainerLowest: dark ? const Color(0xFF0A0D19) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF151A2E) : Colors.white,
  );
  final radius = BorderRadius.circular(20);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: _font, brightness: brightness);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontFamily: _font, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.25 : 0.45)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A2036) : const Color(0xFFF0F1F8),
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
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: _font,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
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
