import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'recipy_colors.dart';

/// Defines the app-wide Material 3 themes for Recipy.
///
/// Design choices:
/// - Colour palette is sourced from [RecipyColors] (sage-mint direction).
///   The light and dark themes are built by the same [_build] method from a
///   [RecipyPalette], so they can't drift apart; the palette is also stored
///   in the theme so widgets can read it with `context.palette`.
/// - Typography uses Geist (body/UI) from Google Fonts, as specified in BRAND.md.
/// - [CardTheme] uses a slightly elevated tonal surface so cards pop without
///   heavy shadows on white backgrounds.
/// - [AppBarTheme] pins a paper-coloured bar with a larger title.
/// - [ChipTheme] reduces padding so tag chips read as labels, not buttons.
class AppTheme {
  /// Light theme: the brand palette from BRAND.md.
  static ThemeData get light =>
      _build(Brightness.light, RecipyPalette.light);

  /// Dark theme: the same structure with [RecipyPalette.dark].
  static ThemeData get dark => _build(Brightness.dark, RecipyPalette.dark);

  /// Builds a full theme for [brightness] from the colours in [palette].
  ///
  /// [RecipyColors.accent] and [RecipyColors.paperHi] (as light text on the
  /// accent) are the same in both themes; everything else comes from
  /// [palette].
  static ThemeData _build(Brightness brightness, RecipyPalette palette) {
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: RecipyColors.accent,
      brightness: brightness,
    );
    // Apply Geist as the base font for all text styles, then layer our
    // custom overrides on top.
    final geistBase = base.copyWith(
      textTheme: GoogleFonts.geistTextTheme(base.textTheme).apply(
        bodyColor: palette.ink,
        displayColor: palette.ink,
      ),
    );
    return geistBase.copyWith(
      extensions: [palette],
      scaffoldBackgroundColor: palette.paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: RecipyColors.accent,
        primary: RecipyColors.accent,
        onPrimary: RecipyColors.paperHi,
        secondary: palette.accent2,
        surface: palette.surface,
        onSurface: palette.ink,
        onSurfaceVariant: palette.inkSoft,
        outline: palette.rule,
        brightness: brightness,
      ),
      textTheme: _textTheme(geistBase.textTheme, palette),
      appBarTheme: _appBarTheme(geistBase, palette),
      cardTheme: _cardTheme(palette),
      chipTheme: _chipTheme(geistBase, palette),
      dividerColor: palette.rule,
      // Pill-shaped elevated buttons — accent green fill, paper-tinted text.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: RecipyColors.accent,
          foregroundColor: RecipyColors.paperHi,
          minimumSize: const Size.fromHeight(54),
          shape: const StadiumBorder(),
          elevation: 0,
        ),
      ),
      // FAB matches the accent button style, fully circular.
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: RecipyColors.accent,
        foregroundColor: RecipyColors.paperHi,
        shape: CircleBorder(),
      ),
      // Input fields use the elevated paper surface as fill.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.paperHi,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        hintStyle: TextStyle(
          color: palette.inkSoft.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sub-theme builders
  // ---------------------------------------------------------------------------

  /// Applies Recipy-specific type scale overrides on top of the Geist base.
  ///
  /// - [titleLarge]: recipe titles — 28 px, medium weight, tight leading.
  /// - [labelSmall]: section eyebrows — spaced caps in accent green (BRAND.md §6).
  /// - [bodyMedium] / [bodySmall]: general body copy with comfortable line-height.
  static TextTheme _textTheme(TextTheme base, RecipyPalette palette) =>
      base.copyWith(
        displaySmall: base.displaySmall?.copyWith(
          letterSpacing: -0.5,
          fontWeight: FontWeight.w700,
        ),
        headlineMedium: base.headlineMedium?.copyWith(
          letterSpacing: -0.3,
          fontWeight: FontWeight.w700,
        ),
        // Used for recipe titles on the detail screen.
        titleLarge: base.titleLarge?.copyWith(
          fontSize: 28,
          height: 1.1,
          fontWeight: FontWeight.w500,
          color: palette.ink,
        ),
        titleMedium: base.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        // Eyebrow labels above card sections (e.g. "INGREDIENTS", "METHOD").
        // Wide letter-spacing and accent colour per BRAND.md §6.
        labelSmall: base.labelSmall?.copyWith(
          fontSize: 10.5,
          letterSpacing: 2.5,
          fontWeight: FontWeight.w700,
          color: RecipyColors.accent,
        ),
        bodyMedium: base.bodyMedium?.copyWith(
          fontSize: 13,
          height: 1.5,
          color: palette.ink,
        ),
        bodySmall: base.bodySmall?.copyWith(
          fontSize: 11,
          color: palette.inkSoft,
        ),
      );

  /// AppBar with paper background, zero resting elevation.
  ///
  /// Uses the palette's paper colour so the bar blends with the scaffold
  /// background on screens that don't have a hero image behind the app bar.
  static AppBarTheme _appBarTheme(ThemeData base, RecipyPalette palette) =>
      AppBarTheme(
        backgroundColor: palette.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 2,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: RecipyColors.accent,
          fontWeight: FontWeight.w800,
          fontSize: 22,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: palette.ink),
      );

  /// Cards with rounded 18 px corners.  [clipBehavior] is set to
  /// [Clip.antiAlias] so child images respect the border radius without
  /// needing an extra ClipRRect wrapper in every card widget.
  static CardThemeData _cardTheme(RecipyPalette palette) => CardThemeData(
        color: palette.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      );

  /// Compact chips so tag lists read as labels rather than interactive buttons.
  static ChipThemeData _chipTheme(ThemeData base, RecipyPalette palette) =>
      ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: base.colorScheme.outlineVariant,
            width: 0.5,
          ),
        ),
        backgroundColor: palette.soft,
      );
}
