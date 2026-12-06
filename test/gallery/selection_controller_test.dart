import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/selection_controller.dart';

MediaAsset a(String id, {String? path}) =>
    MediaAsset(id: id, type: MediaType.image, filePath: path);

void main() {
  group('single selection', () {
    test('selecting a second item replaces the first', () {
      final c = SelectionController(maxCount: 1, allowMultiple: false);
      expect(c.toggle(a('1')), SelectionChange.added);
      expect(c.toggle(a('2')), SelectionChange.added);
      expect(c.items.map((e) => e.id), <String>['2']);
    });

    test('tapping the selected item deselects it', () {
      final c = SelectionController(maxCount: 1, allowMultiple: false);
      c.toggle(a('1'));
      expect(c.toggle(a('1')), SelectionChange.removed);
      expect(c.isEmpty, isTrue);
    });
  });

  group('multiple selection', () {
    test('preserves selection order', () {
      final c = SelectionController(maxCount: 5);
      for (final id in ['3', '1', '2']) {
        c.toggle(a(id));
      }
      expect(c.items.map((e) => e.id), <String>['3', '1', '2']);
      expect(c.indexOf(a('1')), 1);
    });

    test('enforces the maximum', () {
      final c = SelectionController(maxCount: 2);
      expect(c.toggle(a('1')), SelectionChange.added);
      expect(c.toggle(a('2')), SelectionChange.added);
      expect(c.isFull, isTrue);
      expect(c.toggle(a('3')), SelectionChange.limitReached);
      expect(c.count, 2);
      expect(c.add(a('3')), isFalse);
    });

    test('deselecting renumbers the rest and frees capacity', () {
      final c = SelectionController(maxCount: 2);
      c
        ..toggle(a('1'))
        ..toggle(a('2'))
        ..toggle(a('1'));
      expect(c.indexOf(a('2')), 0);
      expect(c.toggle(a('3')), SelectionChange.added);
    });

    test('reorder follows ReorderableListView semantics', () {
      final c = SelectionController(maxCount: 5);
      for (final id in ['a', 'b', 'c', 'd']) {
        c.toggle(a(id));
      }
      c.reorder(0, 3); // move a after c
      expect(c.items.map((e) => e.id), <String>['b', 'c', 'a', 'd']);
      c.reorder(3, 0); // move d to front
      expect(c.items.map((e) => e.id), <String>['d', 'b', 'c', 'a']);
      c.reorder(1, 1); // no-op
      expect(c.items.map((e) => e.id), <String>['d', 'b', 'c', 'a']);
    });

    test('retainLibraryIds drops vanished assets but keeps captures', () {
      final c = SelectionController(maxCount: 5);
      c
        ..toggle(a('1'))
        ..toggle(a('2'))
        ..toggle(a('camera:x', path: '/cache/x.jpg'));
      expect(c.retainLibraryIds({'2'}), 1);
      expect(c.items.map((e) => e.id), <String>['2', 'camera:x']);
    });

    test('notifies listeners only on change', () {
      final c = SelectionController(maxCount: 1);
      var n = 0;
      c.addListener(() => n++);
      c.toggle(a('1'));
      c.toggle(a('2')); // limit reached, no change
      c.clear();
      c.clear(); // already empty
      expect(n, 2);
    });
  });
}
