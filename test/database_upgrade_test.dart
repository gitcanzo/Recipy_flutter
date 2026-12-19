// Tests that databases created by older versions of the app still open with
// the current code, keep every recipe and field, and can be written to.
//
// Rule from CLAUDE.md: every update must keep the user's data working. Each
// old schema below is copied from git history exactly as that version created
// it; add a new entry to [oldSchemas] whenever the schema version is raised.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipy/features/recipes/data/recipe_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The `CREATE TABLE` statement of schema version 1 (git 1375663, May 2026).
const _schemaV1 = '''
  CREATE TABLE recipes (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    title       TEXT    NOT NULL,
    description TEXT    NOT NULL DEFAULT '',
    ingredients TEXT    NOT NULL DEFAULT '[]',
    steps       TEXT    NOT NULL DEFAULT '[]',
    prepTime    INTEGER NOT NULL DEFAULT 0,
    servings    INTEGER NOT NULL DEFAULT 0,
    tags        TEXT    NOT NULL DEFAULT '[]',
    imagePath   TEXT    NOT NULL DEFAULT '',
    sourceUrl   TEXT    NOT NULL DEFAULT '',
    createdAt   TEXT    NOT NULL,
    updatedAt   TEXT    NOT NULL
  )
''';

/// Every older schema version, mapped to the statements that created it.
/// Version 2 is version 1 plus the `notes` column, and version 3 adds
/// `isFavourite` (their `onUpgrade` steps). Version 4 changed no columns:
/// it capitalised existing tags.
const oldSchemas = <int, List<String>>{
  1: [_schemaV1],
  2: [
    _schemaV1,
    "ALTER TABLE recipes ADD COLUMN notes TEXT NOT NULL DEFAULT ''",
  ],
  3: [
    _schemaV1,
    "ALTER TABLE recipes ADD COLUMN notes TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE recipes ADD COLUMN isFavourite INTEGER NOT NULL DEFAULT 0",
  ],
};

void main() {
  late Directory docs;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    docs = Directory.systemTemp.createTempSync('recipy_upgrade_test');
  });

  tearDown(() async {
    // Close the database before deleting its folder (Windows locks open files).
    await databaseFactory.deleteDatabase(p.join(docs.path, 'recipy.db'));
    docs.deleteSync(recursive: true);
  });

  /// Creates `recipy.db` as schema [version] did, with two recipes written in
  /// that version's format: a full one with the old flat ingredient list, and
  /// one with every list empty. Then closes it, like quitting the old app.
  Future<void> createOldDatabase(int version) async {
    final db = await openDatabase(
      p.join(docs.path, 'recipy.db'),
      version: version,
      onCreate: (db, _) async {
        for (final sql in oldSchemas[version]!) {
          await db.execute(sql);
        }
      },
    );
    await db.insert('recipes', {
      'title': 'Pasta al pomodoro',
      'description': 'Quick dinner',
      // Before ingredient groups: a flat JSON list of strings.
      'ingredients': '["200 g pasta","400 g pomodori"]',
      'steps': '["Boil the pasta","Add the sauce"]',
      'prepTime': 20,
      'servings': 2,
      // Lower-case tags, one duplicate differing only in case, and one
      // already capitalised: as saved before the tag rules (version 4).
      'tags': '["pasta","Pasta","veloce","Primi piatti"]',
      'imagePath': '/old/docs/recipe_images/pasta.jpg',
      'sourceUrl': 'https://example.com/pasta',
      if (version >= 2) 'notes': 'Use good tomatoes',
      if (version >= 3) 'isFavourite': 1,
      'createdAt': '2026-05-01T12:00:00.000',
      'updatedAt': '2026-05-02T12:00:00.000',
    });
    await db.insert('recipes', {
      'title': 'Acqua',
      'createdAt': '2026-05-03T12:00:00.000',
      'updatedAt': '2026-05-03T12:00:00.000',
    });
    await db.close();
  }

  for (final version in oldSchemas.keys) {
    test('a version $version database opens with all recipes intact',
        () async {
      await createOldDatabase(version);
      final repo = RecipeRepository(documentsDirectory: () async => docs);

      final recipes = await repo.getAllRecipes(); // sorted by title
      expect(recipes.map((r) => r.title), ['Acqua', 'Pasta al pomodoro']);

      final pasta = recipes[1];
      expect(pasta.description, 'Quick dinner');
      expect(pasta.ingredientGroups, hasLength(1));
      expect(pasta.ingredients, ['200 g pasta', '400 g pomodori']);
      expect(pasta.steps, ['Boil the pasta', 'Add the sauce']);
      expect(pasta.prepTimeMinutes, 20);
      expect(pasta.servings, 2);
      // Version 4 upgrade: first letter capitalised, case duplicates merged.
      expect(pasta.tags, ['Pasta', 'Veloce', 'Primi piatti']);
      expect(pasta.imagePath, '/old/docs/recipe_images/pasta.jpg');
      expect(pasta.sourceUrl, 'https://example.com/pasta');
      expect(pasta.notes, version >= 2 ? 'Use good tomatoes' : '');
      expect(pasta.isFavourite, version >= 3);
      expect(pasta.createdAt, DateTime.parse('2026-05-01T12:00:00.000'));

      final empty = recipes[0];
      expect(empty.ingredients, isEmpty);
      expect(empty.steps, isEmpty);
      expect(empty.tags, isEmpty);

      // The upgraded database accepts the columns added since.
      // Save first: updateRecipe writes every field, so saving the old copy
      // after setFavourite would reset the flag.
      // New tags go through the same rules on every write.
      await repo.updateRecipe(pasta.copyWith(
          notes: 'Edited', tags: ['dolci', ' Dolci ', 'veloce']));
      await repo.setFavourite(pasta.id, true);
      final updated =
          (await repo.getAllRecipes()).firstWhere((r) => r.id == pasta.id);
      expect(updated.isFavourite, isTrue);
      expect(updated.notes, 'Edited');
      expect(updated.tags, ['Dolci', 'Veloce']);
      expect(updated.ingredients, ['200 g pasta', '400 g pomodori']);
    });
  }
}
