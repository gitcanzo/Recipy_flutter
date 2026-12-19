// Tests the desktop (pure-Dart) path of compressImage. The test runner is a
// desktop process, so `Platform.isAndroid` is false and this exercises the
// same code Windows and Linux use.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:recipy/shared/utils/image_utils.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('recipy_img_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Writes a solid-colour PNG of the given size and returns its file.
  File writePng(int width, int height) {
    final file = File(p.join(tmp.path, 'src_${width}x$height.png'));
    file.writeAsBytesSync(img.encodePng(img.Image(width: width, height: height)));
    return file;
  }

  test('large photo is shrunk to 1200px on its longest side, as JPEG',
      () async {
    final out = await compressImage(
        writePng(3000, 1500), p.join(tmp.path, 'out.png'));

    expect(p.extension(out.path), '.jpg');
    final decoded = img.decodeJpg(out.readAsBytesSync())!;
    expect(decoded.width, 1200);
    expect(decoded.height, 600);
  });

  // The Android path can't run here, so this checks the size it asks for:
  // fed through flutter_image_compress's own formula
  // (scale = max(1, min(w / t, h / t))), the longer side must come out at
  // 1200. Before the fix a 4032x3024 photo came out 1600x1200.
  test('Android size request gives 1200px on the longest side', () {
    for (final (w, h) in [(4032, 3024), (3024, 4032), (8000, 2000), (800, 600)]) {
      final t = shortSideFor(w, h, 1200);
      final scale = [1.0, [w / t, h / t].reduce((a, b) => a < b ? a : b)]
          .reduce((a, b) => a > b ? a : b);
      final longest = ((w > h ? w : h) / scale).round();
      expect(longest, (w > h ? w : h) <= 1200 ? (w > h ? w : h) : 1200,
          reason: '$w x $h');
    }
  });

  test('small photo is not upscaled', () async {
    final out = await compressImage(
        writePng(400, 800), p.join(tmp.path, 'small.jpg'));

    final decoded = img.decodeJpg(out.readAsBytesSync())!;
    expect(decoded.width, 400);
    expect(decoded.height, 800);
  });
}
