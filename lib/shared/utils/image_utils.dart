import 'dart:io';
import 'dart:isolate';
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

  final result = await FlutterImageCompress.compressAndGetFile(
    src.absolute.path,
    jpegPath,
    minWidth: maxDimension,
    minHeight: maxDimension,
    quality: minQuality,
    keepExif: false,
    format: CompressFormat.jpeg,
  );

  if (result == null) throw Exception('Image compression failed for ${src.path}');
  return File(result.path);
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
