import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

/// Bundled Arabic font family (assets/fonts). Single place to swap it.
const String kFontFamily = 'Thmanyah Sans';

class AppColors {
  static const ink = Color(0xFF1C1917);
  static const muted = Color(0xFF6B645F);
  static const cream = Color(0xFFFAF6EF);
  static const surface = Colors.white;
  static const line = Color(0xFFE7DFD0);
  static const brown = Color(0xFF92400E);
  static const brownDark = Color(0xFF78350F);
  static const amber = Color(0xFFB45309);
  static const teal = Color(0xFF0F766E);
  static const red = Color(0xFFB91C1C);
  static const green = Color(0xFF166534);
}

ThemeData buildTheme() {
  final base = FlexThemeData.light(
    colors: FlexSchemeColor.from(
      primary: AppColors.brown,
      secondary: AppColors.amber,
      tertiary: AppColors.teal,
    ),
    scaffoldBackground: AppColors.cream,
    useMaterial3: true,
    fontFamily: kFontFamily,
    surfaceMode: FlexSurfaceMode.highScaffoldLowSurface,
    blendLevel: 4,
    subThemesData: const FlexSubThemesData(
      defaultRadius: 14,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      inputDecoratorRadius: 14,
      cardRadius: 16,
      cardElevation: 0,
      filledButtonRadius: 999,
      appBarCenterTitle: false,
      appBarScrolledUnderElevation: 0,
      navigationBarIndicatorSchemeColor: SchemeColor.primary,
      navigationBarHeight: 68,
    ),
  );

  TextStyle? s(
    TextStyle? t, {
    double? size,
    FontWeight? w,
    Color? c,
    double? h,
  }) => t?.copyWith(fontSize: size, fontWeight: w, color: c, height: h);

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineSmall: s(
        base.textTheme.headlineSmall,
        size: 22,
        w: FontWeight.w700,
        c: AppColors.ink,
        h: 1.25,
      ),
      titleLarge: s(
        base.textTheme.titleLarge,
        size: 19,
        w: FontWeight.w700,
        c: AppColors.ink,
        h: 1.3,
      ),
      titleMedium: s(
        base.textTheme.titleMedium,
        size: 15.5,
        w: FontWeight.w700,
        c: AppColors.ink,
        h: 1.35,
      ),
      titleSmall: s(
        base.textTheme.titleSmall,
        size: 13.5,
        w: FontWeight.w700,
        c: AppColors.ink,
      ),
      bodyLarge: s(
        base.textTheme.bodyLarge,
        size: 15,
        c: AppColors.ink,
        h: 1.5,
      ),
      bodyMedium: s(
        base.textTheme.bodyMedium,
        size: 13.5,
        c: AppColors.ink,
        h: 1.45,
      ),
      bodySmall: s(
        base.textTheme.bodySmall,
        size: 12,
        c: AppColors.muted,
        h: 1.4,
      ),
      labelLarge: s(base.textTheme.labelLarge, size: 14, w: FontWeight.w700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.cream,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: kFontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: const TextStyle(color: AppColors.muted, fontSize: 13.5),
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.brown, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.red),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: const BorderSide(color: AppColors.line),
      labelStyle: const TextStyle(fontSize: 12.5, color: AppColors.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        textStyle: const TextStyle(
          fontFamily: kFontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        foregroundColor: AppColors.brown,
        side: const BorderSide(color: AppColors.brown),
        textStyle: const TextStyle(
          fontFamily: kFontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        fontFamily: kFontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: AppColors.brown,
        textStyle: const TextStyle(
          fontFamily: kFontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.brown,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(
        fontFamily: kFontFamily,
        color: Colors.white,
        fontSize: 13.5,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: kFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
