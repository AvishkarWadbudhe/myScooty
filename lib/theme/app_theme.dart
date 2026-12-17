import 'package:material_ui/material_ui.dart';

import '../models/models.dart';

/// Design tokens shared across the app: 4/8 dp grid, 16 dp screen margins,
/// 12 dp gaps between cards and 24 dp between sections.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double margin = 16;
  static const double gap = 12;
  static const double section = 24;
  static const double maxWidth = 640;
  static const double touch = 48;
}

abstract final class AppShapes {
  static const double card = 24;
  static const double tile = 20;
  static const double chip = 100;
  static const double sheet = 28;
  static const double button = 16;
  static const double fab = 18;
  static const double largeFab = 26;
}

/// Fixed MyScooty brand colours (never dynamic).
abstract final class BrandColors {
  /// Electric coral used by the brand mark and hero surfaces.
  static const Color accent = Color(0xFFFF6B3D);

  /// Deep warm ink used on top of the accent.
  static const Color ink = Color(0xFF2B1206);

  /// Cool porcelain used for light surfaces.
  static const Color paper = Color(0xFFF6F9FF);

  static const Color seed = Color(0xFFFF6B3D);
}

/// A complete accent palette. Each option carries one static accent colour plus
/// coordinated light and dark surface tints so the theme picker can change the
/// whole app without hard-coded hex values elsewhere.
class AppPalette {
  const AppPalette({
    required this.seed,
    required this.accent,
    required this.heroInk,
    required this.paper,
    required this.darkSurface,
  });

  final Color seed;
  final Color accent;
  final Color heroInk;
  final Color paper;
  final Color darkSurface;
}

AppPalette paletteFor(AccentTheme accent) => switch (accent) {
  AccentTheme.ember => const AppPalette(
    seed: BrandColors.seed,
    accent: BrandColors.accent,
    heroInk: BrandColors.ink,
    paper: BrandColors.paper,
    darkSurface: Color(0xFF080B14),
  ),
  AccentTheme.ocean => const AppPalette(
    seed: Color(0xFF00A8C6),
    accent: Color(0xFF00C2D1),
    heroInk: Color(0xFF032A30),
    paper: Color(0xFFF2FDFF),
    darkSurface: Color(0xFF050D15),
  ),
  AccentTheme.violet => const AppPalette(
    seed: Color(0xFF7C5CFF),
    accent: Color(0xFF6D5DFB),
    heroInk: Color(0xFF1A0B33),
    paper: Color(0xFFFAF7FF),
    darkSurface: Color(0xFF080A18),
  ),
  AccentTheme.aurora => const AppPalette(
    seed: Color(0xFF00C48C),
    accent: Color(0xFF00E5A0),
    heroInk: Color(0xFF03251D),
    paper: Color(0xFFF3FFFB),
    darkSurface: Color(0xFF040E12),
  ),
  AccentTheme.mint => const AppPalette(
    seed: Color(0xFF4ADE80),
    accent: Color(0xFF5FE39A),
    heroInk: Color(0xFF0B2A17),
    paper: Color(0xFFF4FFF7),
    darkSurface: Color(0xFF06120D),
  ),
};

/// Semantic colours that Material's scheme does not name. Everything else comes
/// from the [ColorScheme]; screens must not hard-code hex values.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.panel,
    required this.panelInk,
    required this.charging,
    required this.drive,
    required this.batteryHigh,
    required this.batteryMid,
    required this.batteryLow,
    required this.chartArea,
    required this.success,
  });

  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color panel;
  final Color panelInk;
  final Color charging;
  final Color drive;
  final Color batteryHigh;
  final Color batteryMid;
  final Color batteryLow;
  final Color chartArea;
  final Color success;

  Color battery(double? percent) {
    if (percent == null) return batteryMid.withValues(alpha: 0.6);
    if (percent < 20) return batteryLow;
    if (percent < 50) return batteryMid;
    return batteryHigh;
  }

  @override
  AppColors copyWith({
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? panel,
    Color? panelInk,
    Color? charging,
    Color? drive,
    Color? batteryHigh,
    Color? batteryMid,
    Color? batteryLow,
    Color? chartArea,
    Color? success,
  }) {
    return AppColors(
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      panel: panel ?? this.panel,
      panelInk: panelInk ?? this.panelInk,
      charging: charging ?? this.charging,
      drive: drive ?? this.drive,
      batteryHigh: batteryHigh ?? this.batteryHigh,
      batteryMid: batteryMid ?? this.batteryMid,
      batteryLow: batteryLow ?? this.batteryLow,
      chartArea: chartArea ?? this.chartArea,
      success: success ?? this.success,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
      panel: Color.lerp(panel, other.panel, t)!,
      panelInk: Color.lerp(panelInk, other.panelInk, t)!,
      charging: Color.lerp(charging, other.charging, t)!,
      drive: Color.lerp(drive, other.drive, t)!,
      batteryHigh: Color.lerp(batteryHigh, other.batteryHigh, t)!,
      batteryMid: Color.lerp(batteryMid, other.batteryMid, t)!,
      batteryLow: Color.lerp(batteryLow, other.batteryLow, t)!,
      chartArea: Color.lerp(chartArea, other.chartArea, t)!,
      success: Color.lerp(success, other.success, t)!,
    );
  }
}

/// Flat, theme-aware surface colours. Keeping them in a [ThemeExtension] means
/// light mode, dark mode and every accent shift together while screens never
/// hard-code hex values.
@immutable
class AppSurfaces extends ThemeExtension<AppSurfaces> {
  const AppSurfaces({
    required this.canvas,
    required this.surface,
    required this.card,
    required this.nav,
    required this.accent,
    required this.accentSoft,
    required this.glow,
    required this.onAccent,
  });

  /// Whole-screen backdrop.
  final Color canvas;

  /// Grouped lists and segmented tracks.
  final Color surface;

  /// Elevated cards and tiles.
  final Color card;

  /// Floating navigation capsule.
  final Color nav;

  /// Full-strength accent for heroes and selected controls.
  final Color accent;

  /// Accent-tinted soft surface for banners and art panels.
  final Color accentSoft;

  /// Accent shadow tint for cards and raised controls.
  final Color glow;

  /// Ink used on top of [accent].
  final Color onAccent;

  @override
  AppSurfaces copyWith({
    Color? canvas,
    Color? surface,
    Color? card,
    Color? nav,
    Color? accent,
    Color? accentSoft,
    Color? glow,
    Color? onAccent,
  }) {
    return AppSurfaces(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      nav: nav ?? this.nav,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      glow: glow ?? this.glow,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  AppSurfaces lerp(AppSurfaces? other, double t) {
    if (other is! AppSurfaces) return this;
    return AppSurfaces(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      nav: Color.lerp(nav, other.nav, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppColors get semantic => Theme.of(this).extension<AppColors>()!;
  AppSurfaces get surfaces => Theme.of(this).extension<AppSurfaces>()!;
}

AppColors _appColors(ColorScheme scheme) {
  final dark = scheme.brightness == Brightness.dark;
  return AppColors(
    warning: dark ? const Color(0xFFF6C56B) : const Color(0xFF8A5A00),
    onWarning: dark ? const Color(0xFF3D2E00) : Colors.white,
    warningContainer: dark ? const Color(0xFF554200) : const Color(0xFFFFE2AE),
    onWarningContainer: dark
        ? const Color(0xFFFFE08F)
        : const Color(0xFF2A1B00),
    panel: dark ? const Color(0xFF101A2E) : const Color(0xFFEEF4FF),
    panelInk: dark ? const Color(0xFFC7D7F5) : const Color(0xFF16345F),
    charging: scheme.tertiary,
    drive: scheme.primary,
    batteryHigh: scheme.primary,
    batteryMid: scheme.tertiary,
    batteryLow: scheme.error,
    chartArea: scheme.primary.withValues(alpha: 0.14),
    success: dark ? const Color(0xFF8BD5A8) : const Color(0xFF1F6B43),
  );
}

AppSurfaces _appSurfaces(ColorScheme scheme, AppPalette palette) {
  final dark = scheme.brightness == Brightness.dark;
  Color lift(Color base, double amount) =>
      Color.lerp(base, Colors.white, amount)!;
  Color tint(Color base, Color overlay, double amount) =>
      Color.alphaBlend(overlay.withValues(alpha: amount), base);
  final accent = palette.accent;

  if (dark) {
    final base = palette.darkSurface;
    return AppSurfaces(
      canvas: base,
      surface: tint(lift(base, 0.10), accent, 0.07),
      card: tint(lift(base, 0.14), accent, 0.10),
      nav: tint(lift(base, 0.12), accent, 0.08),
      accent: accent,
      accentSoft: tint(lift(base, 0.10), accent, 0.18),
      glow: accent.withValues(alpha: 0.30),
      onAccent: palette.heroInk,
    );
  }

  return AppSurfaces(
    canvas: palette.paper,
    surface: tint(Colors.white, accent, 0.05),
    card: Colors.white,
    nav: Colors.white,
    accent: accent,
    accentSoft: tint(Colors.white, accent, 0.14),
    glow: accent.withValues(alpha: 0.20),
    onAccent: palette.heroInk,
  );
}

/// Clean, modern theme: airy surfaces, soft contrast, and a confident accent.
ThemeData buildAppTheme(ColorScheme scheme, {AppPalette? palette}) {
  final accent = palette ?? paletteFor(AccentTheme.defaultAccent);
  final dark = scheme.brightness == Brightness.dark;
  Color lift(Color base, double amount) =>
      Color.lerp(base, Colors.white, amount)!;
  final darkBase = accent.darkSurface;
  final s = dark
      ? scheme.copyWith(
          surface: darkBase,
          onSurface: const Color(0xFFEDF2FA),
          surfaceContainerLowest: Color.lerp(darkBase, Colors.black, 0.30)!,
          surfaceContainerLow: lift(darkBase, 0.07),
          surfaceContainer: lift(darkBase, 0.11),
          surfaceContainerHigh: lift(darkBase, 0.16),
          surfaceContainerHighest: lift(darkBase, 0.22),
          onSurfaceVariant: const Color(0xFF9AA8BF),
          outline: const Color(0xFF708097),
          outlineVariant: lift(darkBase, 0.20),
          inverseSurface: const Color(0xFFEDF2FA),
          onInverseSurface: const Color(0xFF111A28),
          primaryContainer: Color.alphaBlend(
            accent.accent.withValues(alpha: 0.26),
            lift(darkBase, 0.10),
          ),
          onPrimaryContainer: const Color(0xFFE8F1FF),
          secondaryContainer: Color.alphaBlend(
            accent.accent.withValues(alpha: 0.20),
            lift(darkBase, 0.10),
          ),
          onSecondaryContainer: const Color(0xFFE8F1FF),
        )
      : scheme.copyWith(
          surface: accent.paper,
          onSurface: const Color(0xFF0D1524),
          surfaceContainerLowest: const Color(0xFFFFFFFF),
          surfaceContainerLow: const Color(0xFFFFFFFF),
          surfaceContainer: const Color(0xFFEDF3FC),
          surfaceContainerHigh: const Color(0xFFE5EDFA),
          surfaceContainerHighest: const Color(0xFFDBE6F7),
          onSurfaceVariant: const Color(0xFF5B687C),
          outline: const Color(0xFF8A96A8),
          outlineVariant: const Color(0xFFDCE5F3),
          inverseSurface: const Color(0xFF111A28),
          onInverseSurface: const Color(0xFFF4F8FF),
          primaryContainer: Color.alphaBlend(
            accent.accent.withValues(alpha: 0.20),
            const Color(0xFFFFFFFF),
          ),
          onPrimaryContainer: const Color(0xFF0B2B4A),
          secondaryContainer: Color.alphaBlend(
            accent.accent.withValues(alpha: 0.16),
            const Color(0xFFFFFFFF),
          ),
          onSecondaryContainer: const Color(0xFF0B2B4A),
        );

  final base = ThemeData(
    useMaterial3: true,
    brightness: s.brightness,
    colorScheme: s,
    scaffoldBackgroundColor: s.surface,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    fontFamily: null,
  );

  final textTheme = _textTheme(s);
  final colors = _appColors(s);
  final surfaceTokens = _appSurfaces(s, accent);

  return base.copyWith(
    textTheme: textTheme,
    extensions: [colors, surfaceTokens],
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: s.onSurface,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: s.primary,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => textTheme.labelMedium!.copyWith(
          color: states.contains(WidgetState.selected)
              ? s.onSurface
              : s.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? s.onPrimary
              : s.onSurfaceVariant,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppShapes.button),
        ),
        textStyle: textTheme.titleMedium,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppShapes.button),
        ),
        side: BorderSide(color: s.outlineVariant),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: textTheme.labelLarge,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: s.primary,
      foregroundColor: s.onPrimary,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShapes.fab),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: s.inverseSurface,
      contentTextStyle: textTheme.bodyMedium!.copyWith(
        color: s.onInverseSurface,
      ),
      actionTextColor: s.inversePrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(
      color: s.outlineVariant.withValues(alpha: 0.8),
      thickness: 1,
      space: 1,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: s.surfaceContainerLow,
      modalBarrierColor: Colors.black.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppShapes.sheet),
        ),
      ),
      showDragHandle: true,
      dragHandleColor: s.onSurfaceVariant.withValues(alpha: 0.4),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShapes.card),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? s.onPrimary : s.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? s.primary
            : s.surfaceContainerHighest,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : s.outlineVariant,
      ),
    ),
  );
}

TextTheme _textTheme(ColorScheme s) {
  const tnum = [FontFeature.tabularFigures()];
  TextStyle t(
    double size,
    double height,
    FontWeight weight, {
    double spacing = 0,
    bool tabular = false,
  }) => TextStyle(
    fontSize: size,
    height: height / size,
    fontWeight: weight,
    letterSpacing: spacing,
    fontFeatures: tabular ? tnum : null,
    color: s.onSurface,
  );

  return TextTheme(
    displayLarge: t(57, 64, FontWeight.w700, spacing: -1.6, tabular: true),
    displayMedium: t(45, 52, FontWeight.w700, spacing: -1.2, tabular: true),
    displaySmall: t(36, 44, FontWeight.w600, spacing: -0.6, tabular: true),
    headlineLarge: t(32, 40, FontWeight.w600, spacing: -0.4, tabular: true),
    headlineMedium: t(28, 36, FontWeight.w600, spacing: -0.2, tabular: true),
    headlineSmall: t(24, 32, FontWeight.w500, tabular: true),
    titleLarge: t(22, 28, FontWeight.w500, spacing: -0.1),
    titleMedium: t(16, 24, FontWeight.w500),
    titleSmall: t(14, 20, FontWeight.w500),
    bodyLarge: t(16, 24, FontWeight.w400),
    bodyMedium: t(14, 20, FontWeight.w400),
    bodySmall: t(12, 16, FontWeight.w400),
    labelLarge: t(14, 20, FontWeight.w500),
    labelMedium: t(12, 16, FontWeight.w500),
    labelSmall: t(11, 16, FontWeight.w500),
  );
}

/// Emphasis used by hero numbers: one step heavier than the base scale.
TextStyle emphasized(TextStyle style) =>
    style.copyWith(fontWeight: FontWeight.w800);

/// A value + unit pair baseline-aligned, scaled down to fit (no truncation).
class ValueUnit extends StatelessWidget {
  const ValueUnit({
    super.key,
    required this.value,
    this.unit,
    this.valueStyle,
    this.unitStyle,
    this.color,
    this.unitColor,
    this.spacing = 4,
  });

  final String value;
  final String? unit;
  final TextStyle? valueStyle;
  final TextStyle? unitStyle;
  final Color? color;
  final Color? unitColor;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final valueStyle = (this.valueStyle ?? context.text.headlineMedium!)
        .copyWith(color: color ?? context.colors.onSurface);
    final unitStyle = (this.unitStyle ?? context.text.titleMedium!).copyWith(
      color: unitColor ?? context.colors.onSurfaceVariant,
    );
    if (unit == null || unit!.isEmpty) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, maxLines: 1, style: valueStyle),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(value, maxLines: 1, style: valueStyle),
          SizedBox(width: spacing),
          Text(unit!, maxLines: 1, style: unitStyle),
        ],
      ),
    );
  }
}
