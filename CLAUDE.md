# Recipy

A personal recipe manager. All data is stored locally on the device: no accounts, no cloud. Recipes are shared by exchanging `.recipy` files. The UI is in English and Italian.

**Decisions and the reasons for them are recorded in [docs/DECISIONS.md](docs/DECISIONS.md).** Read it before proposing changes to the architecture or platforms. Add an entry there whenever a decision is made or changed, and keep this file up to date when the code structure, commands or conventions change.

## Rule: every update must keep the user's data working

**Every new version must open, read and keep everything an older version saved: the database, the photos and the settings.** Updates are installed over the old app, and there is no cloud copy, so a broken database means lost recipes. Check this for every change, not only for changes that look like database work. Why: see [docs/DECISIONS.md](docs/DECISIONS.md), 2026-12-19.

- **Database schema:** only change it through a new `if (oldVersion < N)` step in `onUpgrade` (see "Database schema changes" below). Don't drop or rename columns, and don't change what an existing column's values mean.
- **Stored values:** new code must still read every format older versions wrote, for example the flat ingredient list from before ingredient groups. Add new fields with a safe default for rows that don't have them.
- **Files and locations:** don't rename or move `recipy.db`, `recipe_images/` or the shared_preferences keys.
- **`.recipy` files** exported by older versions must still import.
- **Test it:** `test/database_upgrade_test.dart` builds a database of every older schema version, exactly as that version created it, and checks that the current code opens it with every recipe and field intact and can write to it. Keep a test in `test/recipe_format_test.dart` for each older stored or `.recipy` format. Before releasing a change that touches the database, `RecipeRepository`, the models in `domain/` or the photo or cleanup code, install the new build over the previous release (on Android, install the APK over the old app without uninstalling), with real recipes in it, and check that every recipe and photo is still there.

## Platforms

- **Android:** the main target, API 28 and up.
- **Windows:** secondary target.
- **Linux:** planned but not set up yet. There is no `linux/` folder. To add it, run `flutter create --platforms=linux .`. Linux builds must be done on a Linux machine.
- **iOS and macOS:** dropped in December 2026, because building on a Mac every time was too much hassle. Their folders were deleted and can be recovered from git history if ever needed. Don't add iOS/macOS-specific code.

## Commands

```sh
flutter pub get
flutter analyze                  # keep this clean
flutter test                     # data-format and image tests in test/
flutter run -d windows           # or: flutter run -d <android-device-id>
flutter build apk --release --split-per-abi   # install app-arm64-v8a-release.apk on phones (see below)
flutter build windows --release
flutter gen-l10n                 # after editing lib/l10n/*.arb (also runs on build: `generate: true`)
dart run flutter_launcher_icons  # after changing assets/images/app_icon.png
dart run flutter_native_splash:create
```

`--split-per-abi` builds one APK per processor type instead of a single APK containing all three, which makes the installed app about three times smaller. The APKs are:
- `arm64-v8a`: practically every Android phone made since about 2017, so this is the one to install or share.
- `armeabi-v7a`: very old 32-bit phones.
- `x86_64`: emulators and some Chromebooks.

Installing the wrong one fails with an "app not installed" error; it can't install and then misbehave.

Always build Android releases split. Flutter adds 2000 to the build number for the `arm64` APK, so 0.3.0+6 is installed as build 2006. A later all-in-one APK, built without `--split-per-abi`, would have a *lower* build number and couldn't be installed as an update.

### Releasing

There is no CI: releases are built on the dev PC and uploaded by hand.
1. Check that the update keeps the user's data working (see the rule at the top of this file). Then raise `version:` in `pubspec.yaml`, commit and push.
2. Delete `build/flutter_assets/kernel_blob.bin` if it exists. Then run `flutter build apk --release --split-per-abi` and `flutter build windows --release`.
   - Why: debug runs (`flutter run`) put this ~100 MB file into `build/flutter_assets/`, a folder that debug and release builds share. `flutter build windows --release` copies that folder into the release without removing the stale file, which made the Windows release 141 MB instead of 41 MB.
   - `flutter clean` also works, but then the next build starts from scratch and takes longer.
3. Rename the files to follow the naming pattern and upload them:
   ```sh
   gh release create vX.Y.Z --target master --title vX.Y.Z --notes-file notes.md \
     recipy-X.Y.Z-android-arm64.apk recipy-X.Y.Z-windows-x64.zip
   ```
   - The APK is a copy of `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Flutter's own APK file names can't be changed without breaking `flutter build`, so rename the copy.
   - The zip contains everything in `build/windows/x64/runner/Release/`. Check first that it has no `kernel_blob.bin`; the folder should be about 41 MB.

## Architecture

Code is grouped by feature. Inside each feature there are three layers: `data/` (services and repositories), `domain/` (plain models) and `presentation/` (screens and widgets).

```
lib/
  main.dart                    sqflite FFI setup on desktop, ProviderScope, MaterialApp.router
  sharing_handler_android.dart receives .recipy files opened from other apps (Android only)
  sharing_handler_stub.dart    does nothing; used on other platforms through a conditional import
  core/router/app_router.dart  go_router routes (AppRoutes holds the path constants)
  core/theme/                  AppTheme (light + dark), RecipyColors / RecipyPalette (follows BRAND.md), theme_mode_provider
  features/recipes/
    domain/                    Recipe, IngredientGroup: immutable, with copyWith and SQLite/JSON conversion
                               tags.dart: tag rules (capital first letter, no case duplicates)
    data/recipe_repository.dart  SQLite database and the Riverpod list provider
    data/share_import_service.dart  .recipy export/import (save to device or share sheet)
    data/pdf_service.dart      PDF of one recipe or the whole recipe book
    data/view_mode_provider.dart  grid or list view, saved in shared_preferences
    presentation/              list, detail and edit screens, card and list-tile widgets
  features/url_import/         import a recipe from a web page
  shared/                      image compression helper, empty-state and loading screens
  l10n/                        app_en.arb (template) and app_it.arb, plus generated Dart
```

### Key choices and the reasons for them

- **Local-only storage (sqflite, using `sqflite_common_ffi` on desktop).** Cloud sync was dropped for v1 to keep the app simple, so don't add Firebase or any accounts. The database file is `recipy.db` in the app documents folder.
- **Riverpod for state, go_router for navigation.** Riverpod providers are written by hand (`Provider`, `StateNotifierProvider`); there is no code generation.
- **Reloading the recipe list never switches back to "loading".** `RecipeListNotifier._refresh` keeps showing the current list until the new one arrives, so the list doesn't flash or lose its scroll position.
- **Photos** are stored as JPEG files in `<app documents>/recipe_images/`, and only their paths are kept in the database. `compressImage` (`shared/utils/image_utils.dart`) shrinks them to 1200px on the longest side. Android uses `flutter_image_compress`, which is native and fast. Its `minWidth`/`minHeight` cap the *shorter* side, so `compressImage` first reads the photo's size (`ui.ImageDescriptor`, header only) and passes the shorter side that makes the longer one 1200 (`shortSideFor`). Desktop uses the pure-Dart `image` package in a background isolate, because `flutter_image_compress` has no Windows or Linux version. `RecipeRepository` deletes a photo file when its recipe is deleted or the photo is replaced, but only if the file is in `recipe_images/` and no other recipe uses it. On every app start, `deleteUnusedImages()` also removes leftover photos that no recipe uses, for example from cancelled imports or from before automatic deletion existed. It matches photos to recipes by file name, skips files changed in the last 24 hours, and deletes nothing if the database has no recipes.
- **Flutter rather than native Kotlin.** One codebase covers Android, Windows and Linux. A rewrite was considered and rejected in December 2026.
- **Database schema changes:** raise `version` in `RecipeRepository` and add an `if (oldVersion < N)` step in `onUpgrade`. Never edit `onCreate` alone, or existing users' databases won't be updated. Then add the version you are leaving to `oldSchemas` in `test/database_upgrade_test.dart`, so the upgrade from it is tested too.
- **Ingredient groups** are stored as JSON in the existing `ingredients` column, so no schema change was needed. The decoders also accept the older flat list of strings. Keep that backward compatibility in both `fromSqlite` and `fromJson`.

### Sharing: `.recipy` files

- **The format is a ZIP file** containing `recipes.json` and `images/<file>`. Import also accepts the older plain-JSON files.
- **Image paths are specific to each device**, so `Recipe.toJson` leaves out `imagePath`, and `id` is ignored on import.
- **On Android**, intent filters in `AndroidManifest.xml` declare that Recipy opens `.recipy` files and the `application/x-recipy` file type. `sharing_handler_android.dart` uses `receive_sharing_intent` to handle a file whether the app was already running or not. Imported recipes go to `pendingImportProvider`, where the user confirms them.
- **When Android launches the app from a file**, it passes a `content://` address that go_router can't match. `errorBuilder` sends it to the loading screen instead.
- **Saving:** every platform uses the system "save as" dialog (`FilePicker.saveFile`). On Android, file_picker writes the bytes itself, so `bytes:` is required. Don't use `getDownloadsDirectory()` on Android: it returns the app's private folder, which is hidden from the user and deleted when the app is uninstalled.
- **Import errors** are turned into translated messages by `importErrorMessage()` in `recipe_list_screen.dart`, which both the file-picker import and the Android "open with" handler use.

### Import from a website (`UrlImportService`)

The parsers are tried in this order:
1. A dedicated parser for GialloZafferano.
2. Structured recipe data embedded in the page (JSON-LD).
3. Pattern-matching on the page's HTML.

It's best-effort: pages that build their content with JavaScript can't be parsed. Addresses typed without a scheme get `https://` added. A page whose server doesn't say which text encoding it uses is read as UTF-8 (`decodeBody`). The parsed recipe opens in the edit screen through go_router's `extra` so the user can review it before saving.

### UI notes

- **Search on the recipe list** has scopes (`SearchScope` / `recipeMatches()` in `features/recipes/domain/recipe_search.dart`): All (names, descriptions, ingredients and tags; the default), Name, Ingredients and Tags. They're picked from the chip next to Favourites. In the Tags scope, a scrollable row of every saved tag (`allTags()`) appears under the search bar. It was chosen over a dropdown because Flutter's autocomplete only refreshes its list when the text changes.
- **Tapping outside a text field** closes the keyboard on every screen, through a root `GestureDetector` in `MaterialApp.router`'s `builder` (`main.dart`).
- **Tags start with a capital letter** and never repeat ignoring case (`normalizeTags()` in `domain/tags.dart`). This is applied when a tag is confirmed, on save, and on every database write in `RecipeRepository` (so imports follow it too). Database version 4 applied it once to existing tags.
- **Tag input:** a filled "+" button appears in the tag box while text is typed. A comma or Enter also confirms a tag. (A bare green ✓ icon was tried first, but it read as "tag accepted" rather than as a button.)
- **App bar wordmark** (`assets/images/wordmark.png`) is cropped to its visible pixels left and right, so with the app bar's standard 16 px title spacing it lines up with the search bar. If the image is ever replaced, crop it the same way, or a see-through margin pushes the logo away from the edge.
- **List view rows** (`RecipeListTile`) are 84 px tall, with the text centred vertically and a 64 px photo thumbnail on the right (a tinted dish icon when there's no photo). The thumbnail is decoded at a small size (`cacheWidth`) so a long list doesn't load every full-size photo into memory.
- **Filter chips** on the recipe list (Favourites, search scope, tag row) use their own chip theme (`_filterChipTheme`): off is transparent with a border, on is solid `accent` (the + button's green) with light text; the Favourites heart stays red when on. The app-wide chip theme paints every chip sage, so on and off looked the same.
- **Dark theme:** an on/off switch at the bottom of the recipe list's ⋮ menu (`themeModeProvider`, saved in shared_preferences as `dark_theme`). It starts light. Both themes are built by `AppTheme._build` from a `RecipyPalette`; see Conventions for how widgets pick colours.
- **Servings:** ▲/▼ arrows in the field; 0 means "not set" and empties the field.

- **Typing suggestions** live in `shared/widgets/suggestion_field.dart` and are drawn from all saved recipes. They start after 3 characters (`kSuggestionMinChars`).
  - Tags: `suggestionsFor()` matches anywhere in the tag, ignoring case.
  - Ingredients: `ingredientCompletions()` completes only the word being typed, with ingredient names that stop before the first number. Words containing digits never trigger suggestions, and the user's own quantity is kept.
- **Photo sizing:** the recipe photo's height follows its shape, both in the app header (`_headerHeight` in the detail screen, at least 260 px and at most 60% of the screen) and in PDFs (`PdfService._buildPhoto`). A fixed-height wide box cropped portrait photos into a thin, zoomed-in strip.
- **PDF table of contents:** long titles are shortened with "…" (`PdfService.ellipsize`) so the page number always fits.

### Platform notes

- **Storage clean-up on Android** (`shared/utils/storage_cleanup.dart`): on every start the app deletes cache files more than 1 hour old (share-sheet files, photo and file copies made by plugins) and everything in the app's private Downloads folder, which only held exports saved by older versions. This is Android-only, because on Windows the temporary folder is the system-wide `%TEMP%`.

- **Desktop PDFs** are saved under the app support folder and opened in the system's default viewer. Android uses the preview from `Printing.layoutPdf`.
- **On Windows**, the size and position of the window are saved in the registry (`windows/runner/win32_window.cpp`).

## Conventions

- **Comment thoroughly.** Every class, field and method gets a `///` doc comment, and anything not obvious gets an inline comment explaining what it does and why. This is the user's explicit preference, so keep comments thorough rather than minimal.
- **All text the user sees goes through `AppLocalizations`.** Add each new string to both `app_en.arb` and `app_it.arb`.
- **Colours, fonts and styles come from `BRAND.md` / `RecipyColors`.** Don't hard-code new colours. There is a light and a dark theme: read backgrounds, text, borders and tints with `context.palette.<name>` (`RecipyPalette`), never `RecipyColors.<name>`, or they stay light in the dark theme. Use `RecipyColors` directly only for `accent`, and `paperHi` as light text on an accent fill; both are the same in both themes. Colours over photos (overlays, the round header buttons) stay fixed on purpose.

## Known gaps

- Tests cover the data formats (including `.recipy` ZIP export and import with photos), upgrades from every older database version, the tag rules, the JSON-LD parser, photo shrinking on desktop and the Android photo size request. There are no tests for the screens, or for the GialloZafferano and HTML-pattern parsers.
- `README.md` is still the default Flutter template.
