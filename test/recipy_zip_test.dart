// Tests the current `.recipy` format: a ZIP with `recipes.json` plus the
// recipe photos. These files are the user's backups and the way recipes move
// between devices, so a broken export or import loses recipes or photos.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipy/features/recipes/data/share_import_service.dart';
import 'package:recipy/features/recipes/domain/ingredient_group.dart';
import 'package:recipy/features/recipes/domain/recipe.dart';

void main() {
  late Directory deviceA; // the exporting device's documents folder
  late Directory deviceB; // the importing device's documents folder

  setUp(() {
    deviceA = Directory.systemTemp.createTempSync('recipy_zip_a');
    deviceB = Directory.systemTemp.createTempSync('recipy_zip_b');
  });

  tearDown(() {
    deviceA.deleteSync(recursive: true);
    deviceB.deleteSync(recursive: true);
  });

  /// A recipe titled [title] whose photo is [photo] (or none).
  Recipe recipe(String title, {File? photo}) => Recipe(
        title: title,
        ingredientGroups: const [
          IngredientGroup(name: '', items: ['1 egg'])
        ],
        steps: const ['Cook'],
        tags: const ['Test'],
        imagePath: photo?.path ?? '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

  test('export and import keep each photo on its own recipe', () async {
    // Distinct bytes per photo, so a mix-up between recipes is caught.
    final images = Directory(p.join(deviceA.path, 'recipe_images'))
      ..createSync();
    final pastaPhoto = File(p.join(images.path, '111.jpg'))
      ..writeAsBytesSync([1, 1, 1]);
    final soupPhoto = File(p.join(images.path, '222.jpg'))
      ..writeAsBytesSync([2, 2, 2, 2]);

    final exporter = ShareImportService(documentsDirectory: () async => deviceA);
    final bytes = await exporter.buildZip([
      recipe('Pasta', photo: pastaPhoto),
      recipe('Soup', photo: soupPhoto),
      recipe('Salad'), // no photo
    ]);

    final importer = ShareImportService(documentsDirectory: () async => deviceB);
    final imported = await importer.parseBytesFromFile(bytes);

    expect(imported.map((r) => r.title), ['Pasta', 'Soup', 'Salad']);
    final byTitle = {for (final r in imported) r.title: r};

    // Each photo is unpacked into the importing device's recipe_images and
    // attached to the recipe it belonged to.
    final importedImages = p.join(deviceB.path, 'recipe_images');
    for (final (title, expected) in [('Pasta', [1, 1, 1]), ('Soup', [2, 2, 2, 2])]) {
      final path = byTitle[title]!.imagePath;
      expect(p.isWithin(importedImages, path), isTrue, reason: title);
      expect(File(path).readAsBytesSync(), expected, reason: title);
    }
    expect(byTitle['Salad']!.imagePath, isEmpty);

    // The rest of the recipe survives too.
    expect(byTitle['Pasta']!.ingredients, ['1 egg']);
    expect(byTitle['Pasta']!.steps, ['Cook']);
    expect(byTitle['Pasta']!.tags, ['Test']);
  });

  test('a photo file missing at export time is skipped, not an error',
      () async {
    final exporter = ShareImportService(documentsDirectory: () async => deviceA);
    final bytes = await exporter.buildZip([
      recipe('Ghost', photo: File(p.join(deviceA.path, 'gone.jpg'))),
    ]);

    final importer = ShareImportService(documentsDirectory: () async => deviceB);
    final imported = await importer.parseBytesFromFile(bytes);

    expect(imported.single.title, 'Ghost');
    expect(imported.single.imagePath, isEmpty);
  });
}
