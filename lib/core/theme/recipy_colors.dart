import 'package:flutter/material.dart';

/// Recipy brand palette — Mint / sage green direction.
///
/// All colours are defined as plain [Color] constants so they can be
/// referenced in both widget code and [ThemeData] without a [BuildContext].
///
/// These are the **light theme** values. Colours that change in the dark
/// theme (backgrounds, text, borders, tints) must be read through
/// `context.palette` (see [RecipyPalette]) so they follow the chosen theme.
/// Use the constants here directly only for colours that are the same in
/// both themes: [accent], and [paperHi] as light text on an accent fill.
///
/// Usage: `RecipyColors.accent` — no instance needed.
class RecipyColors {
  RecipyColors._(); // prevent instantiation

  /// Page / scaffold background — warm off-white.
  static const Color paper = Color(0xFFF4F6EE);

  /// Elevated surface background — slightly lighter than [paper].
  /// Used for icon tiles, input fills, and the AppBar.
  static const Color paperHi = Color(0xFFFBFCF4);

  /// Card surface — pure white, sits above [paper] with a soft shadow.
  static const Color surface = Color(0xFFFFFFFF);

  /// Primary text — near-black with a green undertone.
  static const Color ink = Color(0xFF0F1F18);

  /// Secondary / supporting text — muted mid-green.
  static const Color inkSoft = Color(0xFF52685D);

  /// Dividers and border strokes — light sage.
  static const Color rule = Color(0xFFDEE5D2);

  /// Primary accent — the Recipy green used on buttons, the wordmark, and
  /// the chef hat icon.
  static const Color accent = Color(0xFF73A14A);

  /// Dark accent — hat band, subtitles, headings, and selected states.
  static const Color accent2 = Color(0xFF3C5B22);

  /// Sage tint — chip backgrounds and icon backdrop discs.
  static const Color soft = Color(0xFFE1ECCB);
}

/// The colours that differ between the light and the dark theme.
///
/// Stored in [ThemeData.extensions], so widgets read the right set for the
/// active theme with `context.palette.ink` instead of `RecipyColors.ink`.
/// [light] uses the brand values from [RecipyColors]; [dark] keeps the same
/// sage-green character on dark green-black backgrounds (see BRAND.md).
@immutable
class RecipyPalette extends ThemeExtension<RecipyPalette> {
  /// Page / scaffold and app bar background.
  final Color paper;

  /// Slightly raised surface: input fills.
  final Color paperHi;

  /// Card surface.
  final Color surface;

  /// Primary text.
  final Color ink;

  /// Secondary / supporting text and icons.
  final Color inkSoft;

  /// Dividers and borders.
  final Color rule;

  /// Sage tint: tag chips, placeholders, highlighted rows.
  final Color soft;

  /// Dark accent for headings and text on [soft]; lighter in the dark theme
  /// so it stays readable there.
  final Color accent2;

  /// Creates a palette; use [light] or [dark].
  const RecipyPalette({
    required this.paper,
    required this.paperHi,
    required this.surface,
    required this.ink,
    required this.inkSoft,
    required this.rule,
    required this.soft,
    required this.accent2,
  });

  /// The brand palette from BRAND.md.
  static const light = RecipyPalette(
    paper: RecipyColors.paper,
    paperHi: RecipyColors.paperHi,
    surface: RecipyColors.surface,
    ink: RecipyColors.ink,
    inkSoft: RecipyColors.inkSoft,
    rule: RecipyColors.rule,
    soft: RecipyColors.soft,
    accent2: RecipyColors.accent2,
  );

  /// Dark counterpart: green-black backgrounds, sage-white text.
  static const dark = RecipyPalette(
    paper: Color(0xFF111915),
    paperHi: Color(0xFF1A241E),
    surface: Color(0xFF1C2720),
    ink: Color(0xFFE3EBDE),
    inkSoft: Color(0xFFA2B4A8),
    rule: Color(0xFF33433A),
    soft: Color(0xFF2A3A24),
    accent2: Color(0xFFB4D392),
  );

  @override
  RecipyPalette copyWith({
    Color? paper,
    Color? paperHi,
    Color? surface,
    Color? ink,
    Color? inkSoft,
    Color? rule,
    Color? soft,
    Color? accent2,
  }) =>
      RecipyPalette(
        paper: paper ?? this.paper,
        paperHi: paperHi ?? this.paperHi,
        surface: surface ?? this.surface,
        ink: ink ?? this.ink,
        inkSoft: inkSoft ?? this.inkSoft,
        rule: rule ?? this.rule,
        soft: soft ?? this.soft,
        accent2: accent2 ?? this.accent2,
      );

  /// Blends two palettes, used by Flutter's animated switch between themes.
  @override
  RecipyPalette lerp(RecipyPalette? other, double t) {
    if (other == null) return this;
    return RecipyPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      paperHi: Color.lerp(paperHi, other.paperHi, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      soft: Color.lerp(soft, other.soft, t)!,
      accent2: Color.lerp(accent2, other.accent2, t)!,
    );
  }
}

/// Shortcut for reading the active theme's [RecipyPalette].
extension RecipyPaletteContext on BuildContext {
  /// The light or dark palette, whichever theme is active.
  RecipyPalette get palette => Theme.of(this).extension<RecipyPalette>()!;
}
