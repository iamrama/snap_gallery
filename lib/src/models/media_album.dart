/// An album (bucket) in the device media library.
class MediaAlbum {
  /// Creates a [MediaAlbum].
  const MediaAlbum({
    required this.id,
    required this.name,
    required this.assetCount,
    this.coverAssetId,
  });

  /// Identifier of the virtual album that contains every asset.
  static const String recentId = '__recent__';

  /// Platform album identifier. [recentId] for the "Recent" album.
  final String id;

  /// Human readable album name.
  final String name;

  /// Number of matching assets in the album.
  final int assetCount;

  /// Id of the asset to use as album thumbnail, if any.
  final String? coverAssetId;

  /// Whether this is the virtual "Recent" album.
  bool get isRecent => id == recentId;

  @override
  bool operator ==(Object other) => other is MediaAlbum && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'MediaAlbum($id, $name, $assetCount)';
}
