import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// Compresses [src] into a JPEG at [destPath], capping the longest side at
/// [maxDimension] px and encoding at [minQuality] quality.
///
/// Two implementations are used:
/// - **Android:** `flutter_image_compress`, which uses the platform's native
///   image codecs and is fast even for large camera photos.
/// - **Desktop (Windows, Linux):** `flutter_image_compress` has no desktop
///   implementation, so the pure-Dart `image` package is used instead. It is
///   slower, so the work runs in a background isolate to keep the UI smooth.
///
/// Returns the written [File]. Throws if the source cannot be decoded or the
/// compression produces no result.
Future<File> compressImage(
  File src,
  String destPath, {
  int maxDimension = 1200,
  int minQuality = 75,
}) async {
  // Always write as .jpg regardless of source format.
  final jpegPath = p.setExtension(destPath, '.jpg');

  if (!Platform.isAndroid) {
    return _compressWithDart(src, jpegPath, maxDimension, minQuality);
  }

  // flutter_image_compress scales by max(1, min(w / minWidth, h / minHeight)),
  // so it caps the *shorter* side: passing 1200 turned a 4032x3024 photo into
  // 1600x1200. Passing the shorter side the photo should end up with makes the
  // longer side land on maxDimension. Both values are equal, so the plugin's
  // swap of width and height for rotated (EXIF) photos changes nothing.
  final target = await _targetShortSide(src, maxDimension);
  final result = await FlutterImageCompress.compressAndGetFile(
    src.absolute.path,
    jpegPath,
    minWidth: target,
    minHeight: target,
    quality: minQuality,
    keepExif: false,
    format: CompressFormat.jpeg,
  );

  if (result == null) throw Exception('Image compression failed for ${src.path}');
  return File(result.path);
}

/// Returns how long the shorter side of [src] should be so that its longer
/// side ends up at most [maxDimension] px. Photos already small enough keep
/// their size.
///
/// Reads only the image header via [ui.ImageDescriptor], without decoding
/// the pixels, so it is quick even for large camera photos.
Future<int> _targetShortSide(File src, int maxDimension) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(src.path);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final width = descriptor.width;
  final height = descriptor.height;
  descriptor.dispose();
  buffer.dispose();
  return shortSideFor(width, height, maxDimension);
}

/// The shorter side of a [width] x [height] image after shrinking it so its
/// longer side is at most [maxDimension]. Split out from [_targetShortSide]
/// so the arithmetic can be tested without a platform.
@visibleForTesting
int shortSideFor(int width, int height, int maxDimension) {
  final longer = max(width, height);
  final shorter = min(width, height);
  if (longer <= maxDimension) return shorter;
  return (shorter * maxDimension / longer).round();
}

/// Desktop fallback for [compressImage], using the pure-Dart `image` package.
///
/// Decoding, resizing and encoding all happen inside [Isolate.run] because a
/// large photo can take a second or more to process in Dart, which would
/// otherwise freeze the UI.
Future<File> _compressWithDart(
  File src,
  String jpegPath,
  int maxDimension,
  int quality,
) async {
  final bytes = await src.readAsBytes();
  final jpeg = await Isolate.run(() {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('Could not decode image ${src.path}');
    }
    // Apply the EXIF rotation to the pixels so the photo keeps its correct
    // orientation once the EXIF data is dropped (matches keepExif: false).
    final upright = img.bakeOrientation(decoded);
    upright.exif = img.ExifData();
    // Only shrink: never upscale photos that are already small enough.
    final longest =
        upright.width > upright.height ? upright.width : upright.height;
    final resized = longest <= maxDimension
        ? upright
        : upright.width >= upright.height
            ? img.copyResize(upright, width: maxDimension)
            : img.copyResize(upright, height: maxDimension);
    return img.encodeJpg(resized, quality: quality);
  });
  return File(jpegPath).writeAsBytes(jpeg, flush: true);
}
