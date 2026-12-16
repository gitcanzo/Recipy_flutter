// Tests the typing suggestions for tags/ingredients and the "…" shortening
// of long recipe titles in the PDF table of contents.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:recipy/features/recipes/data/pdf_service.dart';
import 'package:recipy/shared/widgets/suggestion_field.dart';

void main() {
  group('suggestionsFor', () {
    const pool = [
      '200 g di farina 00',
      'Farina integrale',
      'farina integrale', // duplicate ignoring case
      'Pomodori',
      'Burro',
    ];

    test('nothing until 3 characters are typed', () {
      expect(suggestionsFor('fa', pool), isEmpty);
      expect(suggestionsFor('  fa ', pool), isEmpty);
    });

    test('matches anywhere, ignoring case; prefix matches first; no duplicates',
        () {
      expect(suggestionsFor('FARIN', pool),
          ['Farina integrale', '200 g di farina 00']);
    });

    test('does not suggest exactly what was typed', () {
      expect(suggestionsFor('burro', pool), isEmpty);
    });

    test('limits the number of suggestions', () {
      final many = [for (var i = 0; i < 20; i++) 'tag$i'];
      expect(suggestionsFor('tag', many, limit: 6), hasLength(6));
    });
  });

  group('ingredientCompletions', () {
    const pool = [
      '200 g di farina 00',
      'Farina integrale',
      'Pomodori pelati 400 g',
      'Pasta corta, 320 g',
      '200 gr pasta',
    ];

    test('numbers never trigger suggestions', () {
      expect(ingredientCompletions('200', pool), isEmpty);
      expect(ingredientCompletions('200 gr ', pool), isEmpty);
      expect(ingredientCompletions('farina 00', pool), isEmpty);
    });

    test('completes the last word and keeps the typed quantity', () {
      expect(ingredientCompletions('200 gr pas', pool),
          ['200 gr pasta', '200 gr Pasta corta']);
    });

    test('suggested names stop before quantities', () {
      expect(ingredientCompletions('Pomo', pool), ['Pomodori pelati']);
      expect(ingredientCompletions('far', pool),
          ['farina', 'Farina integrale']);
    });

    test('needs 3 characters and skips what is already typed', () {
      expect(ingredientCompletions('fa', pool), isEmpty);
      expect(ingredientCompletions('300 g farina', pool),
          ['300 g Farina integrale']);
    });
  });

  group('PdfService.ellipsize', () {
    // A full-Unicode TrueType font like the app's Nunito (built-in Helvetica
    // can't measure "…"). Roboto ships with the Flutter SDK; FLUTTER_ROOT is
    // set by `flutter test`.
    final roboto = File(p.join(Platform.environment['FLUTTER_ROOT']!, 'bin',
        'cache', 'artifacts', 'material_fonts', 'roboto-regular.ttf'));
    final font = pw.Font.ttf(roboto.readAsBytesSync().buffer.asByteData())
        .getFont(pw.Context(document: pw.Document().document));
    double widthOf(String s) => font.stringMetrics(s).advanceWidth * 11;

    test('short title is unchanged', () {
      expect(PdfService.ellipsize('Pasta e fagioli', 500, font, 11),
          'Pasta e fagioli');
    });

    test('long title is cut with … and fits the width', () {
      const title =
          'PASTA FATTA IN CASA SENZA UOVA Ricetta siciliana gnocculi con pesto alla trapanese';
      final result = PdfService.ellipsize(title, 200, font, 11);

      expect(result, endsWith('…'));
      expect(result.length, lessThan(title.length));
      expect(title, startsWith(result.substring(0, result.length - 1)));
      expect(widthOf(result), lessThanOrEqualTo(200));
    });
  });
}
