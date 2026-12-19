import 'dart:io';

import 'package:flutter/material.dart';
import '../../domain/recipe.dart';
import '../../../../l10n/app_localizations.dart';

/// A single-row list tile for the recipe list view.
///
/// Shows the recipe title on the first line and a compact metadata row
/// (prep time · servings · first two tags) on the second line, with a small
/// photo thumbnail on the right.
/// Tapping anywhere calls [onTap]; long-pressing calls [onLongPress].
/// When [isSelected] is true a green overlay and a checkmark are shown,
/// mirroring the selection state of [RecipeCard] in grid view.
class RecipeListTile extends StatelessWidget {
  final Recipe recipe;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isSelected;

  const RecipeListTile({
    super.key,
    required this.recipe,
    required this.onTap,
    this.onLongPress,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;

    // Build the subtitle string: "20 min · 4 servings · pasta, quick"
    final parts = <String>[
      if (recipe.prepTimeMinutes > 0)
        l10n.cardPrepTime(recipe.prepTimeMinutes),
      if (recipe.servings > 0) l10n.cardServings(recipe.servings),
      ...recipe.tags.take(2),
    ];
    final subtitle = parts.join(' · ');

    return Stack(
      children: [
        // The tile itself — Material so InkWell ripple clips correctly.
        Material(
          color: isSelected
              ? colorScheme.primary.withValues(alpha: 0.12)
              : colorScheme.surface,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox(
              height: _rowHeight,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      // Centred vertically so the text isn't pressed
                      // against the top edge of the row.
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recipe.title,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Checkmark shown only during selection mode.
                  if (isSelected)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: colorScheme.primary,
                        child: const Icon(
                          Icons.check,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  const SizedBox(width: 12),
                  _Thumbnail(recipe: recipe),
                ],
              ),
            ),
          ),
        ),
        ),

        // Thin divider at the bottom of each row, matching standard list UX.
        const Positioned(
          left: 16,
          right: 0,
          bottom: 0,
          child: Divider(height: 1, thickness: 0.5),
        ),
      ],
    );
  }
}

/// Height of one row: 84 px, about 30% taller than the original 64 px, to
/// make room for the photo thumbnail.
const double _rowHeight = 84;

/// Side of the square photo thumbnail, leaving 10 px above and below it.
const double _thumbSize = 64;

/// Small square photo shown on the right of a list row.
///
/// Recipes without a photo, or whose photo file is missing, get a tinted box
/// with a dish icon instead, so every row lines up the same way.
class _Thumbnail extends StatelessWidget {
  /// The recipe whose photo is shown.
  final Recipe recipe;

  const _Thumbnail({required this.recipe});

  @override
  Widget build(BuildContext context) {
    final placeholder = _placeholder(Theme.of(context).colorScheme);
    // Decode at about twice the thumbnail's pixel size rather than the full
    // 1200 px photo: a long list of full-size photos would use a lot of
    // memory. Twice, so wide photos still fill the square when cropped.
    final cacheWidth =
        (_thumbSize * MediaQuery.devicePixelRatioOf(context) * 2).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.square(
        dimension: _thumbSize,
        child: recipe.imagePath.isEmpty
            ? placeholder
            : Image.file(
                File(recipe.imagePath),
                fit: BoxFit.cover,
                cacheWidth: cacheWidth,
                errorBuilder: (context, error, stack) => placeholder,
              ),
      ),
    );
  }

  /// Tinted box with a dish icon, matching the grid card's placeholder.
  Widget _placeholder(ColorScheme colorScheme) => ColoredBox(
        color: colorScheme.primary.withValues(alpha: 0.08),
        child: Icon(
          Icons.restaurant,
          size: 28,
          color: colorScheme.primary.withValues(alpha: 0.4),
        ),
      );
}
