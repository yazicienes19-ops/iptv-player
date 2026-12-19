import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFF05070C);
  static const surface = Color(0xFF0E131E);
  static const surfaceHigh = Color(0xFF161D2C);
  static const surfaceElevated = Color(0xFF1F283B);
  static const border = Color(0xFF232C3F);
  static const accent = Color(0xFFFF2D55);
  static const accentGlow = Color(0xFFFF6482);
  static const indigoGlow = Color(0xFF3B5BDB);
  static const gold = Color(0xFFF5C451);
  static const textPrimary = Color(0xFFF8FAFC);
  static const textSecondary = Color(0xFF98A4BC);
  static const live = Color(0xFFFF3B30);

  /// Dunkler Grund für Senderlogos (mit feinem Rand, damit auch dunkle Logos Kontur haben).
  static const logoSurface = Color(0xFF131926);

  /// Heller Grund für dunkle Logos, die auf [logoSurface] verschwinden würden.
  static const logoLight = Color(0xFFEDF1F7);
}

abstract final class AppGradients {
  static const accentPill = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.accentGlow, AppColors.accent],
  );

  static const cinemaCanvas = RadialGradient(
    center: Alignment(-0.75, -1.05),
    radius: 1.55,
    colors: [Color(0xFF1B1020), Color(0xFF0A0F1C), AppColors.background],
    stops: [0.0, 0.42, 1.0],
  );

  static const cardGlass = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1A2233), Color(0xFF0E131F)],
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.dark,
    primary: AppColors.accent,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
  );
  final textTheme = ThemeData.dark().textTheme.apply(
    bodyColor: AppColors.textPrimary,
    displayColor: AppColors.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.background,
    dividerColor: const Color(0x14FFFFFF),
    splashFactory: InkSparkle.splashFactory,
    textTheme: textTheme.copyWith(
      displaySmall: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.1),
      headlineMedium: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.7),
      headlineSmall: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      titleLarge: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleMedium: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
      bodyMedium: textTheme.bodyMedium?.copyWith(height: 1.48),
      bodySmall: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary, height: 1.4),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 46),
        backgroundColor: AppColors.textPrimary,
        foregroundColor: AppColors.background,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 46),
        foregroundColor: AppColors.textPrimary,
        side: const BorderSide(color: Color(0x26FFFFFF)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0x1AFFFFFF)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0x12FFFFFF),
      selectedColor: Colors.white,
      secondarySelectedColor: Colors.white,
      labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
      secondaryLabelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.background),
      side: const BorderSide(color: Color(0x18FFFFFF)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      showCheckmark: false,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.accent.withValues(alpha: 0.18),
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF141925),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x1CFFFFFF)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x18FFFFFF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      selectedColor: AppColors.textPrimary,
      selectedTileColor: AppColors.surfaceHigh,
      iconColor: AppColors.textSecondary,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0x1EFFFFFF)),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(5),
      radius: const Radius.circular(8),
      thumbColor: WidgetStateProperty.all(const Color(0x33FFFFFF)),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.textPrimary,
      thumbColor: AppColors.textPrimary,
      inactiveTrackColor: Color(0x44FFFFFF),
      trackHeight: 3.5,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
    ),
  );
}
