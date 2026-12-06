import 'enums.dart';

/// A media item chosen by the user.
///
/// A permanent local file path is **not** guaranteed. Always prefer [uri]; use
/// [path] only when it is non-null. To obtain a readable file for any item,
/// call `SnapGallery.exportToCache` (or set `ExportOptions.copyToCache`).
class PickedMedia {
  /// Creates a [PickedMedia].
  const PickedMedia({
    required this.id,
    required this.uri,
    required this.name,
    required this.type,
    this.path,
    this.mimeType = '',
    this.width = 0,
    this.height = 0,
    this.duration = Duration.zero,
    this.sizeBytes = 0,
    this.createdAt,
    this.isTemporary = false,
  });

  /// Stable identifier. For library assets this is the platform asset id.
  final String id;

  /// Content URI (`content://`), PhotoKit URI (`ph://`) or `file://` URI.
  final String uri;

  /// Absolute file path when the media is available as a local file (exported
  /// or captured), otherwise null.
  final String? path;

  /// File name including extension.
  final String name;

  /// MIME type, e.g. `image/jpeg`; empty if unknown.
  final String mimeType;

  /// Image or video.
  final MediaType type;

  /// Pixel width, or 0 if unknown.
  final int width;

  /// Pixel height, or 0 if unknown.
  final int height;

  /// Video duration; [Duration.zero] for images.
  final Duration duration;

  /// File size in bytes, or 0 if unknown.
  final int sizeBytes;

  /// Creation / added date if known.
  final DateTime? createdAt;

  /// Whether [path] points to a temporary cache file that the plugin may
  /// delete via `SnapGallery.clearCache`. Copy it if you need to keep it.
  final bool isTemporary;

  /// Whether this is a video.
  bool get isVideo => type == MediaType.video;

  /// Returns a copy with the given fields replaced.
  PickedMedia copyWith({
    String? id,
    String? uri,
    String? path,
    String? name,
    String? mimeType,
    MediaType? type,
    int? width,
    int? height,
    Duration? duration,
    int? sizeBytes,
    DateTime? createdAt,
    bool? isTemporary,
  }) {
    return PickedMedia(
      id: id ?? this.id,
      uri: uri ?? this.uri,
      path: path ?? this.path,
      name: name ?? this.name,
      mimeType: mimeType ?? this.mimeType,
      type: type ?? this.type,
      width: width ?? this.width,
      height: height ?? this.height,
      duration: duration ?? this.duration,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      createdAt: createdAt ?? this.createdAt,
      isTemporary: isTemporary ?? this.isTemporary,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PickedMedia && other.id == id && other.uri == uri;

  @override
  int get hashCode => Object.hash(id, uri);

  @override
  String toString() => 'PickedMedia($name, $type, $uri)';
}
