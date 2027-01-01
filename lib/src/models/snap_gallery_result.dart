import '../config/snap_gallery_limits.dart';
import 'enums.dart';
import 'picked_media.dart';

/// The outcome of a successful pick. A cancelled pick returns `null`
/// instead of a [SnapGalleryResult].
class SnapGalleryResult {
  /// Creates a [SnapGalleryResult]. [items] is copied and made unmodifiable.
  SnapGalleryResult({
    required List<PickedMedia> items,
    required this.mode,
    List<RejectedMedia> rejected = const <RejectedMedia>[],
  })  : items = List<PickedMedia>.unmodifiable(items),
        rejected = List<RejectedMedia>.unmodifiable(rejected);

  /// Selected media in the order the user selected them.
  final List<PickedMedia> items;

  /// Items that were dropped because they broke a limit from
  /// `SnapGalleryConfig.limits`. Empty when nothing was dropped.
  final List<RejectedMedia> rejected;

  /// Which picker produced the result.
  final PickerMode mode;

  /// Number of selected items.
  int get count => items.length;

  /// Whether nothing was selected.
  bool get isEmpty => items.isEmpty;

  /// Total size in bytes of the items whose size is known.
  int get totalSizeBytes => items.fold(0, (sum, m) => sum + m.sizeBytes);

  @override
  String toString() => 'SnapGalleryResult(mode: $mode, count: $count)';
}
