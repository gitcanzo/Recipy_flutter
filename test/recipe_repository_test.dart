// Tests the photo clean-up in RecipeRepository against a real SQLite database
// (via sqflite's FFI backend) in a temporary folder. Deleting the wrong photo
// is unrecoverable, so the safety rules are tested explicitly.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipy/features/recipes/data/recipe_repository.dart';
import 'package:recipy/features/recipes/domain/ingredient_group.dart';
import 'package:recipy/features/recipes/domain/recipe.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory docs;
  late Directory images;
  late RecipeRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    docs = Directory.systemTemp.createTempSync('recipy_repo_test');
    images = Directory(p.join(docs.path, 'recipe_images'))..createSync();
    repo = RecipeRepository(documentsDirectory: () async => docs);
  });

  tearDown(() async {
    // Close the database before deleting its folder (Windows locks open files).
    await databaseFactory.deleteDatabase(p.join(docs.path, 'recipy.db'));
    docs.deleteSync(recursive: true);
  });

  /// Creates a photo file; [old] makes it older than the 24-hour safety window.
  File photo(String name, {bool old = true}) {
    final file = File(p.join(images.path, name))..writeAsBytesSync([1, 2, 3]);
    if (old) {
      file.setLastModifiedSync(
          DateTime.now().subtract(const Duration(days: 2)));
    }
    return file;
  }

  /// A minimal recipe using the photo at [imagePath].
  Recipe recipeWith(String imagePath) => Recipe(
        title: 'Test',
        ingredientGroups: [IngredientGroup.unnamed(const [])],
        steps: const [],
        imagePath: imagePath,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

  test('deletes only old photos that no recipe uses', () async {
    final used = photo('used.jpg');
    final orphan = photo('orphan.jpg');
    final recent = photo('recent.jpg', old: false);
    await repo.insertRecipe(recipeWith(used.path));

    final deleted = await repo.deleteUnusedImages();

    expect(deleted, 1);
    expect(used.existsSync(), isTrue);
    expect(orphan.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue, reason: 'may be a pending import');
  });

  test('matches by file name, so a moved documents folder is safe', () async {
    final file = photo('moved.jpg');
    await repo.insertRecipe(
        recipeWith(p.join('C:', 'old', 'location', 'moved.jpg')));

    await repo.deleteUnusedImages();

    expect(file.existsSync(), isTrue);
  });

  test('deletes nothing when the database has no recipes', () async {
    final file = photo('orphan.jpg');

    expect(await repo.deleteUnusedImages(), 0);
    expect(file.existsSync(), isTrue);
  });

  test('deleting a recipe deletes its photo', () async {
    final file = photo('mine.jpg');
    final id = await repo.insertRecipe(recipeWith(file.path));

    await repo.deleteRecipe(id);

    expect(file.existsSync(), isFalse);
  });
}
