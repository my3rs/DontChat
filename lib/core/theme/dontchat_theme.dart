import 'package:material_ui/material_ui.dart';

import 'dontchat_colors.dart';

/// M3E (Material 3 Expressive) motion curves, typography, elevation & geometry
/// tokens aligned with design/index.html.
abstract final class DontChatTokens {
  // Spacing scale
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 20;
  static const double space2xl = 24;

  // Radii (M3E Shape Scale)
  static const double radiusPill = 999;
  static const double radiusXl = 24;
  static const double radiusMenu = 20;
  static const double radiusLg = 18;
  static const double radiusMd = 12;
  static const double radiusSm = 10;
  static const double radiusXs = 8;
  static const double radiusBadge = 6;
  static const double radius2xs = 4;

  // Layout geometry
  static const double topBarHeight = 54;
  static const double sidebarExpandedWidth = 276;
  static const double sidebarCollapsedWidth = 76;
  static const double artifactPanelWidth = 420;

  // Typography helpers
  static const List<String> monoFontFallback = [
    'SF Mono',
    'JetBrains Mono',
    'Menlo',
    'monospace',
  ];
  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle monoStyle({
    double fontSize = 12.5,
    double? height,
    FontWeight? fontWeight,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: monoFontFallback.first,
        fontFamilyFallback: monoFontFallback,
        fontSize: fontSize,
        height: height,
        fontWeight: fontWeight,
        color: color,
      );

  // Motion curves & durations (M3E Spatial / Effects scheme)
  static const Curve easeSpring = Cubic(0.38, 1.21, 0.22, 1.0);
  static const Curve easeSpatial = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve easeOut = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve segmentCurve = Cubic(0.34, 1.36, 0.22, 1.0);

  static const Curve spatialFastCurve = easeSpring;
  static const Curve spatialDefaultCurve = easeSpatial;
  static const Curve effectsCurve = easeOut;

  static const Duration fastDuration = Duration(milliseconds: 160);
  static const Duration normalDuration = Duration(milliseconds: 220);
  static const Duration segmentDuration = Duration(milliseconds: 340);

  static const Duration spatialFastDuration = Duration(milliseconds: 180);
  static const Duration spatialDefaultDuration = Duration(milliseconds: 280);
  static const Duration effectsFastDuration = Duration(milliseconds: 150);
  static const Duration effectsDefaultDuration = Duration(milliseconds: 200);

  /// Respects OS "Reduce Motion" preference (`MediaQuery.disableAnimationsOf`).
  static Duration duration(BuildContext context, Duration base) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : base;

  // Bento elevation presets
  static List<BoxShadow> cardShadow(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return [
      BoxShadow(
        color: isDark
            ? DontChatColors.dark.cardShadowColor
            : DontChatColors.light.cardShadowColor,
        blurRadius: isDark ? 18 : 16,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static List<BoxShadow> popoverShadow(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return [
      BoxShadow(
        color: isDark
            ? DontChatColors.dark.popoverShadowColor
            : DontChatColors.light.popoverShadowColor,
        blurRadius: isDark ? 40 : 32,
        offset: Offset(0, isDark ? 16 : 12),
      ),
    ];
  }
}

abstract final class DontChatTheme {
  static ThemeData light() => _build(Brightness.light, DontChatColors.light);

  static ThemeData dark() => _build(Brightness.dark, DontChatColors.dark);

  static ThemeData _build(Brightness brightness, DontChatColors dc) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: dc.accent,
      brightness: brightness,
      primary: dc.accent,
      onPrimary: dc.onAccent,
      surface: dc.cardBg,
      error: dc.danger,
      onError: Colors.white,
    ).copyWith(
      onPrimary: Colors.white,
      primaryContainer: dc.accentSoft,
      onPrimaryContainer: dc.accentFg,
      surfaceContainerLowest: isDark ? dc.canvasBg : dc.cardBg,
      surfaceContainerLow: isDark ? dc.sidebarBg : dc.canvasBg,
      surfaceContainer: isDark ? dc.cardBg : dc.slotBg,
      surfaceContainerHigh: isDark ? dc.slotBg : dc.sidebarBg,
      surfaceContainerHighest: isDark ? dc.slotHover : dc.avatarSlot,
      errorContainer: dc.dangerBg,
      onErrorContainer: dc.dangerFg,
      scrim: dc.scrim,
      outline: dc.divider,
      outlineVariant: dc.dividerSoft,
      onSurface: dc.textPrimary,
      onSurfaceVariant: dc.textSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: dc.canvasBg,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: dc.slotHover.withValues(alpha: 0.65),
      dividerColor: dc.divider,
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: dc.accent.withValues(alpha: 0.22),
        cursorColor: dc.accent,
      ),
      fontFamilyFallback: const [
        '.AppleSystemUIFont',
        'PingFang SC',
        'SF Pro Text',
        'Inter',
        'Helvetica Neue',
      ],
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 22,
          height: 1.32,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.44,
          color: dc.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 19,
          height: 1.32,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.38,
          color: dc.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          height: 1.32,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.36,
          color: dc.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          height: 1.32,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
          color: dc.textPrimary,
        ),
        titleSmall: TextStyle(
          fontSize: 13.5,
          height: 1.32,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
        ),
        bodyLarge: TextStyle(fontSize: 15, height: 1.6, color: dc.textPrimary),
        bodyMedium: TextStyle(fontSize: 14, height: 1.6, color: dc.textPrimary),
        bodySmall: TextStyle(
          fontSize: 12.5,
          height: 1.5,
          color: dc.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 13,
          height: 1.25,
          fontWeight: FontWeight.w500,
          color: dc.textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          height: 1.25,
          fontWeight: FontWeight.w500,
          color: dc.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          height: 1.25,
          fontWeight: FontWeight.w500,
          color: dc.textMuted,
        ),
      ),
      cardTheme: CardThemeData(
        color: dc.cardBg,
        elevation: isDark ? 0 : 1,
        shadowColor: dc.cardShadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
          side: isDark ? BorderSide(color: dc.dividerSoft) : BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dc.cardBg,
        elevation: isDark ? 0 : 8,
        shadowColor: dc.popoverShadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DontChatTokens.radiusXl),
          side: isDark ? BorderSide(color: dc.dividerSoft) : BorderSide.none,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: dc.divider,
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        decoration: BoxDecoration(
          color: dc.codeBg,
          borderRadius: BorderRadius.circular(DontChatTokens.radiusXs),
          border: Border.all(color: dc.divider),
          boxShadow: DontChatTokens.popoverShadow(brightness),
        ),
        textStyle: TextStyle(fontSize: 12, height: 1.25, color: dc.codeFg),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(5),
        radius: const Radius.circular(DontChatTokens.radiusPill),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) {
            return dc.textMuted.withValues(alpha: 0.55);
          }
          return dc.textMuted.withValues(alpha: 0.25);
        }),
      ),
      extensions: [dc],
    );
  }
}
