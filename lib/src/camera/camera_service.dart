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
