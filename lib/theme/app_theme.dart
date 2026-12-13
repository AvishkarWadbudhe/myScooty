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
  static const double card = 26;
  static const double tile = 18;
  static const double chip = 100;
  static const double sheet = 30;
  static const double button = 14;
  static const double fab = 18;
  static const double largeFab = 26;
}

/// Fixed MyScooty brand colours (never dynamic).
abstract final class BrandColors {
  /// Warm tangerine used by the brand mark and hero surfaces.
  static const Color accent = Color(0xFFFF5A36);

  /// The lighter end of the brand gradient.
  static const Color accentWarm = Color(0xFFFFB347);

  /// Deep warm ink used on top of the accent.
  static const Color ink = Color(0xFF20140F);

  /// Warm paper used for light surfaces.
  static const Color paper = Color(0xFFFBF7F2);

  static const Color seed = Color(0xFFFF5A36);
}

/// A complete accent palette. Each option carries a gradient so the theme
/// picker can change the whole app without hard-coded hex values elsewhere.
class AppPalette {
  const AppPalette({
    required this.seed,
    required this.start,
    required this.end,
    required this.heroInk,
    required this.paper,
    required this.darkSurface,
  });

  final Color seed;
  final Color start;
  final Color end;
  final Color heroInk;
  final Color paper;
  final Color darkSurface;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [start, end],
  );
}

AppPalette paletteFor(AccentTheme accent) => switch (accent) {
  AccentTheme.ember => const AppPalette(
    seed: BrandColors.seed,
    start: BrandColors.accent,
    end: BrandColors.accentWarm,
    heroInk: BrandColors.ink,
    paper: BrandColors.paper,
    darkSurface: Color(0xFF14100E),
  ),
  AccentTheme.ocean => const AppPalette(
    seed: Color(0xFF0E7C86),
    start: Color(0xFF0EA5A5),
    end: Color(0xFF67E8F9),
    heroInk: Color(0xFF04252B),
    paper: Color(0xFFF3FBFA),
    darkSurface: Color(0xFF071416),
  ),
  AccentTheme.violet => const AppPalette(
    seed: Color(0xFF7C3AED),
    start: Color(0xFF7C3AED),
    end: Color(0xFFF472B6),
    heroInk: Color(0xFF200A38),
    paper: Color(0xFFFBF7FF),
    darkSurface: Color(0xFF120A1C),
  ),
  AccentTheme.aurora => const AppPalette(
    seed: Color(0xFF10B981),
    start: Color(0xFF10B981),
    end: Color(0xFF3B82F6),
    heroInk: Color(0xFF041F2B),
    paper: Color(0xFFF4FBF9),
    darkSurface: Color(0xFF06120F),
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
    required this.brandStart,
    required this.brandEnd,
    required this.brandInk,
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

  /// Accent gradient used by the hero, brand mark and selected controls.
  final Color brandStart;
  final Color brandEnd;

  /// Ink used on top of [brandStart] / [brandEnd].
  final Color brandInk;

  LinearGradient get brandGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandStart, brandEnd],
  );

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
    Color? brandStart,
    Color? brandEnd,
    Color? brandInk,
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
      brandStart: brandStart ?? this.brandStart,
      brandEnd: brandEnd ?? this.brandEnd,
      brandInk: brandInk ?? this.brandInk,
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
      brandStart: Color.lerp(brandStart, other.brandStart, t)!,
      brandEnd: Color.lerp(brandEnd, other.brandEnd, t)!,
      brandInk: Color.lerp(brandInk, other.brandInk, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppColors get semantic => Theme.of(this).extension<AppColors>()!;
}

AppColors _appColors(
  ColorScheme scheme,
  AppPalette palette, {
  required bool gradients,
}) {
  final dark = scheme.brightness == Brightness.dark;
  return AppColors(
    warning: dark ? const Color(0xFFF6C56B) : const Color(0xFF8A5A00),
    onWarning: dark ? const Color(0xFF3D2E00) : Colors.white,
    warningContainer: dark ? const Color(0xFF554200) : const Color(0xFFFFE2AE),
    onWarningContainer: dark
        ? const Color(0xFFFFE08F)
        : const Color(0xFF2A1B00),
    panel: dark ? const Color(0xFF1B1511) : const Color(0xFFFFF1E9),
    panelInk: dark ? const Color(0xFFFFD8C9) : const Color(0xFF7A2A12),
    charging: scheme.tertiary,
    drive: scheme.primary,
    batteryHigh: scheme.primary,
    batteryMid: scheme.tertiary,
    batteryLow: scheme.error,
    chartArea: scheme.primary.withValues(alpha: 0.14),
    success: dark ? const Color(0xFF8BD5A8) : const Color(0xFF1F6B43),
    brandStart: gradients ? palette.start : palette.seed,
    brandEnd: gradients ? palette.end : palette.seed,
    brandInk: palette.heroInk,
  );
}

/// Warm, editorial and light-first, with a matched deep theme for night rides.
/// The tangerine accent is intentional: the whole app should feel like one
/// product, not a stock Material demo.
ThemeData buildAppTheme(
  ColorScheme scheme, {
  AppPalette? palette,
  bool gradients = true,
}) {
  final accent = palette ?? paletteFor(AccentTheme.ember);
  final dark = scheme.brightness == Brightness.dark;
  Color lift(Color base, double amount) =>
      Color.lerp(base, Colors.white, amount)!;
  final darkBase = accent.darkSurface;
  final s = dark
      ? scheme.copyWith(
          surface: darkBase,
          onSurface: const Color(0xFFF4ECE6),
          surfaceContainerLowest: Color.lerp(darkBase, Colors.black, 0.35)!,
          surfaceContainerLow: lift(darkBase, 0.05),
          surfaceContainer: lift(darkBase, 0.09),
          surfaceContainerHigh: lift(darkBase, 0.14),
          surfaceContainerHighest: lift(darkBase, 0.19),
          onSurfaceVariant: const Color(0xFFC3B4A9),
          outline: const Color(0xFF8D7C70),
          outlineVariant: lift(darkBase, 0.22),
          inverseSurface: const Color(0xFFF4ECE6),
          onInverseSurface: const Color(0xFF2A221D),
        )
      : scheme.copyWith(
          surface: accent.paper,
          onSurface: const Color(0xFF20140F),
          surfaceContainerLowest: const Color(0xFFFFFFFF),
          surfaceContainerLow: const Color(0xFFFFFDFA),
          surfaceContainer: const Color(0xFFF4EDE5),
          surfaceContainerHigh: const Color(0xFFEDE4DA),
          surfaceContainerHighest: const Color(0xFFE5D9CC),
          onSurfaceVariant: const Color(0xFF6E6259),
          outline: const Color(0xFF9B8B7D),
          outlineVariant: const Color(0xFFE6DACE),
          inverseSurface: const Color(0xFF2A221D),
          onInverseSurface: const Color(0xFFF8F1EA),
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
  final colors = _appColors(s, accent, gradients: gradients);

  return base.copyWith(
    textTheme: textTheme,
    extensions: [colors],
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

/// A value + unit pair baseline-aligned, with graceful truncation.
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
      return Text(value, style: valueStyle);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          fit: FlexFit.loose,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          ),
        ),
        SizedBox(width: spacing),
        Flexible(
          fit: FlexFit.loose,
          child: Text(
            unit!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: unitStyle,
          ),
        ),
      ],
    );
  }
}
