import 'package:material_ui/material_ui.dart';

/// 1:1 Flutter ThemeExtension mapping of the 4-level macOS Bento palette
/// defined in design/index.html.
@immutable
class DontChatColors extends ThemeExtension<DontChatColors> {
  const DontChatColors({
    required this.sidebarBg,
    required this.sidebarSelected,
    required this.sidebarHover,
    required this.canvasBg,
    required this.cardBg,
    required this.slotBg,
    required this.slotHover,
    required this.avatarSlot,
    required this.divider,
    required this.dividerSoft,
    required this.accent,
    required this.accentFg,
    required this.accentSoft,
    required this.accentGlow,
    required this.onAccent,
    required this.successBg,
    required this.successFg,
    required this.successDot,
    required this.warningBg,
    required this.warningFg,
    required this.warningDot,
    required this.danger,
    required this.dangerBg,
    required this.dangerFg,
    required this.dangerDot,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.codeBg,
    required this.codeHeader,
    required this.codeFg,
    required this.codeTextMuted,
    required this.sidebarSegmentBg,
    required this.scrim,
    required this.cardShadowColor,
    required this.popoverShadowColor,
  });

  final Color sidebarBg;
  final Color sidebarSelected;
  final Color sidebarHover;
  final Color canvasBg;
  final Color cardBg;
  final Color slotBg;
  final Color slotHover;
  final Color avatarSlot;
  final Color divider;
  final Color dividerSoft;

  final Color accent;
  final Color accentFg;
  final Color accentSoft;
  final Color accentGlow;
  final Color onAccent;
  final Color successBg;
  final Color successFg;
  final Color successDot;
  final Color warningBg;
  final Color warningFg;
  final Color warningDot;
  final Color danger;
  final Color dangerBg;
  final Color dangerFg;
  final Color dangerDot;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  final Color codeBg;
  final Color codeHeader;
  final Color codeFg;
  final Color codeTextMuted;

  final Color sidebarSegmentBg;
  final Color scrim;

  final Color cardShadowColor;
  final Color popoverShadowColor;

  static const light = DontChatColors(
    sidebarBg: Color(0xFFE3E5E8),
    sidebarSelected: Color(0xFFD3D5DA),
    sidebarHover: Color(0xFFDADCE0),
    canvasBg: Color(0xFFF2F3F5),
    cardBg: Color(0xFFFFFFFF),
    slotBg: Color(0xFFEEF0F3),
    slotHover: Color(0xFFE5E8EC),
    avatarSlot: Color(0xFFDCE0E5),
    divider: Color(0xFFD5D7DC),
    dividerSoft: Color(0xA6D5D7DC),
    accent: Color(0xFF246BFD),
    accentFg: Color(0xFF246BFD),
    accentSoft: Color(0x1C246BFD),
    accentGlow: Color(0x47246BFD),
    onAccent: Color(0xFFFFFFFF),
    successBg: Color(0xFFDDFCE0),
    successFg: Color(0xFF14532D),
    successDot: Color(0xFF22C55E),
    warningBg: Color(0xFFFEF3C7),
    warningFg: Color(0xFF92400E),
    warningDot: Color(0xFFF59E0B),
    danger: Color(0xFFE11D48),
    dangerBg: Color(0xFFFFE4E6),
    dangerFg: Color(0xFFE11D48),
    dangerDot: Color(0xFFE11D48),
    textPrimary: Color(0xFF18191C),
    textSecondary: Color(0xFF5A6068),
    textMuted: Color(0xFF666D76),
    codeBg: Color(0xFF16181D),
    codeHeader: Color(0xFF1F232B),
    codeFg: Color(0xFFE5E7EB),
    codeTextMuted: Color(0xFF9CA3AF),
    sidebarSegmentBg: Color(0x94FFFFFF),
    scrim: Color(0x5C0E1014),
    cardShadowColor: Color(0x0C000000),
    popoverShadowColor: Color(0x1F000000),
  );

  static const dark = DontChatColors(
    sidebarBg: Color(0xFF16181D),
    sidebarSelected: Color(0xFF252932),
    sidebarHover: Color(0xFF1E222A),
    canvasBg: Color(0xFF0E1014),
    cardBg: Color(0xFF1C1F26),
    slotBg: Color(0xFF262A34),
    slotHover: Color(0xFF2E3340),
    avatarSlot: Color(0xFF323744),
    divider: Color(0xFF262932),
    dividerSoft: Color(0xD9262932),
    accent: Color(0xFF246BFD),
    accentFg: Color(0xFF5B95FF),
    accentSoft: Color(0x24246BFD),
    accentGlow: Color(0x47246BFD),
    onAccent: Color(0xFFFFFFFF),
    successBg: Color(0xFF163826),
    successFg: Color(0xFF86EFAC),
    successDot: Color(0xFF22C55E),
    warningBg: Color(0xFF3B2F14),
    warningFg: Color(0xFFFCD34D),
    warningDot: Color(0xFFF59E0B),
    danger: Color(0xFFE11D48),
    dangerBg: Color(0xFF3F1722),
    dangerFg: Color(0xFFFB7185),
    dangerDot: Color(0xFFFB7185),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFF9CA3AF),
    textMuted: Color(0xFF8B93A1),
    codeBg: Color(0xFF111318),
    codeHeader: Color(0xFF191C24),
    codeFg: Color(0xFFE5E7EB),
    codeTextMuted: Color(0xFF9CA3AF),
    sidebarSegmentBg: Color(0xFF262A34),
    scrim: Color(0x80000000),
    cardShadowColor: Color(0x47000000),
    popoverShadowColor: Color(0x80000000),
  );

  @override
  DontChatColors copyWith({
    Color? sidebarBg,
    Color? sidebarSelected,
    Color? sidebarHover,
    Color? canvasBg,
    Color? cardBg,
    Color? slotBg,
    Color? slotHover,
    Color? avatarSlot,
    Color? divider,
    Color? dividerSoft,
    Color? accent,
    Color? accentFg,
    Color? accentSoft,
    Color? accentGlow,
    Color? onAccent,
    Color? successBg,
    Color? successFg,
    Color? successDot,
    Color? warningBg,
    Color? warningFg,
    Color? warningDot,
    Color? danger,
    Color? dangerBg,
    Color? dangerFg,
    Color? dangerDot,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? codeBg,
    Color? codeHeader,
    Color? codeFg,
    Color? codeTextMuted,
    Color? sidebarSegmentBg,
    Color? scrim,
    Color? cardShadowColor,
    Color? popoverShadowColor,
  }) {
    return DontChatColors(
      sidebarBg: sidebarBg ?? this.sidebarBg,
      sidebarSelected: sidebarSelected ?? this.sidebarSelected,
      sidebarHover: sidebarHover ?? this.sidebarHover,
      canvasBg: canvasBg ?? this.canvasBg,
      cardBg: cardBg ?? this.cardBg,
      slotBg: slotBg ?? this.slotBg,
      slotHover: slotHover ?? this.slotHover,
      avatarSlot: avatarSlot ?? this.avatarSlot,
      divider: divider ?? this.divider,
      dividerSoft: dividerSoft ?? this.dividerSoft,
      accent: accent ?? this.accent,
      accentFg: accentFg ?? this.accentFg,
      accentSoft: accentSoft ?? this.accentSoft,
      accentGlow: accentGlow ?? this.accentGlow,
      onAccent: onAccent ?? this.onAccent,
      successBg: successBg ?? this.successBg,
      successFg: successFg ?? this.successFg,
      successDot: successDot ?? this.successDot,
      warningBg: warningBg ?? this.warningBg,
      warningFg: warningFg ?? this.warningFg,
      warningDot: warningDot ?? this.warningDot,
      danger: danger ?? this.danger,
      dangerBg: dangerBg ?? this.dangerBg,
      dangerFg: dangerFg ?? this.dangerFg,
      dangerDot: dangerDot ?? this.dangerDot,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      codeBg: codeBg ?? this.codeBg,
      codeHeader: codeHeader ?? this.codeHeader,
      codeFg: codeFg ?? this.codeFg,
      codeTextMuted: codeTextMuted ?? this.codeTextMuted,
      sidebarSegmentBg: sidebarSegmentBg ?? this.sidebarSegmentBg,
      scrim: scrim ?? this.scrim,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
      popoverShadowColor: popoverShadowColor ?? this.popoverShadowColor,
    );
  }

  @override
  DontChatColors lerp(ThemeExtension<DontChatColors>? other, double t) {
    if (other is! DontChatColors) return this;
    return DontChatColors(
      sidebarBg: Color.lerp(sidebarBg, other.sidebarBg, t)!,
      sidebarSelected: Color.lerp(sidebarSelected, other.sidebarSelected, t)!,
      sidebarHover: Color.lerp(sidebarHover, other.sidebarHover, t)!,
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      slotBg: Color.lerp(slotBg, other.slotBg, t)!,
      slotHover: Color.lerp(slotHover, other.slotHover, t)!,
      avatarSlot: Color.lerp(avatarSlot, other.avatarSlot, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      dividerSoft: Color.lerp(dividerSoft, other.dividerSoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentFg: Color.lerp(accentFg, other.accentFg, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentGlow: Color.lerp(accentGlow, other.accentGlow, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      successFg: Color.lerp(successFg, other.successFg, t)!,
      successDot: Color.lerp(successDot, other.successDot, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      warningFg: Color.lerp(warningFg, other.warningFg, t)!,
      warningDot: Color.lerp(warningDot, other.warningDot, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerBg: Color.lerp(dangerBg, other.dangerBg, t)!,
      dangerFg: Color.lerp(dangerFg, other.dangerFg, t)!,
      dangerDot: Color.lerp(dangerDot, other.dangerDot, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      codeBg: Color.lerp(codeBg, other.codeBg, t)!,
      codeHeader: Color.lerp(codeHeader, other.codeHeader, t)!,
      codeFg: Color.lerp(codeFg, other.codeFg, t)!,
      codeTextMuted: Color.lerp(codeTextMuted, other.codeTextMuted, t)!,
      sidebarSegmentBg: Color.lerp(sidebarSegmentBg, other.sidebarSegmentBg, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      cardShadowColor: Color.lerp(cardShadowColor, other.cardShadowColor, t)!,
      popoverShadowColor: Color.lerp(popoverShadowColor, other.popoverShadowColor, t)!,
    );
  }
}

extension DontChatThemeContext on BuildContext {
  DontChatColors get dc =>
      Theme.of(this).extension<DontChatColors>() ?? DontChatColors.light;

  TextTheme get dcText => Theme.of(this).textTheme;
}
