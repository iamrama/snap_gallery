import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/platform/snap_gallery_platform.dart';

/// A valid 1x1 PNG so `Image.memory` can decode it in widget tests.
final Uint8List kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// In-memory [SnapGalleryPlatform] for tests. Never used by the SDK itself.
class FakePlatform implements SnapGalleryPlatform {
  FakePlatform({
    int assetCount = 10,
    this.permission = MediaPermissionStatus.granted,
    this.requestResult = MediaPermissionStatus.granted,
    List<MediaAlbum>? albums,
    Map<String, List<MediaAsset>>? albumAssets,
  })  : library = _generate(assetCount),
        _albums = albums,
        _albumAssets = albumAssets ?? <String, List<MediaAsset>>{};

  static List<MediaAsset> _generate(int n, {String prefix = ''}) =>
      List<MediaAsset>.generate(
        n,
        (i) => MediaAsset(
          id: '$prefix$i',
          type: i % 5 == 4 ? MediaType.video : MediaType.image,
          width: 1000,
          height: 800,
          duration: i % 5 == 4 ? const Duration(seconds: 12) : Duration.zero,
          name: 'IMG_$prefix$i.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 1000 + i,
        ),
      );

  MediaPermissionStatus permission;
  MediaPermissionStatus requestResult;
  List<MediaAsset> library;
  final List<MediaAlbum>? _albums;
  final Map<String, List<MediaAsset>> _albumAssets;

  /// Recorded calls.
  final List<String> requestedPermissions = <String>[];
  final List<String> cancelled = <String>[];
  final List<String?> queriedAlbumIds = <String?>[];
  final List<int> returnedPageSizes = <int>[];
  int openSettingsCalls = 0;
  int cameraCalls = 0;
  int clearCacheCalls = 0;

  /// Configure results.
  PickedMedia? cameraResult;
  SnapGalleryException? cameraError;
  List<PickedMedia>? systemResult;
  bool? lastSystemAllowMultiple;
  int? lastSystemMaxCount;
  bool? lastSystemCopyToCache;
  PickerMediaType? lastSystemMediaType;
  Completer<void>? holdAssets;

  final StreamController<void> _changes = StreamController<void>.broadcast();

  void emitLibraryChange() => _changes.add(null);

  @override
  Stream<void> get libraryChanges => _changes.stream;

  @override
  Future<MediaPermissionStatus> getPermissionStatus(PickerMediaType t) async =>
      permission;

  @override
  Future<MediaPermissionStatus> requestPermission(PickerMediaType t) async {
    requestedPermissions.add(t.name);
    permission = requestResult;
    return permission;
  }

  @override
  Future<MediaPermissionStatus> manageLimitedAccess(PickerMediaType t) async =>
      permission;

  @override
  Future<void> openAppSettings() async => openSettingsCalls++;

  @override
  Future<List<MediaAlbum>> getAlbums(PickerMediaType t) async =>
      _albums ??
      <MediaAlbum>[
        MediaAlbum(
          id: MediaAlbum.recentId,
          name: 'Recent',
          assetCount: library.length,
          coverAssetId: library.isEmpty ? null : library.first.id,
        ),
      ];

  @override
  Future<MediaPage> getAssets(
    SnapGalleryFilter filter, {
    String? cursor,
    required String requestId,
  }) async {
    queriedAlbumIds.add(filter.albumId);
    final hold = holdAssets;
    if (hold != null) await hold.future;
    var source = filter.albumId == null || filter.albumId == MediaAlbum.recentId
        ? library
        : (_albumAssets[filter.albumId] ?? const <MediaAsset>[]);
    source = source.where((a) {
      if (filter.mediaType == PickerMediaType.images) return !a.isVideo;
      if (filter.mediaType == PickerMediaType.videos) return a.isVideo;
      return true;
    }).toList();
    final q = filter.searchQuery?.toLowerCase();
    if (q != null && q.isNotEmpty) {
      source = source.where((a) => a.name.toLowerCase().contains(q)).toList();
    }
    final offset = int.tryParse(cursor ?? '0') ?? 0;
    final end = (offset + filter.pageSize).clamp(0, source.length);
    final items = source.sublist(offset.clamp(0, source.length), end);
    returnedPageSizes.add(items.length);
    return MediaPage(
      items: items,
      nextCursor: end < source.length ? '$end' : null,
      totalCount: cursor == null ? source.length : 0,
    );
  }

  @override
  Future<Uint8List?> loadThumbnail(
          String assetId, int width, int height, String requestId) async =>
      kTinyPng;

  PickedMedia pickedFor(MediaAsset a) => PickedMedia(
        id: a.id,
        uri: 'content://media/external/images/media/${a.id}',
        name: a.name,
        type: a.type,
        mimeType: a.mimeType,
        width: a.width,
        height: a.height,
        sizeBytes: a.sizeBytes,
      );

  @override
  Future<List<PickedMedia>> loadSelectedMedia(List<String> assetIds) async {
    final byId = <String, MediaAsset>{
      for (final a in library) a.id: a,
      for (final list in _albumAssets.values)
        for (final a in list) a.id: a,
    };
    return <PickedMedia>[
      for (final id in assetIds)
        if (byId[id] != null) pickedFor(byId[id]!),
    ];
  }

  @override
  Future<List<PickedMedia>> exportToCache(List<String> uris) async => <PickedMedia>[
        for (final u in uris)
          PickedMedia(
            id: 'exported',
            uri: 'file:///cache/${u.hashCode}.jpg',
            path: '/cache/${u.hashCode}.jpg',
            name: '${u.hashCode}.jpg',
            type: MediaType.image,
            isTemporary: true,
          ),
      ];

  @override
  Future<List<PickedMedia>?> openSystemPicker({
    required PickerMediaType mediaType,
    required bool allowMultiple,
    required int maxCount,
    required bool copyToCache,
  }) async {
    lastSystemMediaType = mediaType;
    lastSystemAllowMultiple = allowMultiple;
    lastSystemMaxCount = maxCount;
    lastSystemCopyToCache = copyToCache;
    return systemResult;
  }

  @override
  Future<PickedMedia?> openCamera({
    required bool captureVideo,
    required bool preferFrontCamera,
  }) async {
    cameraCalls++;
    final error = cameraError;
    if (error != null) throw error;
    return cameraResult;
  }

  @override
  Future<void> cancelRequests(List<String> requestIds) async =>
      cancelled.addAll(requestIds);

  @override
  Future<void> clearExportCache() async => clearCacheCalls++;
}
