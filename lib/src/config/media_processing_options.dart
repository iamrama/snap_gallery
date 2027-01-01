import 'package:flutter/foundation.dart';

/// File format written by image processing.
enum ImageOutputFormat {
  /// JPEG (lossy, smallest). Transparency is flattened onto white.
  jpeg,

  /// PNG (lossless, keeps transparency).
  png,
}

/// Resize / re-encode photos before they are returned.
///
/// Only photos are processed; videos are returned unchanged. Processing
/// works on a temporary copy, never on the original in the photo library.
/// Photos that cannot be decoded are returned unchanged.
@immutable
class MediaProcessingOptions {
  /// Creates processing options.
  const MediaProcessingOptions({
    this.maxWidth,
    this.maxHeight,
    this.quality = 85,
    this.format = ImageOutputFormat.jpeg,
    this.skipIfSmaller = true,
  })  : assert(maxWidth == null || maxWidth > 0),
        assert(maxHeight == null || maxHeight > 0),
        assert(quality >= 1 && quality <= 100, 'quality must be 1..100');

  /// Longest allowed width in pixels. The aspect ratio is kept.
  final int? maxWidth;

  /// Longest allowed height in pixels. The aspect ratio is kept.
  final int? maxHeight;

  /// JPEG quality, 1 to 100. Ignored for PNG.
  final int quality;

  /// Output format.
  final ImageOutputFormat format;

  /// When true, a photo that already fits within [maxWidth] x [maxHeight] is
  /// still re-encoded only if the result is smaller than the original.
  final bool skipIfSmaller;

  @override
  bool operator ==(Object other) =>
      other is MediaProcessingOptions &&
      other.maxWidth == maxWidth &&
      other.maxHeight == maxHeight &&
      other.quality == quality &&
      other.format == format &&
      other.skipIfSmaller == skipIfSmaller;

  @override
  int get hashCode =>
      Object.hash(maxWidth, maxHeight, quality, format, skipIfSmaller);
}
