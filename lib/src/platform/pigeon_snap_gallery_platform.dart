import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../models/enums.dart';
import '../models/media_album.dart';
import '../models/media_asset.dart';
import '../models/media_page.dart';
import '../models/media_permission_status.dart';
import '../models/picked_media.dart';
import '../models/snap_gallery_exception.dart';
import '../models/snap_gallery_filter.dart';
import 'messages.g.dart';
import 'snap_gallery_platform.dart';

/// [SnapGalleryPlatform] backed by the Pigeon-generated host API. Normalises
/// native messages into the public Dart models and native errors into
/// [SnapGalleryException].
class PigeonSnapGalleryPlatform implements SnapGalleryPlatform {
  /// Creates the platform. [api] can be injected for tests.
  PigeonSnapGalleryPlatform({SnapGalleryHostApi? api})
      : _api = api ?? SnapGalleryHostApi() {
    SnapGalleryFlutterApi.setUp(_FlutterHandler(_changes));
  }

  final SnapGalleryHostApi _api;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get libraryChanges => _changes.stream;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw SnapGalleryException(
        SnapGalleryException.codeFromNative(e.code),
        e.message ?? 'Native error ${e.code}',
        nativeCode: e.code,
        details: e.details,
      );
    }
  }

  // ------------------------------------------------------------ mapping

  static PickMediaTypeMessage _mt(PickerMediaType t) {
    switch (t) {
      case PickerMediaType.images:
        return PickMediaTypeMessage.images;
      case PickerMediaType.videos:
        return PickMediaTypeMessage.videos;
      case PickerMediaType.imagesAndVideos:
        return PickMediaTypeMessage.imagesAndVideos;
    }
  }

  static MediaPermissionStatus _status(PermissionStatusMessage s) {
    switch (s) {
      case PermissionStatusMessage.notDetermined:
        return MediaPermissionStatus.notDetermined;
      case PermissionStatusMessage.granted:
        return MediaPermissionStatus.granted;
      case PermissionStatusMessage.limited:
        return MediaPermissionStatus.limited;
      case PermissionStatusMessage.denied:
        return MediaPermissionStatus.denied;
      case PermissionStatusMessage.restricted:
        return MediaPermissionStatus.restricted;
      case PermissionStatusMessage.unavailable:
        return MediaPermissionStatus.unavailable;
    }
  }

  static MediaType _type(MediaTypeMessage t) =>
      t == MediaTypeMessage.video ? MediaType.video : MediaType.image;

  static DateTime? _date(int ms) =>
      ms <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  static MediaAsset _asset(AssetMessage m) => MediaAsset(
        id: m.id,
        type: _type(m.type),
        width: m.width,
        height: m.height,
        duration: Duration(milliseconds: m.durationMs),
        createdAt: _date(m.createdAtMs),
        mimeType: m.mimeType,
        name: m.name,
        sizeBytes: m.sizeBytes,
      );

  static PickedMedia _picked(PickedMediaMessage m) => PickedMedia(
        id: m.id,
        uri: m.uri,
        path: m.path,
        name: m.name,
        mimeType: m.mimeType,
        type: _type(m.type),
        width: m.width,
        height: m.height,
        duration: Duration(milliseconds: m.durationMs),
        sizeBytes: m.sizeBytes,
        createdAt: _date(m.createdAtMs),
        isTemporary: m.isTemporary,
      );

  // ----------------------------------------------------------- interface

  @override
  Future<MediaPermissionStatus> getPermissionStatus(
          PickerMediaType mediaType) =>
      _guard(() async => _status(await _api.getPermissionStatus(
          PermissionRequestMessage(mediaType: _mt(mediaType)))));

  @override
  Future<MediaPermissionStatus> requestPermission(PickerMediaType mediaType) =>
      _guard(() async => _status(await _api
          .requestPermission(PermissionRequestMessage(mediaType: _mt(mediaType)))));

  @override
  Future<MediaPermissionStatus> manageLimitedAccess(
          PickerMediaType mediaType) =>
      _guard(() async => _status(await _api.manageLimitedAccess(
          PermissionRequestMessage(mediaType: _mt(mediaType)))));

  @override
  Future<void> openAppSettings() => _guard(_api.openAppSettings);

  @override
  Future<List<MediaAlbum>> getAlbums(PickerMediaType mediaType) =>
      _guard(() async {
        final albums =
            await _api.queryAlbums(AlbumQueryMessage(mediaType: _mt(mediaType)));
        return albums
            .map((a) => MediaAlbum(
                  id: a.id,
                  name: a.name,
                  assetCount: a.assetCount,
                  coverAssetId: a.coverAssetId,
                ))
            .toList(growable: false);
      });

  @override
  Future<MediaPage> getAssets(
    SnapGalleryFilter filter, {
    String? cursor,
    required String requestId,
  }) =>
      _guard(() async {
        final page = await _api.queryAssets(QueryMessage(
          albumId: filter.albumId == MediaAlbum.recentId ? null : filter.albumId,
          mediaType: _mt(filter.mediaType),
          sort: filter.sort == SortOrder.newestFirst
              ? SortOrderMessage.newestFirst
              : SortOrderMessage.oldestFirst,
          cursor: cursor,
          pageSize: filter.pageSize,
          searchQuery: (filter.searchQuery ?? '').trim().isEmpty
              ? null
              : filter.searchQuery!.trim(),
          requestId: requestId,
        ));
        return MediaPage(
          items: page.assets.map(_asset).toList(growable: false),
          nextCursor: page.nextCursor,
          totalCount: page.totalCount,
        );
      });

  @override
  Future<Uint8List?> loadThumbnail(
    String assetId,
    int width,
    int height,
    String requestId,
  ) =>
      _guard(() => _api.loadThumbnail(ThumbnailRequestMessage(
            assetId: assetId,
            width: width,
            height: height,
            requestId: requestId,
          )));

  @override
  Future<List<PickedMedia>> loadSelectedMedia(List<String> assetIds) =>
      _guard(() async {
        final res = await _api
            .loadSelectedMedia(LoadSelectedMessage(assetIds: assetIds));
        return res.map(_picked).toList(growable: false);
      });

  @override
  Future<List<PickedMedia>> exportToCache(List<String> uris) =>
      _guard(() async {
        final res = await _api.exportToCache(ExportMessage(uris: uris));
        return res.map(_picked).toList(growable: false);
      });

  @override
  Future<List<PickedMedia>?> openSystemPicker({
    required PickerMediaType mediaType,
    required bool allowMultiple,
    required int maxCount,
    required bool copyToCache,
  }) =>
      _guard(() async {
        final res = await _api.openSystemPicker(SystemPickerMessage(
          mediaType: _mt(mediaType),
          allowMultiple: allowMultiple,
          maxCount: maxCount,
          copyToCache: copyToCache,
        ));
        return res?.map(_picked).toList(growable: false);
      });

  @override
  Future<PickedMedia?> openCamera({
    required bool captureVideo,
    required bool preferFrontCamera,
  }) =>
      _guard(() async {
        final res = await _api.openCamera(CameraMessage(
          captureVideo: captureVideo,
          preferFrontCamera: preferFrontCamera,
        ));
        return res == null ? null : _picked(res);
      });

  @override
  Future<void> cancelRequests(List<String> requestIds) =>
      _guard(() => _api.cancelRequests(requestIds));

  @override
  Future<void> clearExportCache() => _guard(_api.clearExportCache);
}

class _FlutterHandler implements SnapGalleryFlutterApi {
  _FlutterHandler(this._sink);

  final StreamController<void> _sink;

  @override
  void onLibraryChanged() {
    if (!_sink.isClosed) _sink.add(null);
  }
}
