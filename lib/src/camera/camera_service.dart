import 'dart:io';

import '../models/enums.dart';
import '../models/picked_media.dart';
import '../platform/snap_gallery_platform.dart';

/// Captures photos / videos with the system camera UI.
///
/// The native camera screens provide live preview, front / rear switching,
/// flash control and retake / use actions. The captured file is written to
/// the app cache, never to the photo library.
class CameraService {
  /// Creates the service.
  const CameraService(this._platform);

  final SnapGalleryPlatform _platform;

  /// Opens the camera. Returns null if the user cancels.
  Future<PickedMedia?> capture({
    bool video = false,
    bool preferFrontCamera = false,
  }) =>
      _platform.openCamera(
        captureVideo: video,
        preferFrontCamera: preferFrontCamera,
      );
}

/// A photo or video recorded by SnapGallery's own camera screen.
class CameraCapture {
  /// Creates a capture.
  const CameraCapture({
    required this.path,
    required this.isVideo,
    this.duration = Duration.zero,
    this.width = 0,
    this.height = 0,
  });

  /// Absolute path of the file in the app cache.
  final String path;

  /// Whether this is a video.
  final bool isVideo;

  /// Recording length for videos.
  final Duration duration;

  /// Pixel width for photos, or 0 if unknown.
  final int width;

  /// Pixel height for photos, or 0 if unknown.
  final int height;
}

/// MIME type guessed from a file extension.
String mimeTypeForPath(String path, {required bool video}) {
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'heic':
      return 'image/heic';
    case 'webp':
      return 'image/webp';
    case 'mp4':
      return 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case '3gp':
      return 'video/3gpp';
    default:
      return video ? 'video/mp4' : 'image/jpeg';
  }
}

/// Describes a [CameraCapture] as a [PickedMedia].
PickedMedia pickedMediaFromCapture(CameraCapture capture) {
  final file = File(capture.path);
  var size = 0;
  try {
    size = file.lengthSync();
  } on FileSystemException {
    size = 0;
  }
  final slash = capture.path.lastIndexOf(RegExp(r'[\\/]'));
  return PickedMedia(
    id: 'camera-${DateTime.now().microsecondsSinceEpoch}',
    uri: file.uri.toString(),
    path: capture.path,
    name: capture.path.substring(slash + 1),
    mimeType: mimeTypeForPath(capture.path, video: capture.isVideo),
    type: capture.isVideo ? MediaType.video : MediaType.image,
    width: capture.width,
    height: capture.height,
    duration: capture.duration,
    sizeBytes: size,
    createdAt: DateTime.now(),
    isTemporary: true,
  );
}
