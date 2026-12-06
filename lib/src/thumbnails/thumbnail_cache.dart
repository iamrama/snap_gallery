import 'dart:collection';
import 'dart:typed_data';

/// A bounded in-memory LRU cache for thumbnail bytes.
///
/// The cache never exceeds [maxBytes] or [maxEntries]; the least recently
/// used entries are evicted first.
class ThumbnailCache {
  /// Creates a cache. Defaults: 48 MiB and 800 entries.
  ThumbnailCache({
    this.maxBytes = 48 * 1024 * 1024,
    this.maxEntries = 800,
  })  : assert(maxBytes > 0),
        assert(maxEntries > 0);

  /// Maximum total size of cached bytes.
  final int maxBytes;

  /// Maximum number of cached thumbnails.
  final int maxEntries;

  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _bytes = 0;

  /// Number of cached entries.
  int get length => _entries.length;

  /// Total cached bytes.
  int get sizeBytes => _bytes;

  /// Returns the cached bytes and marks them most recently used.
  Uint8List? get(String key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value;
    return value;
  }

  /// Stores [bytes] under [key], evicting old entries if necessary. Entries
  /// larger than [maxBytes] are not cached.
  void put(String key, Uint8List bytes) {
    if (bytes.lengthInBytes > maxBytes) return;
    final previous = _entries.remove(key);
    if (previous != null) _bytes -= previous.lengthInBytes;
    _entries[key] = bytes;
    _bytes += bytes.lengthInBytes;
    while ((_bytes > maxBytes || _entries.length > maxEntries) &&
        _entries.isNotEmpty) {
      final oldest = _entries.keys.first;
      _bytes -= _entries.remove(oldest)!.lengthInBytes;
    }
  }

  /// Removes everything.
  void clear() {
    _entries.clear();
    _bytes = 0;
  }
}
