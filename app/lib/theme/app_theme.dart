import 'package:material_ui/material_ui.dart';

import 'domain/brand_palette.dart';

/// Defaults used before the first public palette arrives or if it is missing.
abstract final class AppTheme {
  static const primary = Color(0xFFB97C97);
  static const accent = Color(0xFFE7BED0);
  static const light = Color(0xFFF3DCE6);
  static const background = Color(0xFFFFF8FB);
  static const champagne = Color(0xFFFBEAF1);
  static const sunset = Color(0xFFD78BAA);
  static const text = Color(0xFF4A383F);

  static ThemeData get lightTheme => fromPalette(null);

  static ThemeData fromPalette(BrandPalette? palette) {
    Color resolve(int? value, Color fallback) =>
        value == null ? fallback : Color(value);
    final primary = resolve(palette?.primary, AppTheme.primary);
    final accent = resolve(palette?.accent, AppTheme.accent);
    final background = resolve(palette?.background, AppTheme.background);
    final light = resolve(palette?.light, AppTheme.light);
    final champagne = resolve(
      palette?.card,
      palette == null ? AppTheme.champagne : background,
    );
    final sunset = resolve(palette?.action, AppTheme.sunset);
    final text = resolve(palette?.text, AppTheme.text);
    Color foreground(Color surface) {
      final l = surface.computeLuminance();
      final t = text.computeLuminance();
      final contrast = l > t
          ? (l + 0.05) / (t + 0.05)
          : (t + 0.05) / (l + 0.05);
      if (contrast >= 4.5) return text;
      return l > 0.179 ? Colors.black : Colors.white;
    }

    final scheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: primary,
          onPrimary: foreground(primary),
          primaryContainer: light,
          onPrimaryContainer: foreground(light),
          secondary: sunset,
          onSecondary: foreground(sunset),
          secondaryContainer: accent,
          onSecondaryContainer: foreground(accent),
          tertiary: text,
          onTertiary: background,
          surface: background,
          onSurface: foreground(background),
          onSurfaceVariant: foreground(champagne),
          surfaceContainer: champagne,
          surfaceContainerHighest: champagne,
          surfaceContainerLow: background,
          outline: Color.alphaBlend(text.withAlpha(155), background),
          outlineVariant: light,
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      cardColor: champagne,
      appBarTheme: AppBarTheme(
        backgroundColor: champagne,
        foregroundColor: scheme.onSurfaceVariant,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: champagne,
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: text, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: sunset,
          foregroundColor: scheme.onSecondary,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      iconTheme: IconThemeData(color: text),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: text),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: text,
        selectionColor: accent,
        selectionHandleColor: text,
      ),
    );
  }
}
