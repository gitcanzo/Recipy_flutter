import 'package:flutter/material.dart';
import '../../core/theme/recipy_colors.dart';

/// Minimum number of typed characters before suggestions appear. Fewer would
/// pop up a list on almost every keystroke, which the user found too invasive.
const int kSuggestionMinChars = 3;

/// Returns up to [limit] entries of [pool] that match [query].
///
/// Matching rules:
/// - nothing is suggested until [query] (trimmed) has [minChars] characters;
/// - matching ignores upper/lower case and finds the query anywhere in the
///   entry, so "farin" finds "200 g di farina";
/// - entries that *start* with the query come first, then alphabetical order;
/// - duplicates (ignoring case) and entries equal to the query are dropped,
///   since suggesting exactly what was typed adds nothing.
List<String> suggestionsFor(
  String query,
  Iterable<String> pool, {
  int minChars = kSuggestionMinChars,
  int limit = 6,
}) {
  final q = query.trim().toLowerCase();
  if (q.length < minChars) return const [];

  final seen = <String>{};
  final matches = <String>[];
  for (final entry in pool) {
    final value = entry.trim();
    final key = value.toLowerCase();
    if (key == q || !key.contains(q) || !seen.add(key)) continue;
    matches.add(value);
  }
  matches.sort((a, b) {
    final aStarts = a.toLowerCase().startsWith(q);
    final bStarts = b.toLowerCase().startsWith(q);
    if (aStarts != bStarts) return aStarts ? -1 : 1;
    return a.toLowerCase().compareTo(b.toLowerCase());
  });
  return matches.take(limit).toList();
}

/// Suggestions for an ingredient line: completes the word being typed with
/// ingredient names from [pool], keeping the rest of the line as typed.
///
/// Ingredient lines start with quantities ("200 gr pasta"), so matching the
/// whole line would make "200" match unrelated lines, and picking a
/// suggestion would overwrite the user's own quantity. Instead:
/// - only the *last word* of [text] is the query: it needs [minChars]
///   characters and must contain no digits, so typing "200" or "00" never
///   triggers suggestions;
/// - a pool line matches when one of its words starts with the query; the
///   suggested name runs from that word up to the first word containing a
///   digit ("Pomodori pelati 400 g" → "Pomodori pelati"), minus trailing
///   punctuation;
/// - each result is the full new line: what was typed before the last word,
///   followed by the name ("200 gr pas" → "200 gr pasta integrale").
///
/// Duplicates (ignoring case) and names equal to the typed word are dropped;
/// results are in alphabetical order of the name, at most [limit].
List<String> ingredientCompletions(
  String text,
  Iterable<String> pool, {
  int minChars = kSuggestionMinChars,
  int limit = 6,
}) {
  final digit = RegExp(r'\d');
  final lastWord = RegExp(r'\S*$').firstMatch(text)!;
  final word = lastWord.group(0)!;
  if (word.length < minChars || word.contains(digit)) return const [];
  final before = text.substring(0, lastWord.start);
  final q = word.toLowerCase();

  final seen = <String>{};
  final names = <String>[];
  for (final line in pool) {
    final words = line.trim().split(RegExp(r'\s+'));
    final start = words.indexWhere((w) => w.toLowerCase().startsWith(q));
    if (start < 0) continue;
    final nameWords = words.skip(start).takeWhile((w) => !w.contains(digit));
    final name =
        nameWords.join(' ').replaceAll(RegExp(r'[\s,;:.\-–(]+$'), '');
    final key = name.toLowerCase();
    if (name.isEmpty || key == q || !seen.add(key)) continue;
    names.add(name);
  }
  names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final name in names.take(limit)) '$before$name'];
}

/// Shows a dropdown of suggestions below (or above, whichever has more room,
/// e.g. when the keyboard is open) [child] while the user types into
/// [controller].
///
/// [child] is the visible field and must use the same [controller] and
/// [focusNode]. It can be a whole decorated box rather than a bare TextField:
/// the dropdown is exactly as wide as [child], which is why the tags editor
/// passes its full chip box instead of its narrow inline text field.
///
/// [suggest] turns the current text into the list of suggestions, e.g.
/// [suggestionsFor] for tags or [ingredientCompletions] for ingredients.
/// Each suggestion is the complete new text of the field: when one is picked,
/// the field's text is replaced with it and [onSelected] is called.
class SuggestionField extends StatelessWidget {
  const SuggestionField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.suggest,
    required this.child,
    this.onSelected,
  });

  /// The text controller of the field inside [child].
  final TextEditingController controller;

  /// The focus node of the field inside [child]; the dropdown only shows
  /// while it has focus.
  final FocusNode focusNode;

  /// Returns the suggestions for the field's current text.
  final List<String> Function(String text) suggest;

  /// The field the dropdown is attached to.
  final Widget child;

  /// Called after the user picks a suggestion.
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
      optionsBuilder: (value) => suggest(value.text),
      onSelected: onSelected,
      fieldViewBuilder: (context, _, _, _) => child,
      optionsViewBuilder: (context, select, options) => Material(
        elevation: 4,
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final (i, option) in options.indexed)
                // Highlight the option chosen with the arrow keys (desktop).
                Builder(builder: (context) {
                  final highlighted =
                      AutocompleteHighlightedOption.of(context) == i;
                  return InkWell(
                    onTap: () => select(option),
                    child: Container(
                      color: highlighted ? context.palette.rule : null,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Text(option),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
