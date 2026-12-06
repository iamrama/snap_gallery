import 'package:flutter/foundation.dart';

import '../models/media_asset.dart';

/// Result of [SelectionController.toggle].
enum SelectionChange {
  /// The asset was added.
  added,

  /// The asset was removed.
  removed,

  /// Nothing changed because the selection limit was reached.
  limitReached,
}

/// Pure selection logic: ordered, bounded, de-duplicated by asset id.
///
/// Contains no UI and no platform access so it can be unit tested in
/// isolation and survives album switching.
class SelectionController extends ChangeNotifier {
  /// Creates a controller allowing at most [maxCount] items. With
  /// [allowMultiple] false a new selection replaces the previous one.
  SelectionController({required this.maxCount, this.allowMultiple = true})
      : assert(maxCount >= 1);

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
      notifyListeners();
      return SelectionChange.removed;
    }
    if (!allowMultiple) {
      _items
        ..clear()
        ..add(asset);
      notifyListeners();
      return SelectionChange.added;
    }
    if (_items.length >= maxCount) return SelectionChange.limitReached;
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
    final removed = before - _items.length;
    if (removed > 0) notifyListeners();
    return removed;
  }

  /// Clears the selection.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}
