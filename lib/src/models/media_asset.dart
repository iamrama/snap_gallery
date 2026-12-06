import 'enums.dart';

/// A lightweight description of an item in the device media library.
///
/// This is what [MediaPage]s contain. It carries no file path; use the picker
/// (or `SnapGallery.exportToCache`) to obtain a [PickedMedia].
class MediaAsset {
  /// Creates a [MediaAsset].
  const MediaAsset({
    required this.id,
    required this.type,
    this.width = 0,
    this.height = 0,
    this.duration = Duration.zero,
    this.createdAt,
    this.mimeType = '',
    this.name = '',
    this.sizeBytes = 0,
    this.filePath,
  });

  /// Stable platform identifier (MediaStore `_ID`, PhotoKit `localIdentifier`).
  final String id;

  /// Image or video.
  final MediaType type;

  /// Pixel width, or 0 if unknown.
  final int width;

  /// Pixel height, or 0 if unknown.
  final int height;

  /// Video duration; [Duration.zero] for images.
  final Duration duration;

  /// When the item was added to the library, if known.
  final DateTime? createdAt;

  /// MIME type, or empty if unknown.
  final String mimeType;

  /// Display file name, or empty if unknown.
  final String name;

  /// Size in bytes, or 0 if unknown.
  final int sizeBytes;

  /// Local file path for items that are not part of the media library (for
  /// example photos just captured with the camera). Null for library items.
  final String? filePath;

  /// Whether this is a video.
  bool get isVideo => type == MediaType.video;

  /// Whether this item was captured by the camera and lives in app storage.
  bool get isCaptured => filePath != null;

  @override
  bool operator ==(Object other) =>
      other is MediaAsset && other.id == id && other.filePath == filePath;

  @override
  int get hashCode => Object.hash(id, filePath);

  @override
  String toString() => 'MediaAsset($id, $type)';
}
