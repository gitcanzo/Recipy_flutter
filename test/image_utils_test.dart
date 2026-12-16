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

  test('small photo is not upscaled', () async {
    final out = await compressImage(
        writePng(400, 800), p.join(tmp.path, 'small.jpg'));

    final decoded = img.decodeJpg(out.readAsBytesSync())!;
    expect(decoded.width, 400);
    expect(decoded.height, 800);
  });
}
