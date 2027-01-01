import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import '../config/media_processing_options.dart';
import '../models/picked_media.dart';

/// Directory used for processed and edited photos. Cleared by
/// `SnapGallery.clearCache`.
Directory processedDirectory() =>
    Directory('${Directory.systemTemp.path}${Platform.pathSeparator}snap_gallery_processed');

int _counter = 0;

/// Creates a unique file in [processedDirectory].
Future<File> newProcessedFile(String baseName, String extension) async {
  final dir = processedDirectory();
  if (!await dir.exists()) await dir.create(recursive: true);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final safe = baseName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  return File(
      '${dir.path}${Platform.pathSeparator}${stamp}_${_counter++}_$safe.$extension');
}

/// Deletes every processed / edited file.
Future<void> clearProcessedFiles() async {
  final dir = processedDirectory();
  if (await dir.exists()) {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Best effort.
    }
  }
}

/// The size of a [width] x [height] image after fitting it inside
/// [maxWidth] x [maxHeight], keeping the aspect ratio and never upscaling.
({int width, int height}) fitWithin(
    int width, int height, int? maxWidth, int? maxHeight) {
  if (width <= 0 || height <= 0) return (width: width, height: height);
  var scale = 1.0;
  if (maxWidth != null && width > maxWidth) scale = maxWidth / width;
  if (maxHeight != null && height * scale > maxHeight) {
    scale = maxHeight / height;
  }
  if (scale >= 1.0) return (width: width, height: height);
  return (
    width: (width * scale).round().clamp(1, width),
    height: (height * scale).round().clamp(1, height),
  );
}

/// Decodes encoded image bytes with the platform codec (this also handles
/// HEIC on iOS and applies the EXIF orientation).
Future<ui.Image> decodeImageBytes(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

/// Draws [src] scaled to [width] x [height].
Future<ui.Image> scaleImage(ui.Image src, int width, int height) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(
    src,
    ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  return recorder.endRecording().toImage(width, height);
}

/// Encodes raw RGBA pixels as JPEG. Transparent pixels are flattened onto
/// white. Pure Dart; runs on the calling isolate.
Uint8List encodeJpegFromRgba(Uint8List rgba, int width, int height, int quality) {
  final rgb = Uint8List(width * height * 3);
  var o = 0;
  for (var i = 0; i + 3 < rgba.length && o + 2 < rgb.length; i += 4) {
    final a = rgba[i + 3];
    if (a == 255) {
      rgb[o++] = rgba[i];
      rgb[o++] = rgba[i + 1];
      rgb[o++] = rgba[i + 2];
    } else {
      final inv = 255 - a;
      rgb[o++] = (rgba[i] * a + 255 * inv) ~/ 255;
      rgb[o++] = (rgba[i + 1] * a + 255 * inv) ~/ 255;
      rgb[o++] = (rgba[i + 2] * a + 255 * inv) ~/ 255;
    }
  }
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgb.buffer,
    numChannels: 3,
  );
  return img.encodeJpg(image, quality: quality);
}

/// Encodes [image] in [format]. JPEG encoding runs in a background isolate.
Future<Uint8List> encodeImage(
  ui.Image image,
  ImageOutputFormat format,
  int quality,
) async {
  if (format == ImageOutputFormat.png) {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('PNG encoding failed');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) throw StateError('Pixel read failed');
  final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final w = image.width;
  final h = image.height;
  return Isolate.run(() => encodeJpegFromRgba(rgba, w, h, quality));
}

/// Resizes and re-encodes photos according to [MediaProcessingOptions].
class ImageProcessor {
  /// Creates a processor.
  const ImageProcessor();

  /// Returns the processed copy of [media], or [media] itself when it is a
  /// video, has no local file, cannot be decoded, or processing would not
  /// make it smaller (see [MediaProcessingOptions.skipIfSmaller]).
  Future<PickedMedia> process(
      PickedMedia media, MediaProcessingOptions options) async {
    final path = media.path;
    if (media.isVideo || path == null) return media;
    ui.Image? decoded;
    ui.Image? scaled;
    try {
      final bytes = await File(path).readAsBytes();
      decoded = await decodeImageBytes(bytes);
      final target = fitWithin(
          decoded.width, decoded.height, options.maxWidth, options.maxHeight);
      final resized =
          target.width != decoded.width || target.height != decoded.height;
      final source = resized
          ? scaled = await scaleImage(decoded, target.width, target.height)
          : decoded;
      final encoded =
          await encodeImage(source, options.format, options.quality);
      if (!resized &&
          options.skipIfSmaller &&
          media.sizeBytes > 0 &&
          encoded.length >= media.sizeBytes) {
        return media;
      }
      final isJpeg = options.format == ImageOutputFormat.jpeg;
      final ext = isJpeg ? 'jpg' : 'png';
      final base = _baseName(media.name);
      final file = await newProcessedFile(base, ext);
      await file.writeAsBytes(encoded, flush: true);
      return media.copyWith(
        uri: file.uri.toString(),
        path: file.path,
        name: '$base.$ext',
        mimeType: isJpeg ? 'image/jpeg' : 'image/png',
        width: source.width,
        height: source.height,
        sizeBytes: encoded.length,
        isTemporary: true,
      );
    } on Object {
      // Undecodable (for example an unsupported format) or I/O failure:
      // hand back the original rather than failing the whole pick.
      return media;
    } finally {
      decoded?.dispose();
      scaled?.dispose();
    }
  }

  static String _baseName(String name) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return base.isEmpty ? 'photo' : base;
  }
}
