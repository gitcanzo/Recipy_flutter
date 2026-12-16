// Tests the file sweep used by the Android start-up storage clean-up.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipy/shared/utils/storage_cleanup.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('recipy_cleanup_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Creates a file at [relPath] under the test folder, [age] old.
  File file(String relPath, Duration age) {
    final f = File(p.join(dir.path, relPath))
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    f.setLastModifiedSync(DateTime.now().subtract(age));
    return f;
  }

  test('deletes old files, also in sub-folders, and keeps recent ones', () {
    final oldShare = file('share.recipy', const Duration(days: 3));
    final oldPick = file('image_picker/photo.jpg', const Duration(hours: 2));
    final incoming = file('incoming.recipy', const Duration(minutes: 5));

    final deleted = deleteOldFiles(dir, minAge: const Duration(hours: 1));

    expect(deleted, 2);
    expect(oldShare.existsSync(), isFalse);
    expect(oldPick.existsSync(), isFalse);
    expect(incoming.existsSync(), isTrue, reason: 'may be an import in progress');
    expect(Directory(p.join(dir.path, 'image_picker')).existsSync(), isTrue,
        reason: 'folders are kept');
  });

  test('a missing folder is not an error', () {
    expect(deleteOldFiles(Directory(p.join(dir.path, 'nope')),
            minAge: Duration.zero),
        0);
  });
}
