import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'salat_design_tokens.dart';

/// Material defaults around the existing Solar Precision custom surfaces.
/// Geometry and interaction defaults are deliberately left to each component.
abstract final class SalatTheme {
  static ThemeData dark() => _build(Brightness.dark, SalatDesignTokens.dark);
  static ThemeData light() => _build(Brightness.light, SalatDesignTokens.light);

  static ThemeData _build(Brightness brightness, SalatDesignTokens tokens) {
    final palette = tokens.palette;
    final isDark = brightness == Brightness.dark;
    final defaults = isDark ? ThemeData.dark() : ThemeData.light();
    // Retain Material's error roles: the approved palette has no error role.
    final scheme = defaults.colorScheme.copyWith(
      brightness: brightness,
      primary: palette.accentText,
      onPrimary: isDark ? palette.accentContent : palette.surface,
      primaryContainer: palette.surfaceRaised,
      onPrimaryContainer: palette.accentText,
      secondary: palette.accentText,
      onSecondary: isDark ? palette.accentContent : palette.surface,
      secondaryContainer: palette.surfaceRaised,
      onSecondaryContainer: palette.text,
      surface: palette.surface,
      onSurface: palette.text,
      onSurfaceVariant: palette.textSecondary,
      surfaceDim: palette.background,
      surfaceBright: palette.surfaceRaised,
      surfaceContainerLowest: palette.background,
      surfaceContainerLow: palette.surface,
      surfaceContainer: palette.surface,
      surfaceContainerHigh: palette.surfaceRaised,
      surfaceContainerHighest: palette.surfaceRaised,
      outline: palette.outline,
      outlineVariant: palette.line,
      inverseSurface:
          isDark ? SalatPalette.light.surface : SalatPalette.dark.surface,
      onInverseSurface:
          isDark ? SalatPalette.light.text : SalatPalette.dark.text,
      inversePrimary:
          isDark ? SalatPalette.light.accentText : SalatPalette.dark.accentText,
      shadow: palette.shadow,
      surfaceTint: Colors.transparent,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = GoogleFonts.tajawalTextTheme(base.textTheme).apply(
      bodyColor: palette.text,
      displayColor: palette.text,
    );
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: palette.background,
      systemNavigationBarDividerColor: palette.line,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );
    final input = base.inputDecorationTheme;
    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[tokens],
      scaffoldBackgroundColor: Colors.transparent,
      primaryColor: palette.accentText,
      textTheme: text.copyWith(
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      primaryTextTheme: GoogleFonts.tajawalTextTheme(base.primaryTextTheme),
      iconTheme: base.iconTheme.copyWith(color: palette.textSecondary),
      disabledColor: palette.textMuted,
      focusColor: palette.focus.withValues(alpha: 0.16),
      dividerColor: palette.line,
      appBarTheme: AppBarThemeData(
        backgroundColor: palette.surface,
        foregroundColor: palette.text,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: overlayStyle,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        modalBackgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: palette.outline,
      ),
      inputDecorationTheme: input.copyWith(
        labelStyle: text.bodyLarge?.copyWith(color: palette.textSecondary),
        hintStyle: text.bodyLarge?.copyWith(color: palette.textMuted),
        // Let ColorScheme supply border/focus colors without overriding a
        // local InputBorder.none or an existing custom OutlineInputBorder.
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return palette.textMuted;
          return states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : palette.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.surfaceRaised;
          }
          return states.contains(WidgetState.selected)
              ? palette.accentText
              : palette.surfaceRaised;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Colors.transparent
                : palette.outline),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceRaised,
        contentTextStyle: text.bodyMedium,
        actionTextColor: palette.accentText,
        disabledActionTextColor: palette.textMuted,
      ),
      progressIndicatorTheme:
          ProgressIndicatorThemeData(color: palette.accentText),
      dividerTheme: DividerThemeData(color: palette.line),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accentText,
        selectionColor: palette.accentText.withValues(alpha: 0.24),
        selectionHandleColor: palette.accentText,
      ),
    );
  }
}
