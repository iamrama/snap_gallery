import 'enums.dart';

/// Describes which assets a query returns and in what order.
class SnapGalleryFilter {
  /// Default number of assets per page.
  static const int defaultPageSize = 60;

  /// Creates a [SnapGalleryFilter].
  const SnapGalleryFilter({
    this.mediaType = PickerMediaType.imagesAndVideos,
    this.sort = SortOrder.newestFirst,
    this.albumId,
    this.searchQuery,
    this.pageSize = defaultPageSize,
  }) : assert(pageSize > 0, 'pageSize must be positive');

  /// Photos, videos or both.
  final PickerMediaType mediaType;

  /// Sort order (by date added).
  final SortOrder sort;

  /// Restrict to one album; null means every asset ("Recent").
  final String? albumId;

  /// Case-insensitive file-name substring filter.
  final String? searchQuery;

  /// Assets per page. Defaults to [defaultPageSize].
  final int pageSize;

  /// Returns a copy with the given fields replaced. Pass `clearAlbum` /
  /// `clearSearch` to reset the nullable fields.
  SnapGalleryFilter copyWith({
    PickerMediaType? mediaType,
    SortOrder? sort,
    String? albumId,
    bool clearAlbum = false,
    String? searchQuery,
    bool clearSearch = false,
    int? pageSize,
  }) {
    return SnapGalleryFilter(
      mediaType: mediaType ?? this.mediaType,
      sort: sort ?? this.sort,
      albumId: clearAlbum ? null : (albumId ?? this.albumId),
      searchQuery: clearSearch ? null : (searchQuery ?? this.searchQuery),
      pageSize: pageSize ?? this.pageSize,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SnapGalleryFilter &&
      other.mediaType == mediaType &&
      other.sort == sort &&
      other.albumId == albumId &&
      other.searchQuery == searchQuery &&
      other.pageSize == pageSize;

  @override
  int get hashCode =>
      Object.hash(mediaType, sort, albumId, searchQuery, pageSize);
}
