import 'dart:async';
import 'dart:typed_data';

import '../platform/snap_gallery_platform.dart';
import 'thumbnail_cache.dart';

/// A pending or completed thumbnail request that can be cancelled.
class ThumbnailRequest {
  ThumbnailRequest._(this.future, this._cancel, this.cached);

  /// Cached bytes available synchronously, if any.
  final Uint8List? cached;

  /// Resolves with thumbnail bytes, or null if unavailable or cancelled.
  final Future<Uint8List?> future;

  final void Function() _cancel;

  /// Cancels the native request (no-op if already complete).
  void cancel() => _cancel();
}

/// Loads thumbnails through the platform with a bounded [ThumbnailCache].
class ThumbnailLoader {
  /// Creates a loader.
  ThumbnailLoader({required this.platform, ThumbnailCache? cache})
      : cache = cache ?? ThumbnailCache();

  /// Backing platform.
  final SnapGalleryPlatform platform;

  /// The memory cache.
  final ThumbnailCache cache;

  int _counter = 0;
  final Set<String> _active = <String>{};
  bool _disposed = false;

  static String _key(String id, int w, int h) => '$id@${w}x$h';

  /// Requests a thumbnail of roughly [width] x [height] pixels.
  ThumbnailRequest request(String assetId, int width, int height) {
    final key = _key(assetId, width, height);
    final hit = cache.get(key);
    if (hit != null) {
      return ThumbnailRequest._(Future<Uint8List?>.value(hit), () {}, hit);
    }
    final requestId = 'thumb-${_counter++}';
    _active.add(requestId);
    final future = platform
        .loadThumbnail(assetId, width, height, requestId)
        .then<Uint8List?>((bytes) {
      if (bytes != null && !_disposed) cache.put(key, bytes);
      return bytes;
    }).catchError((Object _) => null).whenComplete(() {
      _active.remove(requestId);
    });
    return ThumbnailRequest._(future, () {
      if (_active.remove(requestId)) {
        unawaited(
          platform.cancelRequests(<String>[requestId]).catchError((Object _) {}),
        );
      }
    }, null);
  }

  /// Cancels every in-flight request and clears the cache.
  void dispose() {
    _disposed = true;
    if (_active.isNotEmpty) {
      final ids = _active.toList();
      _active.clear();
      unawaited(platform.cancelRequests(ids).catchError((Object _) {}));
    }
    cache.clear();
  }
}
