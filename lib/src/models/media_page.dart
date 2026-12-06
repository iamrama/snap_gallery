import 'media_asset.dart';

/// One page of a cursor-paginated media query.
class MediaPage {
  /// Creates a [MediaPage].
  const MediaPage({
    required this.items,
    this.nextCursor,
    this.totalCount = 0,
  });

  /// Assets in this page, in the requested sort order.
  final List<MediaAsset> items;

  /// Opaque cursor for the next page, or null if this is the last page.
  final String? nextCursor;

  /// Total number of matching assets, when known (0 otherwise).
  final int totalCount;

  /// Whether another page can be requested.
  bool get hasMore => nextCursor != null;
}
