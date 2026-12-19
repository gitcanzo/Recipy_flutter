// Tests the tag rules: first letter capitalised, no duplicates ignoring case.

import 'package:flutter_test/flutter_test.dart';
import 'package:recipy/features/recipes/domain/tags.dart';

void main() {
  test('capitalizeTag uppercases only the first letter and trims', () {
    expect(capitalizeTag('pasta'), 'Pasta');
    expect(capitalizeTag('  primi piatti '), 'Primi piatti');
    expect(capitalizeTag('BBQ'), 'BBQ');
    expect(capitalizeTag('àrrosto'), 'Àrrosto');
    expect(capitalizeTag('5 minuti'), '5 minuti');
    expect(capitalizeTag('   '), '');
  });

  test('normalizeTags capitalises, drops empties and case duplicates', () {
    expect(
      normalizeTags(['pasta', 'Pasta', ' ', 'veloce', 'PASTA', 'Veloce']),
      ['Pasta', 'Veloce'],
    );
  });
}
