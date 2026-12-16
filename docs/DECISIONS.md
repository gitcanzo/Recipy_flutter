# Decisions

A record of the important decisions about Recipy and the reasons for them. The newest entry comes first. Add a new entry whenever a decision is made or changed. If a decision is reversed, don't delete its entry: add a new entry explaining the change.

Each entry says what was decided, why, and what it means for future work.

---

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
