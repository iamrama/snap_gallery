import 'dart:typed_data';

import '../models/enums.dart';
import '../models/media_album.dart';
import '../models/media_page.dart';
import '../models/media_permission_status.dart';
import '../models/picked_media.dart';
import '../models/snap_gallery_filter.dart';

/// Platform abstraction used by the Dart layer, expressed purely in public
/// model types. The Pigeon-backed implementation lives in
/// `pigeon_snap_gallery_platform.dart`; tests supply fakes.
abstract class SnapGalleryPlatform {
  /// Current permission state for [mediaType].
  Future<MediaPermissionStatus> getPermissionStatus(PickerMediaType mediaType);

  /// Prompts the user if needed and returns the resulting state.
  Future<MediaPermissionStatus> requestPermission(PickerMediaType mediaType);

  /// Lets the user extend limited access.
  Future<MediaPermissionStatus> manageLimitedAccess(PickerMediaType mediaType);

  /// Opens the app's system settings page.
  Future<void> openAppSettings();

  /// Albums that contain at least one asset of [mediaType].
  Future<List<MediaAlbum>> getAlbums(PickerMediaType mediaType);

  /// One page of assets.
  Future<MediaPage> getAssets(
    SnapGalleryFilter filter, {
    String? cursor,
    required String requestId,
  });

  /// A small JPEG for the asset, or null if unavailable / cancelled.
  Future<Uint8List?> loadThumbnail(
    String assetId,
    int width,
    int height,
    String requestId,
  );

  /// Resolves asset ids into [PickedMedia] (metadata + URI). Missing assets
  /// are omitted. Order of the input is preserved.
  Future<List<PickedMedia>> loadSelectedMedia(List<String> assetIds);

  /// Copies the given URIs into the app cache.
  Future<List<PickedMedia>> exportToCache(List<String> uris);

  /// Opens the system picker. Returns null if cancelled.
  Future<List<PickedMedia>?> openSystemPicker({
    required PickerMediaType mediaType,
    required bool allowMultiple,
    required int maxCount,
    required bool copyToCache,
  });

  /// Opens the system camera. Returns null if cancelled.
  Future<PickedMedia?> openCamera({
    required bool captureVideo,
    required bool preferFrontCamera,
  });

  /// Cancels in-flight native work identified by request ids.
  Future<void> cancelRequests(List<String> requestIds);

  /// Deletes every file in the plugin's export cache.
  Future<void> clearExportCache();

  /// Emits whenever the native media library changes.
  Stream<void> get libraryChanges;
}
