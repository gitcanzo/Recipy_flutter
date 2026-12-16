// Tests for the data formats Recipy must keep reading forever: the SQLite
// row format, the `.recipy` JSON format (current and legacy), and recipe data
// parsed from web pages. If one of these breaks, users lose data on upgrade
// or import, so each test pins down one format.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:recipy/features/recipes/data/share_import_service.dart';
import 'package:recipy/features/recipes/domain/ingredient_group.dart';
import 'package:recipy/features/recipes/domain/recipe.dart';
import 'package:recipy/features/url_import/data/url_import_service.dart';

void main() {
  /// A recipe using every field, with two named ingredient groups.
  final sample = Recipe(
    id: 7,
    title: 'Lasagne',
    description: 'Sunday lunch',
    ingredientGroups: const [
      IngredientGroup(name: 'Béchamel', items: ['50g butter', '500ml milk']),
      IngredientGroup(name: 'Assembly', items: ['9 lasagne sheets']),
    ],
    steps: const ['Make the sauce', 'Layer and bake'],
    prepTimeMinutes: 90,
    servings: 6,
    tags: const ['pasta'],
    imagePath: '/some/device/path.jpg',
    sourceUrl: 'https://example.com/lasagne',
    notes: 'Use fresh pasta',
    isFavourite: true,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
  );

  test('JSON export round-trip keeps every shared field', () {
    final back = Recipe.fromJson(
        jsonDecode(jsonEncode(sample.toJson())) as Map<String, dynamic>);

    expect(back.title, sample.title);
    expect(back.description, sample.description);
    expect(back.ingredientGroups.map((g) => g.toJson()).toList(),
        sample.ingredientGroups.map((g) => g.toJson()).toList());
    expect(back.steps, sample.steps);
    expect(back.prepTimeMinutes, sample.prepTimeMinutes);
    expect(back.servings, sample.servings);
    expect(back.tags, sample.tags);
    expect(back.sourceUrl, sample.sourceUrl);
    expect(back.notes, sample.notes);
    expect(back.isFavourite, sample.isFavourite);
    expect(back.createdAt, sample.createdAt);
    expect(back.updatedAt, sample.updatedAt);
    // Device-specific values must never travel between devices.
    expect(back.id, 0);
    expect(back.imagePath, '');
  });

  test('SQLite row with the legacy flat ingredient list still loads', () {
    final row = sample.toSqlite()
      ..['id'] = 7
      ..['ingredients'] = jsonEncode(['200g pasta', '2 eggs']);

    final recipe = Recipe.fromSqlite(row);

    expect(recipe.ingredientGroups, hasLength(1));
    expect(recipe.ingredientGroups.single.name, '');
    expect(recipe.ingredientGroups.single.items, ['200g pasta', '2 eggs']);
  });

  test('legacy plain-JSON .recipy file (flat ingredients) still imports',
      () async {
    final legacyFile = jsonEncode([
      {
        'title': 'Carbonara',
        'ingredients': ['200g spaghetti', '2 eggs'],
        'steps': ['Cook', 'Mix'],
      }
    ]);

    final recipes = await ShareImportService()
        .parseBytesFromFile(Uint8List.fromList(utf8.encode(legacyFile)));

    expect(recipes, hasLength(1));
    expect(recipes.single.title, 'Carbonara');
    expect(recipes.single.ingredients, ['200g spaghetti', '2 eggs']);
  });

  test('JSON-LD recipe on a web page is parsed', () {
    final page = html_parser.parse('''
      <html><head><script type="application/ld+json">
      {
        "@context": "https://schema.org",
        "@type": ["Recipe"],
        "name": "Tiramisù",
        "recipeIngredient": ["250g mascarpone", "3 eggs"],
        "recipeInstructions": [
          {"@type": "HowToStep", "text": "Whip the eggs"},
          {"@type": "HowToStep", "text": "Fold in the mascarpone"}
        ],
        "prepTime": "PT30M",
        "cookTime": "PT0M",
        "recipeYield": "6"
      }
      </script></head><body></body></html>
    ''');

    final recipe =
        UrlImportService().tryJsonLd(page, 'https://example.com/tiramisu');

    expect(recipe, isNotNull);
    expect(recipe!.title, 'Tiramisù');
    expect(recipe.ingredients, ['250g mascarpone', '3 eggs']);
    expect(recipe.steps, ['Whip the eggs', 'Fold in the mascarpone']);
    expect(recipe.prepTimeMinutes, 30);
    expect(recipe.servings, 6);
  });

  test('page without a charset header is decoded as UTF-8', () {
    final response = http.Response.bytes(
        utf8.encode('<h1>Tiramisù è buono</h1>'), 200,
        headers: {'content-type': 'text/html'});

    expect(UrlImportService.decodeBody(response),
        '<h1>Tiramisù è buono</h1>');
  });
}
