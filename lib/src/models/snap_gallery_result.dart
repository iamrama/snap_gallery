import 'enums.dart';
import 'picked_media.dart';

/// The outcome of a successful pick. A cancelled pick returns `null`
/// instead of a [SnapGalleryResult].
class SnapGalleryResult {
  /// Creates a [SnapGalleryResult]. [items] is copied and made unmodifiable.
  SnapGalleryResult({required List<PickedMedia> items, required this.mode})
      : items = List<PickedMedia>.unmodifiable(items);

  /// Selected media in the order the user selected them.
  final List<PickedMedia> items;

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
