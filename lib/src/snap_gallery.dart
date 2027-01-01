import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'camera/camera_service.dart';
import 'config/snap_gallery_config.dart';
import 'models/enums.dart';
import 'models/media_album.dart';
import 'models/media_page.dart';
import 'models/media_permission_status.dart';
import 'models/picked_media.dart';
import 'models/snap_gallery_exception.dart';
import 'models/snap_gallery_filter.dart';
import 'models/snap_gallery_result.dart';
import 'permissions/permission_service.dart';
import 'processing/image_processor.dart';
import 'processing/result_pipeline.dart';
import 'platform/platform_registry.dart';
import 'platform/snap_gallery_platform.dart';
import 'ui/gallery_screen.dart';

/// Entry point of the SnapGallery SDK.
///
/// Both picker modes use the same API and return the same models:
///
/// ```dart
/// final result = await SnapGallery.pickImages(
///   context,
///   config: const SnapGalleryConfig(maxSelection: 5),
/// );
/// if (result == null) return; // user cancelled
/// for (final media in result.items) { print(media.uri); }
/// ```
///
/// No data ever leaves the device; the SDK has no network access, analytics
/// or telemetry.
abstract final class SnapGallery {
  /// Replaces the platform implementation. Only for tests.
  @visibleForTesting
  static set platformForTesting(SnapGalleryPlatform platform) {
    SnapGalleryRegistry.platform = platform;
  }

  static SnapGalleryPlatform get _platform => SnapGalleryRegistry.platform;

  /// Picks photos. Returns null if the user cancels.
  static Future<SnapGalleryResult?> pickImages(
    BuildContext context, {
    SnapGalleryConfig config = const SnapGalleryConfig(),
  }) =>
      _pick(context, _withMedia(config, PickerMediaType.images));

  /// Picks videos. Returns null if the user cancels.
  static Future<SnapGalleryResult?> pickVideos(
    BuildContext context, {
    SnapGalleryConfig config = const SnapGalleryConfig(),
  }) =>
      _pick(context, _withMedia(config, PickerMediaType.videos));

  /// Picks photos and videos. Returns null if the user cancels.
  static Future<SnapGalleryResult?> pickMedia(
    BuildContext context, {
    SnapGalleryConfig config = const SnapGalleryConfig(),
  }) =>
      _pick(context, _withMedia(config, PickerMediaType.imagesAndVideos));

  /// Opens the system camera and returns the captured media, or null if the
  /// user cancels. The file is a temporary file in the app cache.
  ///
  /// Throws [SnapGalleryException] with
  /// [SnapGalleryErrorCode.cameraUnavailable] when no camera exists.
  static Future<PickedMedia?> openCamera({
    bool captureVideo = false,
    bool preferFrontCamera = false,
  }) =>
      CameraService(_platform).capture(
        video: captureVideo,
        preferFrontCamera: preferFrontCamera,
      );

  /// Lists albums containing at least one asset of [mediaType]. Requests
  /// permission first if it has not been decided yet.
  ///
  /// Throws [SnapGalleryException] ([SnapGalleryErrorCode.permissionDenied])
  /// when access is not available.
  static Future<List<MediaAlbum>> getAlbums({
    PickerMediaType mediaType = PickerMediaType.imagesAndVideos,
  }) async {
    await _ensureAccess(mediaType);
    return _platform.getAlbums(mediaType);
  }

  /// Fetches one page of assets (cursor pagination). Pass the previous
  /// page's [MediaPage.nextCursor] as [cursor] for the next page.
  static Future<MediaPage> getAssets({
    SnapGalleryFilter filter = const SnapGalleryFilter(),
    String? cursor,
  }) async {
    await _ensureAccess(filter.mediaType);
    return _platform.getAssets(
      filter,
      cursor: cursor,
      requestId: 'api-${DateTime.now().microsecondsSinceEpoch}',
    );
  }

  /// Loads a small thumbnail (JPEG bytes) for an asset id from
  /// [getAssets]. Pair it with [Image.memory], or use `SnapGalleryThumbnail`.
  static Future<Uint8List?> loadThumbnail(
    String assetId, {
    int width = 256,
    int height = 256,
  }) =>
      _platform.loadThumbnail(
        assetId,
        width,
        height,
        'api-thumb-${DateTime.now().microsecondsSinceEpoch}',
      );

  /// Prompts for media permission when it has not been decided yet and
  /// returns the resulting status. Never prompts twice for a decided state.
  static Future<MediaPermissionStatus> requestPermission({
    PickerMediaType mediaType = PickerMediaType.imagesAndVideos,
  }) =>
      PermissionService(_platform).request(mediaType);

  /// Returns the current permission status without prompting.
  static Future<MediaPermissionStatus> getPermissionStatus({
    PickerMediaType mediaType = PickerMediaType.imagesAndVideos,
  }) =>
      PermissionService(_platform).status(mediaType);

  /// Opens this app's page in the system settings.
  static Future<void> openAppSettings() => _platform.openAppSettings();

  /// Copies [items] into the app cache and returns copies of them whose
  /// [PickedMedia.path] is set. Order is preserved. The files are temporary
  /// and removed by [clearCache]; nothing is written to permanent storage.
  static Future<List<PickedMedia>> exportToCache(
      List<PickedMedia> items) async {
    if (items.isEmpty) return const <PickedMedia>[];
    final exported =
        await _platform.exportToCache(items.map((m) => m.uri).toList());
    final result = <PickedMedia>[];
    for (var i = 0; i < items.length && i < exported.length; i++) {
      result.add(exported[i].copyWith(id: items[i].id));
    }
    return result;
  }

  /// Deletes every file created by the export cache and camera.
  static Future<void> clearCache() async {
    await _platform.clearExportCache();
    await clearProcessedFiles();
  }

  /// Emits when the device media library changes while the app is running.
  static Stream<void> get libraryChanges => _platform.libraryChanges;

  // ----------------------------------------------------------- internals

  static SnapGalleryConfig _withMedia(
          SnapGalleryConfig config, PickerMediaType type) =>
      config.copyWith(filter: config.filter.copyWith(mediaType: type));

  static Future<void> _ensureAccess(PickerMediaType mediaType) async {
    final status = await PermissionService(_platform).request(mediaType);
    if (!status.hasAccess) {
      throw SnapGalleryException(
        SnapGalleryErrorCode.permissionDenied,
        'Media access is ${status.name}.',
      );
    }
  }

  static Future<SnapGalleryResult?> _pick(
    BuildContext context,
    SnapGalleryConfig config,
  ) async {
    if (config.mode == PickerMode.system) {
      final items = await _platform.openSystemPicker(
        mediaType: config.filter.mediaType,
        allowMultiple: config.allowMultiple,
        maxCount: config.effectiveMax,
        copyToCache: config.exportOptions.copyToCache,
      );
      if (items == null) return null;
      return ResultPipeline(platform: _platform, config: config)
          .finalize(items, mode: PickerMode.system);
    }
    if (!context.mounted) return null;
    return Navigator.of(context, rootNavigator: true).push<SnapGalleryResult>(
      MaterialPageRoute<SnapGalleryResult>(
        fullscreenDialog: true,
        builder: (_) => SnapGalleryScreen(config: config, platform: _platform),
      ),
    );
  }
}
