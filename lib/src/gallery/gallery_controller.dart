import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/snap_gallery_config.dart';
import '../processing/result_pipeline.dart';
import '../models/enums.dart';
import '../models/media_album.dart';
import '../models/media_asset.dart';
import '../models/media_permission_status.dart';
import '../models/picked_media.dart';
import '../models/snap_gallery_exception.dart';
import '../models/snap_gallery_filter.dart';
import '../models/snap_gallery_result.dart';
import '../platform/snap_gallery_platform.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'asset_grouping.dart';
import 'playable_source.dart';
import 'selection_controller.dart';

/// High-level state of the gallery screen.
enum GalleryStatus {
  /// Checking / requesting permission.
  initializing,

  /// Permission denied or restricted.
  permissionRequired,

  /// Loading the first page.
  loading,

  /// Assets are displayed.
  ready,

  /// Access granted but no matching assets.
  empty,

  /// A query failed. See [GalleryController.error].
  error,
}

const String _smartPhotosId = '__smart_photos__';
const String _smartVideosId = '__smart_videos__';

/// State holder for the custom gallery. Owns paging, album switching,
/// permission flow and the [SelectionController]. UI-free.
class GalleryController extends ChangeNotifier {
  /// Creates a controller.
  GalleryController({
    required this.platform,
    required this.config,
    ThumbnailLoader? thumbnails,
    this.searchDebounce = const Duration(milliseconds: 300),
  })  : thumbnails = thumbnails ?? ThumbnailLoader(platform: platform),
        selection = SelectionController(
          maxCount: config.effectiveMax,
          allowMultiple: config.allowMultiple,
          limits: config.limits,
        ),
        _filter = config.filter,
        _baseMediaType = config.filter.mediaType,
        _groupByDate = config.groupByDate;

  /// Platform access.
  final SnapGalleryPlatform platform;

  /// Immutable configuration.
  final SnapGalleryConfig config;

  /// Shared thumbnail loader.
  final ThumbnailLoader thumbnails;

  /// Selection state.
  final SelectionController selection;

  /// Delay before a search query is executed.
  final Duration searchDebounce;

  SnapGalleryFilter _filter;
  final PickerMediaType _baseMediaType;
  bool _groupByDate;
  List<MediaAlbum> _smartAlbums = const <MediaAlbum>[];
  final Map<String, String> _editSources = <String, String>{};
  GalleryStatus _status = GalleryStatus.initializing;
  MediaPermissionStatus _permission = MediaPermissionStatus.notDetermined;
  List<MediaAlbum> _albums = const <MediaAlbum>[];
  MediaAlbum? _album;
  final List<MediaAsset> _assets = <MediaAsset>[];
  String? _cursor;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _totalCount = 0;
  Object? _error;
  int _generation = 0;
  int _requestCounter = 0;
  String? _activeRequestId;
  Timer? _searchTimer;
  Timer? _libraryTimer;
  StreamSubscription<void>? _librarySub;
  bool _disposed = false;
  final Map<String, PickedMedia> _captured = <String, PickedMedia>{};

  /// Current screen state.
  GalleryStatus get status => _status;

  /// Current permission.
  MediaPermissionStatus get permission => _permission;

  /// Available albums. With `SnapGalleryConfig.showSmartAlbums` the
  /// "All photos" / "All videos" entries follow the "Recent" album.
  List<MediaAlbum> get albums {
    if (_smartAlbums.isEmpty) return _albums;
    final at = _albums.indexWhere((a) => a.isRecent);
    return <MediaAlbum>[
      ..._albums.take(at + 1),
      ..._smartAlbums,
      ..._albums.skip(at + 1),
    ];
  }

  /// Current sort order.
  SortOrder get sort => _filter.sort;

  /// Whether the grid is grouped by day.
  bool get groupByDate => _groupByDate;

  /// The loaded assets split into day groups (see [groupByDate]).
  List<AssetGroup> get assetGroups => groupAssetsByDay(_assets);

  /// Selected album, or null for "Recent".
  MediaAlbum? get album => _album;

  /// Loaded assets (page by page).
  List<MediaAsset> get assets => List<MediaAsset>.unmodifiable(_assets);

  /// Number of loaded assets.
  int get assetCount => _assets.length;

  /// Asset at [index].
  MediaAsset assetAt(int index) => _assets[index];

  /// Whether another page is available.
  bool get hasMore => _hasMore;

  /// Whether a next page is being loaded.
  bool get loadingMore => _loadingMore;

  /// Total number of matching assets, when known.
  int get totalCount => _totalCount;

  /// Last error, if [status] is [GalleryStatus.error].
  Object? get error => _error;

  /// Current search text.
  String get searchQuery => _filter.searchQuery ?? '';

  /// Whether the user only granted access to selected assets.
  bool get isLimited => _permission == MediaPermissionStatus.limited;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _newRequestId() => 'q-${_requestCounter++}';

  // -------------------------------------------------------- lifecycle

  /// Checks permission (prompting the user only now, because the gallery has
  /// just been opened) and loads the first page.
  Future<void> initialize() async {
    _librarySub ??= platform.libraryChanges.listen((_) => _onLibraryChanged());
    _status = GalleryStatus.initializing;
    _notify();
    try {
      var status = await platform.getPermissionStatus(_filter.mediaType);
      if (status.canRequest) {
        status = await platform.requestPermission(_filter.mediaType);
      }
      _permission = status;
    } on SnapGalleryException catch (e) {
      _fail(e);
      return;
    }
    if (_disposed) return;
    if (!_permission.hasAccess) {
      _status = GalleryStatus.permissionRequired;
      _notify();
      return;
    }
    await _loadAlbums();
    await refresh();
  }

  /// Re-requests permission (or re-checks it after returning from settings).
  Future<void> retryPermission() async {
    try {
      var status = await platform.getPermissionStatus(_filter.mediaType);
      if (status.canRequest) {
        status = await platform.requestPermission(_filter.mediaType);
      }
      _permission = status;
    } on SnapGalleryException catch (e) {
      _fail(e);
      return;
    }
    if (_permission.hasAccess) {
      await _loadAlbums();
      await refresh();
    } else {
      _status = GalleryStatus.permissionRequired;
      _notify();
    }
  }

  /// Opens the app settings page.
  Future<void> openSettings() => platform.openAppSettings();

  /// Lets the user widen limited access, then reloads.
  Future<void> manageLimitedAccess() async {
    try {
      _permission = await platform.manageLimitedAccess(_filter.mediaType);
      await _loadAlbums();
      await refresh();
    } on SnapGalleryException catch (e) {
      _fail(e);
    }
  }

  Future<void> _loadSmartAlbums() async {
    if (!config.showSmartAlbums || _baseMediaType != PickerMediaType.imagesAndVideos) {
      _smartAlbums = const <MediaAlbum>[];
      return;
    }
    Future<MediaAlbum?> build(String id, String name, PickerMediaType type) async {
      try {
        final page = await platform.getAssets(
          _filter.copyWith(
            mediaType: type,
            clearAlbum: true,
            clearSearch: true,
            pageSize: 1,
          ),
          requestId: _newRequestId(),
        );
        if (page.totalCount <= 0 && page.items.isEmpty) return null;
        return MediaAlbum(
          id: id,
          name: name,
          assetCount: page.totalCount > 0 ? page.totalCount : page.items.length,
          coverAssetId: page.items.isEmpty ? null : page.items.first.id,
        );
      } on SnapGalleryException {
        return null;
      }
    }

    final photos = await build(_smartPhotosId, 'All photos', PickerMediaType.images);
    final videos = await build(_smartVideosId, 'All videos', PickerMediaType.videos);
    _smartAlbums = <MediaAlbum>[
      ?photos,
      ?videos,
    ];
  }

  Future<void> _loadAlbums() async {
    if (!config.showAlbums) return;
    try {
      _albums = await platform.getAlbums(_baseMediaType);
      await _loadSmartAlbums();
      if (_album != null && !albums.contains(_album)) _album = null;
      if (_album == null && _filter.albumId != null) {
        for (final a in _albums) {
          if (a.id == _filter.albumId) _album = a;
        }
      }
    } on SnapGalleryException catch (e) {
      _fail(e);
    }
  }

  // ---------------------------------------------------------- paging

  /// Reloads from the first page, cancelling any outdated query.
  Future<void> refresh() async {
    final generation = ++_generation;
    _cancelActive();
    final requestId = _activeRequestId = _newRequestId();
    _status = _assets.isEmpty ? GalleryStatus.loading : _status;
    _loadingMore = false;
    _notify();
    try {
      final page = await platform.getAssets(
        _filter,
        requestId: requestId,
      );
      if (generation != _generation || _disposed) return;
      _assets
        ..clear()
        ..addAll(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _totalCount = page.totalCount;
      _status = _assets.isEmpty ? GalleryStatus.empty : GalleryStatus.ready;
      _error = null;
      _notify();
    } on SnapGalleryException catch (e) {
      if (generation != _generation) return;
      if (e.code == SnapGalleryErrorCode.cancelled) return;
      _fail(e);
    }
  }

  /// Loads the next page if available.
  Future<void> loadMore() async {
    if (!_hasMore || _loadingMore || _status != GalleryStatus.ready) return;
    final generation = _generation;
    final requestId = _activeRequestId = _newRequestId();
    _loadingMore = true;
    _notify();
    try {
      final page = await platform.getAssets(
        _filter,
        cursor: _cursor,
        requestId: requestId,
      );
      if (generation != _generation || _disposed) return;
      _assets.addAll(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _loadingMore = false;
      _notify();
    } on SnapGalleryException catch (e) {
      if (generation != _generation) return;
      _loadingMore = false;
      if (e.code == SnapGalleryErrorCode.cancelled) return;
      _fail(e);
    }
  }

  void _cancelActive() {
    final id = _activeRequestId;
    if (id != null) {
      unawaited(platform.cancelRequests(<String>[id]).catchError((Object _) {}));
    }
  }

  void _fail(SnapGalleryException e) {
    if (_disposed) return;
    _error = e;
    _loadingMore = false;
    _status = e.code == SnapGalleryErrorCode.permissionDenied
        ? GalleryStatus.permissionRequired
        : GalleryStatus.error;
    _notify();
  }

  // ---------------------------------------------------------- albums

  /// Switches album. The current selection is kept.
  Future<void> selectAlbum(MediaAlbum? album) async {
    final target = (album == null || album.isRecent) ? null : album;
    final smartType = album?.id == _smartPhotosId
        ? PickerMediaType.images
        : album?.id == _smartVideosId
            ? PickerMediaType.videos
            : null;
    _album = target;
    _filter = _filter.copyWith(
      mediaType: smartType ?? _baseMediaType,
      albumId: smartType == null ? target?.id : null,
      clearAlbum: smartType != null || target == null,
    );
    _assets.clear();
    _cursor = null;
    _hasMore = false;
    await refresh();
  }

  // ------------------------------------------------------ sort / group

  /// Changes the sort order and reloads.
  Future<void> setSort(SortOrder order) async {
    if (order == _filter.sort) return;
    _filter = _filter.copyWith(sort: order);
    _assets.clear();
    _cursor = null;
    _hasMore = false;
    await refresh();
  }

  /// Turns day grouping on or off.
  void setGroupByDate(bool value) {
    if (value == _groupByDate) return;
    _groupByDate = value;
    _notify();
  }

  // ---------------------------------------------------------- search

  /// Sets the search text; the query runs after [searchDebounce].
  void setSearch(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(searchDebounce, () {
      final trimmed = text.trim();
      if (trimmed == (_filter.searchQuery ?? '')) return;
      _filter = trimmed.isEmpty
          ? _filter.copyWith(clearSearch: true)
          : _filter.copyWith(searchQuery: trimmed);
      unawaited(refresh());
    });
  }

  // --------------------------------------------------- library changes

  void _onLibraryChanged() {
    _libraryTimer?.cancel();
    _libraryTimer = Timer(const Duration(milliseconds: 600), () async {
      if (_disposed || !_permission.hasAccess) return;
      await _loadAlbums();
      await refresh();
      await _validateSelection();
    });
  }

  Future<void> _validateSelection() async {
    final ids = selection.items
        .where((a) => !a.isCaptured)
        .map((a) => a.id)
        .toList(growable: false);
    if (ids.isEmpty) return;
    try {
      final found = await platform.loadSelectedMedia(ids);
      if (_disposed) return;
      selection.retainLibraryIds(found.map((m) => m.id).toSet());
    } on SnapGalleryException {
      // Validation is best effort; the final pick re-validates.
    }
  }

  // ---------------------------------------------------------- camera

  /// Opens the system camera and adds the capture to the selection.
  /// Returns the capture, or null if cancelled or the limit is reached.
  Future<PickedMedia?> capture({required bool video}) async {
    final media = await platform.openCamera(
      captureVideo: video,
      preferFrontCamera: false,
    );
    if (media == null || _disposed) return null;
    addCaptured(media);
    return media;
  }

  /// Adds a photo or video captured by a camera to the selection. Returns
  /// the selection outcome; [SelectionChange.rejected] means a configured
  /// limit refused it (see `selection.lastViolation`).
  SelectionChange addCaptured(PickedMedia media) {
    _captured[media.id] = media;
    final asset = MediaAsset(
      id: media.id,
      type: media.type,
      width: media.width,
      height: media.height,
      duration: media.duration,
      createdAt: media.createdAt,
      mimeType: media.mimeType,
      name: media.name,
      sizeBytes: media.sizeBytes,
      filePath: media.path,
    );
    if (!config.allowMultiple) selection.clear();
    final change = selection.select(asset);
    if (change != SelectionChange.added) _captured.remove(media.id);
    return change;
  }

  // ------------------------------------------------- editing / playback

  /// A local file of [asset] to edit, exporting it first when it lives in
  /// the media library. Null if it cannot be read.
  Future<String?> pathForEditing(MediaAsset asset) async {
    final own = asset.filePath;
    if (own != null) return own;
    final cached = _editSources[asset.id];
    if (cached != null) return cached;
    final picked = await platform.loadSelectedMedia(<String>[asset.id]);
    if (picked.isEmpty) return null;
    final exported = await platform.exportToCache(<String>[picked.first.uri]);
    final path = exported.isEmpty ? null : exported.first.path;
    if (path != null) _editSources[asset.id] = path;
    return path;
  }

  /// Stores a cropped / rotated copy of [asset]; it replaces the original
  /// in the final result.
  void applyEdit(MediaAsset asset, EditedMedia edit) =>
      selection.setEdit(asset, edit);

  /// Resolves where [asset] (a video) can be played from.
  Future<PlayableSource?> resolvePlayable(MediaAsset asset) async {
    final own = asset.filePath;
    if (own != null) return PlayableSource.file(own);
    final picked = await platform.loadSelectedMedia(<String>[asset.id]);
    if (picked.isEmpty) return null;
    final uri = picked.first.uri;
    if (uri.startsWith('content://')) {
      return PlayableSource.content(Uri.parse(uri));
    }
    final exported = await platform.exportToCache(<String>[uri]);
    final path = exported.isEmpty ? null : exported.first.path;
    return path == null ? null : PlayableSource.file(path);
  }

  PickedMedia _withEdit(PickedMedia media, EditedMedia edit) {
    final dot = edit.path.lastIndexOf('.');
    final ext = dot < 0 ? '' : edit.path.substring(dot + 1).toLowerCase();
    final slash = edit.path.lastIndexOf(RegExp(r'[\\/]'));
    return media.copyWith(
      uri: Uri.file(edit.path).toString(),
      path: edit.path,
      name: edit.path.substring(slash + 1),
      mimeType: ext == 'png' ? 'image/png' : 'image/jpeg',
      width: edit.width,
      height: edit.height,
      sizeBytes: edit.sizeBytes,
      isTemporary: true,
    );
  }

  // ---------------------------------------------------------- result

  /// Resolves the selection into a [SnapGalleryResult], preserving selection
  /// order. Assets that vanished from the library are dropped.
  Future<SnapGalleryResult> buildResult() async {
    final libraryIds = selection.items
        .where((a) => !a.isCaptured)
        .map((a) => a.id)
        .toList(growable: false);
    final loaded = <String, PickedMedia>{};
    if (libraryIds.isNotEmpty) {
      final media = await platform.loadSelectedMedia(libraryIds);
      for (final m in media) {
        loaded[m.id] = m;
      }
    }
    final editedIds = <String>{
      for (final a in selection.items)
        if (selection.editOf(a) != null) a.id,
    };
    if (config.exportOptions.copyToCache && loaded.isNotEmpty) {
      final entries = loaded.entries
          .where((e) => !editedIds.contains(e.key))
          .toList(growable: false);
      final exported =
          await platform.exportToCache(entries.map((e) => e.value.uri).toList());
      for (var i = 0; i < entries.length && i < exported.length; i++) {
        loaded[entries[i].key] = exported[i].copyWith(id: entries[i].key);
      }
    }
    final ordered = <PickedMedia>[];
    for (final item in selection.items) {
      var media = item.isCaptured ? _captured[item.id] : loaded[item.id];
      if (media == null) continue;
      final edit = selection.editOf(item);
      if (edit != null) media = _withEdit(media, edit);
      ordered.add(media);
    }
    if (ordered.isEmpty && selection.items.isNotEmpty) {
      throw const SnapGalleryException(
        SnapGalleryErrorCode.assetNotFound,
        'None of the selected items exist any more.',
      );
    }
    return ResultPipeline(platform: platform, config: config)
        .finalize(ordered, mode: PickerMode.custom);
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    _libraryTimer?.cancel();
    _librarySub?.cancel();
    _cancelActive();
    selection.dispose();
    super.dispose();
  }
}
