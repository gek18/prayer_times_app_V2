import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

@immutable
class SalatPalette {
  const SalatPalette({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentText,
    required this.accentContent,
    required this.dawn,
    required this.dusk,
    required this.timelinePast,
    required this.timelineFuture,
    required this.line,
    required this.outline,
    required this.glassFill,
    required this.glassBorder,
    required this.shadow,
    required this.focus,
  });

  static const dark = SalatPalette(
    background: Color(0xFF0E1721),
    surface: Color(0xFF16222F),
    surfaceRaised: Color(0xFF1F2E3F),
    text: Color(0xFFF5F2EE),
    textSecondary: Color(0xFFAEBACA),
    textMuted: Color(0xFF8C9BAE),
    accent: Color(0xFFFFBE8C),
    accentText: Color(0xFFFFBE8C),
    accentContent: Color(0xFF1B1209),
    dawn: Color(0xFFFFBE8C),
    dusk: Color(0xFFB8A9F2),
    timelinePast: Color(0xFF8C9BAE),
    timelineFuture: Color(0xFFB8A9F2),
    line: Color(0xFF2C3C4E),
    outline: Color(0xFF6B7D93),
    glassFill: Color(0xCC16222F),
    glassBorder: Color(0x24FFFFFF),
    shadow: Color(0x66000000),
    focus: Color(0xFFFFBE8C),
  );

  static const light = SalatPalette(
    background: Color(0xFFF3F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFE9EDF4),
    text: Color(0xFF0E1721),
    textSecondary: Color(0xFF46556A),
    textMuted: Color(0xFF5A6A82),
    accent: Color(0xFFF6A35E),
    accentText: Color(0xFF9A3F0B),
    accentContent: Color(0xFF1B1209),
    dawn: Color(0xFFE8893F),
    dusk: Color(0xFF7C69D6),
    timelinePast: Color(0xFF5A6A82),
    timelineFuture: Color(0xFF7C69D6),
    line: Color(0xFFD5DCE7),
    outline: Color(0xFF77879D),
    glassFill: Color(0xF2FFF0E3),
    glassBorder: Color(0xFFEBCFB6),
    shadow: Color(0x240E1721),
    focus: Color(0xFF9A3F0B),
  );

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentText;
  final Color accentContent;
  final Color dawn;
  final Color dusk;
  final Color timelinePast;
  final Color timelineFuture;
  final Color line;
  final Color outline;
  final Color glassFill;
  final Color glassBorder;
  final Color shadow;
  final Color focus;

  SalatPalette lerp(SalatPalette other, double t) => SalatPalette(
        background: Color.lerp(background, other.background, t)!,
        surface: Color.lerp(surface, other.surface, t)!,
        surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
        text: Color.lerp(text, other.text, t)!,
        textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
        textMuted: Color.lerp(textMuted, other.textMuted, t)!,
        accent: Color.lerp(accent, other.accent, t)!,
        accentText: Color.lerp(accentText, other.accentText, t)!,
        accentContent: Color.lerp(accentContent, other.accentContent, t)!,
        dawn: Color.lerp(dawn, other.dawn, t)!,
        dusk: Color.lerp(dusk, other.dusk, t)!,
        timelinePast: Color.lerp(timelinePast, other.timelinePast, t)!,
        timelineFuture: Color.lerp(timelineFuture, other.timelineFuture, t)!,
        line: Color.lerp(line, other.line, t)!,
        outline: Color.lerp(outline, other.outline, t)!,
        glassFill: Color.lerp(glassFill, other.glassFill, t)!,
        glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
        shadow: Color.lerp(shadow, other.shadow, t)!,
        focus: Color.lerp(focus, other.focus, t)!,
      );
}

@immutable
class SalatDesignTokens extends ThemeExtension<SalatDesignTokens> {
  const SalatDesignTokens({required this.palette});

  static const dark = SalatDesignTokens(palette: SalatPalette.dark);
  static const light = SalatDesignTokens(palette: SalatPalette.light);

  final SalatPalette palette;

  double get space1 => 4;
  double get space2 => 8;
  double get space3 => 12;
  double get space4 => 16;
  double get space5 => 20;
  double get space6 => 24;
  double get space8 => 32;
  double get space10 => 40;

  double get radiusControl => 16;
  double get radiusHero => 24;
  double get minimumHitTarget => 48;
  double get heroBlur => 12;
  double get timelineTrackWidth => 2;
  double get timelineTrackInset => 11;
  double get timelineMarkerExtent => 24;
  double get timelinePastMarker => 12;
  double get timelineFutureMarker => 16;
  double get timelineCurrentMarker => 20;
  double get heroThreadHeight => 4;
  double get iconSmall => 18;
  double get iconRegular => 22;
  double get heroMaxWidth => 440;
  double get homeMaxWidth => 1120;
  double get contentMaxWidth => 560;

  Duration get pressDuration => const Duration(milliseconds: 110);

  TextStyle get pageTitle => GoogleFonts.tajawal(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get cityName => GoogleFonts.tajawal(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get sectionTitle => GoogleFonts.tajawal(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: palette.textSecondary,
      );

  TextStyle get actionLabel => GoogleFonts.tajawal(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get heroKicker => GoogleFonts.tajawal(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      );

  TextStyle get heroEvent => GoogleFonts.tajawal(
        fontSize: 40,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get heroEventCompact => GoogleFonts.tajawal(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get heroTime => GoogleFonts.robotoMono(
        fontSize: 52,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get heroTimeCompact => GoogleFonts.robotoMono(
        fontSize: 40,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get countdownCompact => GoogleFonts.robotoMono(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: palette.accentText,
      );

  TextStyle get countdownRegular => GoogleFonts.robotoMono(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: palette.accentText,
      );

  TextStyle get prayerTime => GoogleFonts.robotoMono(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: palette.text,
      );

  TextStyle get body => GoogleFonts.tajawal(
        fontSize: 16,
        color: palette.text,
      );

  TextStyle get bodySmall => GoogleFonts.tajawal(
        fontSize: 14,
        color: palette.textSecondary,
      );

  TextStyle get labelSmall => GoogleFonts.tajawal(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.textMuted,
      );

  @override
  SalatDesignTokens copyWith({SalatPalette? palette}) =>
      SalatDesignTokens(palette: palette ?? this.palette);

  @override
  SalatDesignTokens lerp(ThemeExtension<SalatDesignTokens>? other, double t) {
    if (other is! SalatDesignTokens) return this;
    return SalatDesignTokens(palette: palette.lerp(other.palette, t));
  }
}

extension SalatTokensContext on BuildContext {
  SalatDesignTokens get salatTokens =>
      Theme.of(this).extension<SalatDesignTokens>() ?? SalatDesignTokens.dark;
}

TextStyle salatTextStyle(BuildContext context, TextStyle style) =>
    MediaQuery.boldTextOf(context)
        ? style.copyWith(fontWeight: FontWeight.w700)
        : style;
