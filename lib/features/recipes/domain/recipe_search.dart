import 'recipe.dart';

/// What the search bar on the recipe list looks in.
enum SearchScope {
  /// Names, descriptions, ingredients and tags (the default).
  all,

  /// Recipe names only.
  name,

  /// Ingredient lines only.
  ingredients,

  /// Tags only.
  tags,
}

/// Whether [recipe] matches the search [query] within [scope].
///
/// Matching ignores upper/lower case and surrounding spaces, and finds the
/// query anywhere in the text ("pas" matches "Pasta e fagioli"). An empty
/// query matches every recipe.
bool recipeMatches(Recipe recipe, String query, SearchScope scope) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  bool has(String text) => text.toLowerCase().contains(q);

  return switch (scope) {
    SearchScope.name => has(recipe.title),
    SearchScope.ingredients => recipe.ingredients.any(has),
    SearchScope.tags => recipe.tags.any(has),
    SearchScope.all => has(recipe.title) ||
        has(recipe.description) ||
        recipe.ingredients.any(has) ||
        recipe.tags.any(has),
  };
}

/// Every distinct tag used in [recipes], sorted alphabetically (ignoring
/// case). Tags differing only in case are listed once, with the spelling
/// that appears first.
List<String> allTags(Iterable<Recipe> recipes) {
  final byKey = <String, String>{};
  for (final tag in recipes.expand((r) => r.tags)) {
    final value = tag.trim();
    if (value.isNotEmpty) byKey.putIfAbsent(value.toLowerCase(), () => value);
  }
  return byKey.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}
