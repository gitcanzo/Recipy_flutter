# Decisions

A record of the important decisions about Recipy and the reasons for them. The newest entry comes first. Add a new entry whenever a decision is made or changed. If a decision is reversed, don't delete its entry: add a new entry explaining the change.

Each entry says what was decided, why, and what it means for future work.

---

## 2026-12-20: Tags always start with a capital letter

**Decision:** every tag is saved with its first letter in upper case, and a recipe never has the same tag twice ignoring case. Existing tags were converted once by database version 4.

**Why:** the user asked for it, and lower-case and capitalised spellings of the same tag ("pasta", "Pasta") showed up as separate entries. Only the first letter changes, so tags like "BBQ" keep their spelling.

**Consequences:** the rule lives in one function (`normalizeTags`), applied on every database write, so typed, imported and URL-imported tags all follow it. The upgrade rewrites only the `tags` JSON of rows that change, leaves `updatedAt` alone, and skips a row whose tags can't be read rather than failing the whole upgrade.

## 2026-12-20: Dark theme as an on/off switch, starting light

**Decision:** a dark theme can be turned on with a switch in the recipe list's ⋮ menu. It is off until the user turns it on; there is no "follow the system" option. Colours that change between themes live in a `RecipyPalette` stored in the theme, read with `context.palette`.

**Why:** the user asked for a dark theme and suggested a switch. Following the system setting by default would have turned the app dark by itself after an update on a phone set to dark mode. A palette in the theme, instead of two sets of constants, lets every widget pick the right colour for the active theme with one lookup, and keeps the brand names (`ink`, `paper`, `soft`…) from BRAND.md.

**Consequences:** new code must read background, text, border and tint colours through `context.palette`; `RecipyColors` constants are only for the accent and for light text on it. A "follow the system" option can be added later as a third choice.

## 2026-12-19: Every update must keep the user's data working

**Decision:** no release may break the data an older version saved: the database, the photos, the settings or older `.recipy` files. Every change is checked for this before release. The concrete rules are in `CLAUDE.md` ("Rule: every update must keep the user's data working").

**Why:** the user asked for this as a standing rule. All data lives only on the device: there are no accounts and no cloud copy, and updates are installed over the old app. If a new version can't read the old database, the recipes are lost, unless the user happened to make a manual export.

**Consequences:** schema changes only go through `onUpgrade` steps, decoders keep accepting older formats, and file locations and keys stay the same. Changes to the database, `RecipeRepository`, the models, or the photo or cleanup code get an install-over-the-old-version check before release.

## 2026-12-17: Ingredient suggestions complete the last word; no list of units

**Decision:** while typing an ingredient, suggestions complete only the word being typed, from 3 letters. Words containing digits never trigger them. Everything typed before that word, such as the quantity and unit, is kept as typed. Suggested names stop before the first number in the other recipe's line.

**Why:** matching whole lines made quantities like "200" match unrelated recipes, and picking a suggestion overwrote the user's own quantity. A list of units to ignore (grammi, cucchiai, cups…) was considered and rejected: it would never be complete, and it would have to be maintained in two languages. The only side effect without it is a brief suggestion while typing a unit of 3 or more letters (for example "gra…" on the way to "grammi"), which disappears at the next space.

**Consequences:** add a unit list only if that side effect turns out to bother the user in practice.

## 2026-12-17: Clean the app's cache and private Downloads on start (Android), and split release APKs

**Decision:** on every start on Android, the app deletes cache files more than 1 hour old, and everything in its private Downloads folder. Release APKs are built with `--split-per-abi`.

**Why:** the app used 246 MB on the user's phone:
- **58 MB app:** the single APK held the code for three processor types. Only one is ever used.
- **126 MB user data:** mostly old exports saved in the private Downloads folder (see the "save as" decision below), each one containing every recipe photo.
- **61 MB cache:** temporary share files, and full-size photo copies made by image_picker, that nothing ever deleted.

**Safety:**
- The user kept their own copy of the exports (sent to themselves on WhatsApp) before the private Downloads folder was cleared.
- The trade-off was considered and accepted: anyone else with exports saved there by an older version loses them on update, without warning. This was judged acceptable for three reasons. That folder is deleted on uninstall anyway, so it was never a safe backup. Users can't save there any more: since Android 11 the system "save as" dialog doesn't offer `Android/data`. And the app currently has essentially one user. If the app is ever distributed more widely, reconsider showing a warning or moving the files first.
- The 1-hour rule protects a file that "open with" has just copied into the cache.
- The cache clean-up must stay Android-only, because on Windows the temporary folder is the system-wide `%TEMP%`.

## 2026-12-17: Save exports through the system "save as" dialog, on Android too

**Decision:** "Save to device" opens the system "save as" dialog on every platform. It no longer writes straight into `getDownloadsDirectory()` on Android.

**Why:** on Android, `getDownloadsDirectory()` returns the app's private folder (`Android/data/com.gcanz.recipy/files/Download`), not the public Downloads folder. File managers hide that folder, and Android deletes it when the app is uninstalled, so a backup saved there disappears exactly when it's needed. The system dialog lets the user choose a visible folder and needs no storage permission. The cost is one extra tap.

**Consequences:** don't write exports directly to a folder on Android. `FilePicker.saveFile` needs `bytes:` there.

## 2026-12-17: Shrink photos on desktop too, in pure Dart

**Decision:** on Windows and Linux, photos are shrunk with the pure-Dart `image` package in a background isolate. Android keeps using `flutter_image_compress`.

**Why:** `flutter_image_compress` has no Windows or Linux version, so saving a recipe with a photo failed on Windows. Simply copying the photo would have worked, but camera photos are several MB each and would fill up the photos folder. `image` was already being installed because the `pdf` package uses it, so this needed no new download. Android keeps the native library because decoding in Dart is noticeably slower on a phone.

**Consequences:** photos are always stored at 1200px or smaller on the longest side, on every platform. Photo files are deleted when nothing uses them any more (see `RecipeRepository._deleteImageIfUnused`).

## 2026-12-17: Clean up unused photos on every app start

**Decision:** on every start, `RecipeRepository.deleteUnusedImages()` deletes photos in `recipe_images/` that no recipe uses.

**Why:** photos removed before automatic deletion was added were still taking up space with nothing pointing to them. Cancelled `.recipy` imports also leave photos behind, because they're unpacked before the confirmation dialog. Running the cleanup on every start, rather than once, handles both, plus anything left by a crash.

**The safety rules, because a deleted photo can't be recovered:**
- Files changed in the last 24 hours are kept, which protects imports waiting for confirmation and edits in progress.
- Photos are matched to recipes by file name rather than full path, so moving the documents folder can't make every photo look unused.
- If the database has no recipes at all, nothing is deleted.

## 2026-12-16: Project knowledge lives in the repo

**Decision:** decisions and their reasons are kept in this file, which is in git. Stable facts about the code (architecture, commands, conventions) are kept in `CLAUDE.md`. Claude's private memory, stored outside the repo, holds only personal working preferences. The old `.github/copilot-instructions.md` was deleted.

**Why:**
- Claude's private memory is tied to the folder path and isn't backed up. When the project moved from `D:\Drive\` to `E:\Coding\` in May 2026, half of it was orphaned without anyone noticing.
- Chat transcripts are automatically deleted after about 30 days, so they can't be relied on as a record.
- The Copilot file was a setup template that was never updated (it said "Provider" for state management, but the app uses Riverpod), and Copilot isn't used any more.

**Consequences:** update this file and `CLAUDE.md` whenever a decision or the code structure changes.

## 2026-12-16: Keep Flutter, no rewrite

**Decision:** stay on Flutter/Dart even though macOS is no longer a target.

**Why:**
- Flutter still builds Android, Windows and Linux from one codebase, and all of them can be built from a Windows PC (Linux needs a Linux machine or WSL).
- The alternatives were all worse:
  - **Native Kotlin:** loses desktop completely.
  - **Compose Multiplatform:** a full rewrite to get the same app back, with fewer ready-made libraries (for example for PDF export).
  - **Tauri or Electron:** weak on Android.
- A rewrite would take weeks and users would see no difference.

**Consequences:** reconsider only if Flutter actually blocks a needed feature.

## 2026-12-16: Drop iOS and macOS; Android first

**Decision:** Android is the main target, Windows is secondary, and Linux may follow. iOS and macOS are dropped: the `ios/` and `macos/` folders, `lib/macos_file_handler.dart` and the macOS icon settings were deleted. They can be recovered from git history.

**Why:** building on a Mac every time was too much hassle. macOS also caused the most problems by far (see the next entry).

**Consequences:** don't spend effort on code specific to Apple platforms. Test platform-related changes on Android and Windows.

## 2026-05 (shelved 2026-12-16): Opening .recipy files from Finder on macOS

**Status:** abandoned when macOS was dropped. The notes are kept in case macOS ever comes back.

**What happened:** double-clicking a `.recipy` file in Finder opened the app but never imported the file. Importing when the app wasn't already running had never worked. Importing while it was running may have worked at commit `3d78dc4`, but that was never confirmed.

**What was learned:**
- **Overriding `FlutterAppDelegate` didn't work.** It ignored Swift overrides of `applicationDidFinishLaunching`/`applicationWillFinishLaunching`. Using a plain `NSApplicationDelegate` stopped the delegate methods firing at all.
- **The last attempt was never seen to run.** It registered a handler for the open-documents event (`kAEOpenDocuments`) in `MainFlutterWindow.awakeFromNib`, but its log lines never appeared.
- **The most likely cause is timing:** when the app isn't running, macOS sends the open-file event before `awakeFromNib` runs. Fixing that probably means registering the handler earlier, for example in a custom C `main()`.

## 2026-05: Local-only storage, no cloud or accounts

**Decision:** recipes are stored locally in SQLite (`sqflite`, plus `sqflite_common_ffi` on desktop). Firebase, Firestore, Firebase Auth and Google Sign-In were removed. Recipes are shared by exporting and importing `.recipy` files (a ZIP containing JSON and images).

**Why:** cloud sync made the first version too complicated. It may come back in a later version.

**Consequences:** don't add Firebase, cloud services or login. Any sharing goes through `.recipy` files.
