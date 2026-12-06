import '../thumbnails/thumbnail_loader.dart';
import 'pigeon_snap_gallery_platform.dart';
import 'snap_gallery_platform.dart';

/// Holds the active [SnapGalleryPlatform] and the shared [ThumbnailLoader].
class SnapGalleryRegistry {
  SnapGalleryRegistry._();

  static SnapGalleryPlatform? _platform;
  static ThumbnailLoader? _loader;

  /// The active platform (Pigeon-backed unless overridden for tests).
  static SnapGalleryPlatform get platform =>
      _platform ??= PigeonSnapGalleryPlatform();

  /// Replaces the platform (tests). Resets the shared thumbnail loader.
  static set platform(SnapGalleryPlatform value) {
    _platform = value;
    _loader?.dispose();
    _loader = null;
  }

  /// Shared, bounded thumbnail loader used by public thumbnail widgets.
  static ThumbnailLoader get loader =>
      _loader ??= ThumbnailLoader(platform: platform);
}
