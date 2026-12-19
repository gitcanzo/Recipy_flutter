/// Rules for how tags are written, applied wherever tags are saved.
///
/// Every tag starts with a capital letter ("Pasta", "Primi piatti"), and a
/// recipe never has the same tag twice, ignoring case. Applied when a tag is
/// typed, on every database write (so imported and URL-imported recipes
/// follow it too), and once to existing databases by the version 4 upgrade
/// in `RecipeRepository`.
library;

/// Returns [tag] trimmed, with its first letter in upper case. The rest is
/// left as typed, so "primi piatti" becomes "Primi piatti" and "BBQ" stays.
String capitalizeTag(String tag) {
  final t = tag.trim();
  if (t.isEmpty) return t;
  return t[0].toUpperCase() + t.substring(1);
}

/// Returns [tags] capitalised (see [capitalizeTag]), without empty tags and
/// without duplicates that differ only in case. The first spelling of a
/// duplicate wins, and the order is kept.
List<String> normalizeTags(Iterable<String> tags) {
  final seen = <String>{};
  final result = <String>[];
  for (final tag in tags) {
    final fixed = capitalizeTag(tag);
    if (fixed.isEmpty) continue;
    if (seen.add(fixed.toLowerCase())) result.add(fixed);
  }
  return result;
}
