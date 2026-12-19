import 'package:material_ui/material_ui.dart';

import '../../ui/motion.dart';

/// The app's own colours: asphalt ink, a route blue for figures, an amber for
/// the running trip, and a green for what the year has earned. Deliberately
/// quiet, because the screen is read in a parked car in daylight.
class AppPalette {
  const AppPalette({
    required this.paper,
    required this.card,
    required this.cardDeep,
    required this.ink,
    required this.inkSoft,
    required this.route,
    required this.routeSoft,
    required this.amber,
    required this.amberSoft,
    required this.earned,
    required this.line,
    required this.bright,
  });

  final Color paper;
  final Color card;
  final Color cardDeep;
  final Color ink;
  final Color inkSoft;
  final Color route;
  final Color routeSoft;
  final Color amber;
  final Color amberSoft;
  final Color earned;
  final Color line;
  final Color bright;

  static const AppPalette light = AppPalette(
    paper: Color(0xFFF4F5F2),
    card: Color(0xFFFCFDFB),
    cardDeep: Color(0xFFE8EBE6),
    ink: Color(0xFF171A1D),
    inkSoft: Color(0xFF525A60),
    route: Color(0xFF1D4F73),
    routeSoft: Color(0xFFD2E1EB),
    amber: Color(0xFF9A5B15),
    amberSoft: Color(0xFFF5E2C9),
    earned: Color(0xFF2F6142),
    line: Color(0xFFDBDFD8),
    bright: Color(0xFFFFFFFF),
  );

  static const AppPalette dark = AppPalette(
    paper: Color(0xFF11141A),
    card: Color(0xFF181C23),
    cardDeep: Color(0xFF21262F),
    ink: Color(0xFFF0F2F4),
    inkSoft: Color(0xFFB2B9C2),
    route: Color(0xFF8FBBD8),
    routeSoft: Color(0xFF1E3346),
    amber: Color(0xFFE0A263),
    amberSoft: Color(0xFF3A2C1D),
    earned: Color(0xFF8FBFA1),
    line: Color(0xFF2A303A),
    bright: Color(0xFF2A3139),
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// One family per script, and no second Arabic face anywhere: Arabic is
/// Almarai at every weight, headings included, and a heading that needs weight
/// uses a heavier Almarai. Latin text is Noto Sans, where the display sizes
/// carry the contrast instead of a second typeface.
class AppType {
  static const String sansEn = 'Noto Sans';
  static const String sansAr = 'Almarai';

  static String bodyFamily(bool arabic) => arabic ? sansAr : sansEn;

  /// The family a heading is set in.
  static String displayFamily(bool arabic) => bodyFamily(arabic);

  static FontWeight displayWeight(bool arabic) =>
      arabic ? FontWeight.w800 : FontWeight.w700;

  /// The other family, so a label written in a language the screen is not set
  /// in still has glyphs: the picker lists العربية in an English app, and a
  /// client name like محمد appears in an English list. Without this those
  /// render as empty boxes.
  static List<String> fallbackFor(bool arabic) =>
      arabic ? const [sansEn] : const [sansAr];
}

class AppTheme {
  static ThemeData build(Brightness brightness, {bool arabic = false}) {
    final dark = brightness == Brightness.dark;
    final p = dark ? AppPalette.dark : AppPalette.light;
    final family = AppType.bodyFamily(arabic);
    final fallback = AppType.fallbackFor(arabic);

    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.route,
      onPrimary: dark ? p.paper : const Color(0xFFF7FAFC),
      primaryContainer: p.routeSoft,
      onPrimaryContainer: p.ink,
      secondary: p.earned,
      onSecondary: dark ? p.paper : const Color(0xFFF8FCF8),
      secondaryContainer: p.cardDeep,
      onSecondaryContainer: p.ink,
      tertiary: p.amber,
      onTertiary: dark ? p.paper : const Color(0xFF2C1B0C),
      tertiaryContainer: p.amberSoft,
      onTertiaryContainer: p.ink,
      error: const Color(0xFF8C3B34),
      onError: const Color(0xFFFFF7F5),
      surface: p.paper,
      onSurface: p.ink,
      surfaceContainerHighest: p.cardDeep,
      onSurfaceVariant: p.inkSoft,
      outline: p.line,
      outlineVariant: p.line,
      shadow: const Color(0x1A000000),
      scrim: const Color(0x66000000),
      inverseSurface: p.ink,
      onInverseSurface: p.paper,
      inversePrimary: p.routeSoft,
    );

    TextStyle t(
      double size, {
      FontWeight weight = FontWeight.w400,
      double height = 1.5,
      double spacing = 0,
      Color? color,
    }) =>
        TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: spacing,
          color: color ?? p.ink,
        );

    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const FadeThroughTransition(),
        },
      ),
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: family,
      scaffoldBackgroundColor: p.paper,
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.line),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: p.ink),
        titleTextStyle: TextStyle(
          fontFamily: AppType.displayFamily(arabic),
          fontFamilyFallback: fallback,
          fontWeight: AppType.displayWeight(arabic),
          fontSize: 22,
          color: p.ink,
        ),
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontFamily: AppType.displayFamily(arabic),
          fontFamilyFallback: fallback,
          fontSize: 40,
          // Arabic hangs its letters below the baseline; a line height that is
          // right for Latin cuts the tail off a word like الإعدادات.
          height: arabic ? 1.34 : 1.1,
          fontWeight: AppType.displayWeight(arabic),
          color: p.ink,
        ),
        headlineMedium: TextStyle(
          fontFamily: AppType.displayFamily(arabic),
          fontFamilyFallback: fallback,
          fontSize: 26,
          height: arabic ? 1.42 : 1.18,
          fontWeight: AppType.displayWeight(arabic),
          color: p.ink,
        ),
        titleLarge: t(20, weight: FontWeight.w700, height: arabic ? 1.4 : 1.25),
        titleMedium: t(16.5, weight: FontWeight.w700, height: arabic ? 1.42 : 1.3),
        bodyLarge: t(16, height: 1.55),
        bodyMedium: t(14.5, height: 1.5, color: p.inkSoft),
        bodySmall: t(12.8, height: 1.45, color: p.inkSoft),
        labelLarge: t(15, weight: FontWeight.w700, height: 1.2),
        labelMedium: t(12.5, weight: FontWeight.w700, spacing: 0.3),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: t(16, weight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          side: BorderSide(color: p.line),
          foregroundColor: p.route,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: t(15.5, weight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.route,
          textStyle: t(15, weight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: p.routeSoft,
        labelTextStyle: WidgetStatePropertyAll(t(11.5, weight: FontWeight.w700)),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? p.route : p.inkSoft,
          ),
        ),
      ),
      // A chip is the app's smallest control: a hairline box when it is off,
      // the route colour when it is the chosen one. No second accent.
      chipTheme: ChipThemeData(
        backgroundColor: p.card,
        selectedColor: p.route,
        side: BorderSide(color: p.line),
        showCheckmark: false,
        labelStyle: t(14.5, weight: FontWeight.w700),
        secondaryLabelStyle: t(14.5, weight: FontWeight.w700, color: p.bright),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.ink,
        contentTextStyle: t(14.5, color: p.paper),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.cardDeep,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.route, width: 1.6),
        ),
      ),
    );
  }
}
