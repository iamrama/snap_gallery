import 'package:flutter/foundation.dart';

import '../config/snap_gallery_limits.dart';
import '../models/media_asset.dart';

/// Result of [SelectionController.toggle].
enum SelectionChange {
  /// The asset was added.
  added,

  /// The asset was removed.
  removed,

  /// Nothing changed because the selection limit was reached.
  limitReached,

  /// Nothing changed because the asset breaks a configured limit; see
  /// [SelectionController.lastViolation].
  rejected,
}

/// A cropped / rotated copy of a selected photo.
class EditedMedia {
  /// Creates an edit record.
  const EditedMedia({
    required this.path,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  /// File holding the edited photo.
  final String path;

  /// Pixel width.
  final int width;

  /// Pixel height.
  final int height;

  /// File size in bytes.
  final int sizeBytes;
}

/// Pure selection logic: ordered, bounded, de-duplicated by asset id.
///
/// Contains no UI and no platform access so it can be unit tested in
/// isolation and survives album switching.
class SelectionController extends ChangeNotifier {
  /// Creates a controller allowing at most [maxCount] items. With
  /// [allowMultiple] false a new selection replaces the previous one.
  SelectionController({
    required this.maxCount,
    this.allowMultiple = true,
    this.limits = SnapGalleryLimits.none,
  }) : assert(maxCount >= 1);

  /// Extra restrictions applied before an asset is added.
  final SnapGalleryLimits limits;

  /// The reason the last [toggle] / [select] returned
  /// [SelectionChange.rejected].
  LimitViolation? get lastViolation => _lastViolation;
  LimitViolation? _lastViolation;

  final Map<String, EditedMedia> _edits = <String, EditedMedia>{};

  /// The edit stored for [asset], if any.
  EditedMedia? editOf(MediaAsset asset) => _edits[asset.id];

  /// File to display for [asset]: the edited copy, else its own file path.
  String? displayPath(MediaAsset asset) =>
      _edits[asset.id]?.path ?? asset.filePath;

  /// Remembers an edited copy of [asset].
  void setEdit(MediaAsset asset, EditedMedia edit) {
    _edits[asset.id] = edit;
    notifyListeners();
  }

  /// Number of selected photos.
  int get imageCount => _items.where((a) => !a.isVideo).length;

  /// Number of selected videos.
  int get videoCount => _items.where((a) => a.isVideo).length;

  /// Maximum number of selected items.
  final int maxCount;

  /// Whether more than one item can be selected.
  final bool allowMultiple;

  final List<MediaAsset> _items = <MediaAsset>[];

  /// Selected items in selection order (unmodifiable view).
  List<MediaAsset> get items => List<MediaAsset>.unmodifiable(_items);

  /// Number of selected items.
  int get count => _items.length;

  /// Whether nothing is selected.
  bool get isEmpty => _items.isEmpty;

  /// Whether the limit has been reached.
  bool get isFull => allowMultiple ? _items.length >= maxCount : false;

  /// Whether [asset] is selected.
  bool contains(MediaAsset asset) => indexOf(asset) >= 0;

  /// Zero-based selection index of [asset], or -1.
  int indexOf(MediaAsset asset) {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i] == asset) return i;
    }
    return -1;
  }

  /// Selects or deselects [asset].
  SelectionChange toggle(MediaAsset asset) {
    final index = indexOf(asset);
    if (index >= 0) {
      _items.removeAt(index);
      _edits.remove(asset.id);
      notifyListeners();
      return SelectionChange.removed;
    }
    return select(asset);
  }

  /// Adds [asset] when it is not selected yet (never removes).
  SelectionChange select(MediaAsset asset) {
    if (contains(asset)) return SelectionChange.added;
    _lastViolation = null;
    if (!allowMultiple) {
      final violation = limits.checkAsset(asset);
      if (violation != null) {
        _lastViolation = violation;
        return SelectionChange.rejected;
      }
      _items
        ..clear()
        ..add(asset);
      _edits.clear();
      notifyListeners();
      return SelectionChange.added;
    }
    if (_items.length >= maxCount) return SelectionChange.limitReached;
    final violation = limits.checkAsset(
      asset,
      imagesSelected: imageCount,
      videosSelected: videoCount,
    );
    if (violation != null) {
      _lastViolation = violation;
      return SelectionChange.rejected;
    }
    _items.add(asset);
    notifyListeners();
    return SelectionChange.added;
  }

  /// Adds [asset] if there is room. Returns whether it was added.
  bool add(MediaAsset asset) {
    if (contains(asset)) return true;
    return toggle(asset) == SelectionChange.added;
  }

  /// Removes [asset] if selected.
  void remove(MediaAsset asset) {
    final index = indexOf(asset);
    if (index < 0) return;
    _items.removeAt(index);
    _edits.remove(asset.id);
    notifyListeners();
  }

  /// Moves the item at [oldIndex] to [newIndex] using
  /// `ReorderableListView` semantics (the new index is relative to the list
  /// before removal).
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _items.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    target = target.clamp(0, _items.length - 1);
    if (target == oldIndex) return;
    _items.insert(target, _items.removeAt(oldIndex));
    notifyListeners();
  }

  /// Keeps only library assets whose id is in [validIds]; captured items
  /// (which are not in the library) are always kept. Returns how many were
  /// dropped.
  int retainLibraryIds(Set<String> validIds) {
    final before = _items.length;
    _items.removeWhere((a) => !a.isCaptured && !validIds.contains(a.id));
    _edits.removeWhere((id, _) => !_items.any((a) => a.id == id));
    final removed = before - _items.length;
    if (removed > 0) notifyListeners();
    return removed;
  }

  /// Clears the selection.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    _edits.clear();
    notifyListeners();
  }
}
