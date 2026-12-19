// Tests the search scopes of the recipe list and the list of all tags.

import 'package:flutter_test/flutter_test.dart';
import 'package:recipy/features/recipes/domain/ingredient_group.dart';
import 'package:recipy/features/recipes/domain/recipe.dart';
import 'package:recipy/features/recipes/domain/recipe_search.dart';

void main() {
  /// A recipe whose name, description, ingredient and tag each contain a
  /// different word, so every scope can be checked separately.
  Recipe recipe({List<String> tags = const ['Vegetariano']}) => Recipe(
        title: 'Pasta e fagioli',
        description: 'Ricetta della nonna',
        ingredientGroups: [
          IngredientGroup.unnamed(const ['200 g di borlotti'])
        ],
        steps: const [],
        tags: tags,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  test('each scope only looks in its own field', () {
    final r = recipe();
    // Name
    expect(recipeMatches(r, 'PASTA', SearchScope.name), isTrue);
    expect(recipeMatches(r, 'borlotti', SearchScope.name), isFalse);
    // Ingredients
    expect(recipeMatches(r, 'borlotti', SearchScope.ingredients), isTrue);
    expect(recipeMatches(r, 'pasta', SearchScope.ingredients), isFalse);
    // Tags
    expect(recipeMatches(r, 'veget', SearchScope.tags), isTrue);
    expect(recipeMatches(r, 'pasta', SearchScope.tags), isFalse);
  });

  test('"all" looks everywhere, including the description', () {
    final r = recipe();
    for (final q in ['pasta', 'nonna', 'borlotti', 'vegetariano']) {
      expect(recipeMatches(r, q, SearchScope.all), isTrue, reason: q);
    }
    expect(recipeMatches(r, 'pollo', SearchScope.all), isFalse);
  });

  test('an empty query matches everything', () {
    expect(recipeMatches(recipe(), '  ', SearchScope.tags), isTrue);
  });

  test('allTags lists each tag once, sorted, ignoring case', () {
    final tags = allTags([
      recipe(tags: ['veloce', 'Vegetariano']),
      recipe(tags: ['vegetariano', 'Antipasto', ' ']),
    ]);
    expect(tags, ['Antipasto', 'Vegetariano', 'veloce']);
  });
}
