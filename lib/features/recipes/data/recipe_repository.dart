import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../domain/recipe.dart';
import '../domain/tags.dart';

// ---------------------------------------------------------------------------
// Riverpod providers
// ---------------------------------------------------------------------------

/// Provides the single shared [RecipeRepository] instance for the app's
/// lifetime.  Not auto-disposed so the SQLite connection stays open.
final recipeRepositoryProvider = Provider<RecipeRepository>(
  (ref) => RecipeRepository(),
);

/// Holds recipes parsed from an incoming file intent that are waiting for the
/// user to confirm before being imported.  Set by main.dart, consumed and
/// cleared by RecipeListScreen.
final pendingImportProvider =
    StateProvider<List<Recipe>>((ref) => const []);

/// Exposes the recipe list as a reactive [AsyncValue].
///
/// Backed by [RecipeListNotifier] so any write (add / update / delete /
/// import) pushes an updated list to all watching widgets automatically.
/// SQLite does not emit change streams natively, so we manually refresh
/// after every mutation.
final recipeListProvider =
    StateNotifierProvider<RecipeListNotifier, AsyncValue<List<Recipe>>>((ref) {
  return RecipeListNotifier(ref.watch(recipeRepositoryProvider));
});

// ---------------------------------------------------------------------------
// State notifier
// ---------------------------------------------------------------------------

/// Owns the in-memory recipe list and propagates mutations to the UI.
///
/// Every public method writes to SQLite first via [RecipeRepository], then
/// calls [_refresh] to re-query and emit the updated list.
class RecipeListNotifier extends StateNotifier<AsyncValue<List<Recipe>>> {
  final RecipeRepository _repo;

  RecipeListNotifier(this._repo) : super(const AsyncValue.loading()) {
    // Populate the list as soon as the notifier is created.
    _refresh();
    // Housekeeping once per app start; it never affects the list itself.
    _repo.deleteUnusedImages();
  }

  /// Queries SQLite and emits the result.
  ///
  /// Deliberately does NOT switch to [AsyncValue.loading] first: that would
  /// discard the current list, so the list screen would flash a spinner and
  /// rebuild from the top (losing the scroll position) after every edit and
  /// every time the app returns to the foreground. The very first load is
  /// still shown as loading because the notifier starts in that state.
  Future<void> _refresh() async {
    try {
      final recipes = await _repo.getAllRecipes();
      state = AsyncValue.data(recipes);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Inserts a new recipe and refreshes the list.  Returns the new row ID.
  Future<int> addRecipe(Recipe recipe) async {
    final id = await _repo.insertRecipe(recipe);
    await _refresh();
    return id;
  }

  /// Updates an existing recipe and refreshes the list.
  Future<void> updateRecipe(Recipe recipe) async {
    await _repo.updateRecipe(recipe);
    await _refresh();
  }

  /// Deletes a recipe by its integer primary key and refreshes the list.
  Future<void> deleteRecipe(int id) async {
    await _repo.deleteRecipe(id);
    await _refresh();
  }

  /// Bulk-inserts recipes imported from a JSON file and refreshes the list.
  ///
  /// Each recipe is treated as a brand-new entry — existing IDs in the import
  /// data are ignored and SQLite assigns fresh auto-incremented IDs to avoid
  /// collisions with existing recipes.
  Future<void> importRecipes(List<Recipe> recipes) async {
    await _repo.insertMany(recipes);
    await _refresh();
  }

  /// Toggles the favourite flag on a recipe and refreshes the list.
  Future<void> toggleFavourite(int id, bool newValue) async {
    await _repo.setFavourite(id, newValue);
    await _refresh();
  }

  /// Re-queries the database and emits the latest list.  Call this when the
  /// app returns to the foreground or after an out-of-band database write.
  Future<void> refresh() => _refresh();
}

// ---------------------------------------------------------------------------
// Repository
// ---------------------------------------------------------------------------

/// Handles all SQLite CRUD operations for recipes.
///
/// The database file is created once inside the app's documents directory and
/// opened lazily on first access.  All public methods are async.
class RecipeRepository {
  /// Creates the repository.
  ///
  /// [documentsDirectory] returns the folder holding the database and the
  /// `recipe_images` folder. It defaults to the app's documents directory;
  /// tests pass a temporary folder instead.
  RecipeRepository({
    this.documentsDirectory = getApplicationDocumentsDirectory,
  });

  /// Returns the folder holding `recipy.db` and `recipe_images/`.
  final Future<Directory> Function() documentsDirectory;

  /// Cached open database.  Null until the first call to [_db].
  Database? _database;

  /// Returns the open database, initialising it on first access.
  Future<Database> get _db async {
    _database ??= await _openDb();
    return _database!;
  }

  /// Opens (or creates) the SQLite database file.
  ///
  /// List-typed fields (ingredients, steps, tags) are stored as JSON strings
  /// in TEXT columns.  This keeps the schema simple without needing junction
  /// tables, which would add complexity without meaningful benefit here.
  Future<Database> _openDb() async {
    final dir = await documentsDirectory();
    final dbPath = p.join(dir.path, 'recipy.db');

    return openDatabase(
      dbPath,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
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
            notes       TEXT    NOT NULL DEFAULT '',
            isFavourite INTEGER NOT NULL DEFAULT 0,
            createdAt   TEXT    NOT NULL,
            updatedAt   TEXT    NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
              "ALTER TABLE recipes ADD COLUMN notes TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 3) {
          await db.execute(
              "ALTER TABLE recipes ADD COLUMN isFavourite INTEGER NOT NULL DEFAULT 0");
        }
        if (oldVersion < 4) {
          await _capitalizeExistingTags(db);
        }
      },
    );
  }

  /// Version 4 upgrade: applies the tag rules ([normalizeTags]) to every
  /// existing recipe, so tags saved before v0.7.0 start with a capital letter
  /// too, and duplicates that differed only in case are merged.
  ///
  /// No schema change: only the JSON in the `tags` column is rewritten, and
  /// only for rows that actually change. `updatedAt` is left alone, because
  /// the user didn't edit these recipes. A row whose tags can't be read is
  /// skipped rather than failing the whole upgrade, which would leave the
  /// database unopenable.
  static Future<void> _capitalizeExistingTags(DatabaseExecutor db) async {
    final rows = await db.query('recipes', columns: ['id', 'tags']);
    for (final row in rows) {
      final List<String> tags;
      try {
        tags = List<String>.from(
            jsonDecode(row['tags'] as String? ?? '[]') as List);
      } catch (_) {
        continue;
      }
      final fixed = normalizeTags(tags);
      if (listEquals(tags, fixed)) continue;
      await db.update('recipes', {'tags': jsonEncode(fixed)},
          where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  /// [recipe] as a database row, with the tag rules applied ([normalizeTags]).
  /// Every write goes through here, so typed, imported and URL-imported tags
  /// all follow the same rules.
  static Map<String, dynamic> _rowFor(Recipe recipe) =>
      recipe.copyWith(tags: normalizeTags(recipe.tags)).toSqlite();

  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  /// Returns all recipes sorted by title (A to Z, ignoring case).
  Future<List<Recipe>> getAllRecipes() async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT * FROM recipes ORDER BY LOWER(title) ASC');
    return rows.map(Recipe.fromSqlite).toList();
  }

  /// Fetches a single recipe by its integer primary key.
  ///
  /// Returns `null` if no row with [id] exists.
  Future<Recipe?> getRecipe(int id) async {
    final db = await _db;
    final rows =
        await db.query('recipes', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Recipe.fromSqlite(rows.first);
  }

  /// Inserts [recipe] into the database and returns the auto-generated row ID.
  ///
  /// The [createdAt] and [updatedAt] timestamps are always set to now on
  /// insert, overriding whatever the recipe object carries.
  Future<int> insertRecipe(Recipe recipe) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    final map = _rowFor(recipe);
    map
      ..remove('id') // Let SQLite assign the ID.
      ..['createdAt'] = now
      ..['updatedAt'] = now;
    return db.insert('recipes', map);
  }

  /// Bulk-inserts a list of recipes inside a single transaction for efficiency.
  ///
  /// Every row gets a fresh timestamp and a new auto-incremented ID.
  Future<void> insertMany(List<Recipe> recipes) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (final recipe in recipes) {
        final map = _rowFor(recipe);
        map
          ..remove('id')
          ..['createdAt'] = now
          ..['updatedAt'] = now;
        await txn.insert('recipes', map);
      }
    });
  }

  /// Overwrites the row identified by [recipe.id] with the new field values.
  ///
  /// Only [updatedAt] is refreshed; [createdAt] is preserved from the
  /// original row. If the cover photo was replaced or removed, the old photo
  /// file is deleted from disk afterwards (see [_deleteImageIfUnused]).
  Future<void> updateRecipe(Recipe recipe) async {
    final db = await _db;
    // Remember the old photo before overwriting the row.
    final oldImagePath = (await getRecipe(recipe.id))?.imagePath ?? '';
    final map = _rowFor(recipe);
    map['updatedAt'] = DateTime.now().toIso8601String();
    await db.update('recipes', map, where: 'id = ?', whereArgs: [recipe.id]);
    if (oldImagePath != recipe.imagePath) {
      await _deleteImageIfUnused(oldImagePath);
    }
  }

  /// Updates only the isFavourite flag for the recipe with [id].
  Future<void> setFavourite(int id, bool value) async {
    final db = await _db;
    await db.update(
      'recipes',
      {'isFavourite': value ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Permanently deletes the recipe row with the given [id], then deletes its
  /// cover photo file from disk (see [_deleteImageIfUnused]).
  Future<void> deleteRecipe(int id) async {
    final db = await _db;
    final imagePath = (await getRecipe(id))?.imagePath ?? '';
    await db.delete('recipes', where: 'id = ?', whereArgs: [id]);
    await _deleteImageIfUnused(imagePath);
  }

  /// Deletes the photo at [path] if no recipe refers to it any more.
  ///
  /// Called only *after* the database write succeeded, so a failed write
  /// never leaves a recipe pointing at a missing photo. Two safety checks:
  /// - the file must be inside the app's own `recipe_images` folder, so a
  ///   path pointing anywhere else on the device is never touched;
  /// - no other recipe may still use the same file.
  ///
  /// A failure to delete is ignored: a leftover file only wastes space.
  Future<void> _deleteImageIfUnused(String path) async {
    if (path.isEmpty) return;
    final docs = await documentsDirectory();
    if (!p.isWithin(p.join(docs.path, 'recipe_images'), path)) return;
    final db = await _db;
    final stillUsed = Sqflite.firstIntValue(await db.rawQuery(
        'SELECT COUNT(*) FROM recipes WHERE imagePath = ?', [path]));
    if ((stillUsed ?? 0) > 0) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone or locked: nothing useful to do.
    }
  }

  /// Deletes photo files in `recipe_images/` that no recipe refers to, and
  /// returns how many were deleted. Run once per app start.
  ///
  /// This cleans up photos left behind by:
  /// - recipes deleted, or photos replaced, before deletion was handled
  ///   automatically (December 2026);
  /// - `.recipy` imports the user cancelled, whose photos are unpacked
  ///   before the confirmation dialog;
  /// - crashes mid-save or mid-download (e.g. `tmp_*.jpg` files).
  ///
  /// Safety rules, because a wrongly deleted photo can't be recovered:
  /// - files changed within [minAge] are kept, so photos from an import
  ///   waiting for confirmation, or an edit in progress, are never touched;
  /// - files are matched to recipes by file name, not full path, so if the
  ///   documents folder is ever moved (e.g. Windows Documents redirected to
  ///   OneDrive) the photos are not mistaken for unused ones;
  /// - if the database holds no recipes at all, nothing is deleted, in case
  ///   the database was lost and the photos are needed to recover.
  ///
  /// Never throws: failures only mean some files stay until the next start.
  Future<int> deleteUnusedImages({
    Duration minAge = const Duration(hours: 24),
  }) async {
    try {
      final imagesDir = Directory(
          p.join((await documentsDirectory()).path, 'recipe_images'));
      if (!imagesDir.existsSync()) return 0;

      final db = await _db;
      final rows = await db.rawQuery('SELECT imagePath FROM recipes');
      if (rows.isEmpty) return 0;
      final usedNames = {
        for (final row in rows) p.basename(row['imagePath'] as String? ?? ''),
      };

      final cutoff = DateTime.now().subtract(minAge);
      var deleted = 0;
      for (final entity in imagesDir.listSync()) {
        if (entity is! File) continue;
        if (usedNames.contains(p.basename(entity.path))) continue;
        if (entity.lastModifiedSync().isAfter(cutoff)) continue;
        try {
          entity.deleteSync();
          deleted++;
        } on FileSystemException {
          // Locked or already gone: try again next start.
        }
      }
      return deleted;
    } catch (_) {
      return 0;
    }
  }
}
