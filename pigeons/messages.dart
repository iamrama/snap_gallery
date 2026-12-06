// Pigeon definition for SnapGallery.
//
// Regenerate bindings with:
//   dart run pigeon --input pigeons/messages.dart
//
// (or run tool/generate_pigeon.sh / tool/generate_pigeon.ps1).
//
// The wire-level names declared here (class/enum names, method names, channel
// package name) are relied upon by the hand-written native code. Keep them in
// sync with android/ and ios/.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/platform/messages.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/src/main/kotlin/com/iamrama/snapgallery/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.iamrama.snapgallery'),
    swiftOut: 'ios/snap_gallery/Sources/snap_gallery/Messages.g.swift',
    dartPackageName: 'snap_gallery',
  ),
)

// ---------------------------------------------------------------- Enums

enum MediaTypeMessage { image, video }

enum PickMediaTypeMessage { images, videos, imagesAndVideos }

enum SortOrderMessage { newestFirst, oldestFirst }

enum PermissionStatusMessage {
  notDetermined,
  granted,
  limited,
  denied,
  restricted,
  unavailable,
}

// -------------------------------------------------------------- Messages

/// Lightweight description of a library asset. Unknown numeric values are 0
/// and unknown strings are empty.
class AssetMessage {
  AssetMessage({
    required this.id,
    required this.type,
    required this.width,
    required this.height,
    required this.durationMs,
    required this.createdAtMs,
    required this.mimeType,
    required this.name,
    required this.sizeBytes,
  });

  String id;
  MediaTypeMessage type;
  int width;
  int height;
  int durationMs;
  int createdAtMs;
  String mimeType;
  String name;
  int sizeBytes;
}

class AlbumMessage {
  AlbumMessage({
    required this.id,
    required this.name,
    required this.assetCount,
    this.coverAssetId,
  });

  String id;
  String name;
  int assetCount;
  String? coverAssetId;
}

class MediaPageMessage {
  MediaPageMessage({
    required this.assets,
    this.nextCursor,
    required this.totalCount,
  });

  List<AssetMessage> assets;
  String? nextCursor;
  int totalCount;
}

class QueryMessage {
  QueryMessage({
    this.albumId,
    required this.mediaType,
    required this.sort,
    this.cursor,
    required this.pageSize,
    this.searchQuery,
    required this.requestId,
  });

  String? albumId;
  PickMediaTypeMessage mediaType;
  SortOrderMessage sort;
  String? cursor;
  int pageSize;
  String? searchQuery;
  String requestId;
}

class AlbumQueryMessage {
  AlbumQueryMessage({required this.mediaType});

  PickMediaTypeMessage mediaType;
}

class ThumbnailRequestMessage {
  ThumbnailRequestMessage({
    required this.assetId,
    required this.width,
    required this.height,
    required this.requestId,
  });

  String assetId;
  int width;
  int height;
  String requestId;
}

class PermissionRequestMessage {
  PermissionRequestMessage({required this.mediaType});

  PickMediaTypeMessage mediaType;
}

class SystemPickerMessage {
  SystemPickerMessage({
    required this.mediaType,
    required this.allowMultiple,
    required this.maxCount,
    required this.copyToCache,
  });

  PickMediaTypeMessage mediaType;
  bool allowMultiple;
  int maxCount;
  bool copyToCache;
}

class CameraMessage {
  CameraMessage({required this.captureVideo, required this.preferFrontCamera});

  bool captureVideo;
  bool preferFrontCamera;
}

class LoadSelectedMessage {
  LoadSelectedMessage({required this.assetIds});

  List<String> assetIds;
}

class ExportMessage {
  ExportMessage({required this.uris});

  List<String> uris;
}

class PickedMediaMessage {
  PickedMediaMessage({
    required this.id,
    required this.uri,
    this.path,
    required this.name,
    required this.mimeType,
    required this.type,
    required this.width,
    required this.height,
    required this.durationMs,
    required this.sizeBytes,
    required this.createdAtMs,
    required this.isTemporary,
  });

  String id;
  String uri;
  String? path;
  String name;
  String mimeType;
  MediaTypeMessage type;
  int width;
  int height;
  int durationMs;
  int sizeBytes;
  int createdAtMs;
  bool isTemporary;
}

// ------------------------------------------------------------- Host API

@HostApi()
abstract class SnapGalleryHostApi {
  @async
  PermissionStatusMessage getPermissionStatus(PermissionRequestMessage request);

  @async
  PermissionStatusMessage requestPermission(PermissionRequestMessage request);

  /// Lets the user widen limited access (Android 14+ / iOS limited library).
  @async
  PermissionStatusMessage manageLimitedAccess(PermissionRequestMessage request);

  @async
  void openAppSettings();

  @async
  List<AlbumMessage> queryAlbums(AlbumQueryMessage query);

  @async
  MediaPageMessage queryAssets(QueryMessage query);

  @async
  Uint8List? loadThumbnail(ThumbnailRequestMessage request);

  @async
  List<PickedMediaMessage> loadSelectedMedia(LoadSelectedMessage request);

  @async
  List<PickedMediaMessage> exportToCache(ExportMessage request);

  /// Returns null when the user cancels.
  @async
  List<PickedMediaMessage>? openSystemPicker(SystemPickerMessage options);

  /// Returns null when the user cancels.
  @async
  PickedMediaMessage? openCamera(CameraMessage options);

  @async
  void cancelRequests(List<String> requestIds);

  @async
  void clearExportCache();
}

// ----------------------------------------------------------- Flutter API

@FlutterApi()
abstract class SnapGalleryFlutterApi {
  /// The media library changed (assets added, removed or edited).
  void onLibraryChanged();
}
