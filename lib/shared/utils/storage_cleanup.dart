import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Frees storage that Recipy used to leave behind on Android. Run once per
/// app start; never throws.
///
/// Two folders are cleaned:
/// - **Cache** (`getTemporaryDirectory()`): temporary `.recipy`/PDF files
///   written for the share sheet, full-size photo copies made by
///   image_picker, and copies of imported files made by file_picker and
///   receive_sharing_intent. Nothing deletes these otherwise. Files changed
///   in the last hour are kept, because on a cold start from "open with",
///   receive_sharing_intent copies the incoming file here just before we
///   read it.
/// - **Private Downloads** (`getDownloadsDirectory()`): before December 2026
///   "Save to device" wrote exports here. On Android this is the app's own
///   hidden folder (`Android/data/<package>/files/Download`), not the public
///   Downloads, so the files were invisible to the user while taking up
///   space. Exports now go through the system "save as" dialog instead, so
///   nothing new is written here and everything in it is removed.
///
/// Android only: on Windows, `getTemporaryDirectory()` is the system-wide
/// %TEMP% folder shared with every other program, and must never be swept.
Future<void> cleanUpAndroidStorage() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    deleteOldFiles(await getTemporaryDirectory(),
        minAge: const Duration(hours: 1));
    final privateDownloads = await getDownloadsDirectory();
    if (privateDownloads != null) {
      deleteOldFiles(privateDownloads, minAge: Duration.zero);
    }
  } catch (e) {
    debugPrint('[Recipy] storage clean-up failed: $e');
  }
}

/// Deletes every file under [dir] (including sub-folders) that was last
/// changed more than [minAge] ago, and returns how many were deleted.
///
/// Folders themselves are left in place: some plugins expect their cache
/// sub-folder to exist. Files that can't be deleted (locked, already gone)
/// are skipped silently and retried on the next start.
int deleteOldFiles(Directory dir, {required Duration minAge}) {
  if (!dir.existsSync()) return 0;
  final cutoff = DateTime.now().subtract(minAge);
  var deleted = 0;
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    try {
      if (entity.lastModifiedSync().isAfter(cutoff)) continue;
      entity.deleteSync();
      deleted++;
    } on FileSystemException {
      // Skip and try again next start.
    }
  }
  return deleted;
}
