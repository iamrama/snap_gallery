import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/selection_controller.dart';

MediaAsset a(String id, {MediaType type = MediaType.image, int size = 0, int seconds = 0}) =>
    MediaAsset(
      id: id,
      type: type,
      sizeBytes: size,
      duration: Duration(seconds: seconds),
    );

void main() {
  group('SelectionController limits', () {
    test('rejects, reports the reason and keeps the selection', () {
      final c = SelectionController(
        maxCount: 5,
        limits: const SnapGalleryLimits(maxFileSizeBytes: 100),
      );
      expect(c.select(a('ok', size: 50)), SelectionChange.added);
      expect(c.select(a('big', size: 500)), SelectionChange.rejected);
      expect(c.lastViolation?.type, LimitViolationType.fileTooLarge);
      expect(c.items.map((e) => e.id), <String>['ok']);
    });

    test('per-type caps count the current selection', () {
      final c = SelectionController(
        maxCount: 10,
        limits: const SnapGalleryLimits(maxVideos: 1),
      );
      expect(c.select(a('v1', type: MediaType.video)), SelectionChange.added);
      expect(c.select(a('v2', type: MediaType.video)), SelectionChange.rejected);
      expect(c.select(a('p1')), SelectionChange.added);
      expect(c.imageCount, 1);
      expect(c.videoCount, 1);
    });

    test('toggle removes even when limits would reject a new add', () {
      final c = SelectionController(
        maxCount: 3,
        limits: const SnapGalleryLimits(maxImages: 1),
      );
      c.toggle(a('1'));
      expect(c.toggle(a('2')), SelectionChange.rejected);
      expect(c.toggle(a('1')), SelectionChange.removed);
      expect(c.toggle(a('2')), SelectionChange.added);
    });

    test('select never removes', () {
      final c = SelectionController(maxCount: 3);
      c.select(a('1'));
      c.select(a('1'));
      expect(c.count, 1);
    });

    test('single selection still validates', () {
      final c = SelectionController(
        maxCount: 1,
        allowMultiple: false,
        limits: const SnapGalleryLimits(maxFileSizeBytes: 10),
      );
      expect(c.select(a('big', size: 99)), SelectionChange.rejected);
      expect(c.select(a('small', size: 5)), SelectionChange.added);
      expect(c.select(a('small2', size: 6)), SelectionChange.added);
      expect(c.items.single.id, 'small2');
    });
  });

  group('SelectionController edits', () {
    const edit = EditedMedia(path: '/tmp/e.jpg', width: 10, height: 10, sizeBytes: 1);

    test('displayPath prefers the edit', () {
      final c = SelectionController(maxCount: 3);
      final asset = a('1');
      c.add(asset);
      expect(c.displayPath(asset), isNull);
      c.setEdit(asset, edit);
      expect(c.displayPath(asset), '/tmp/e.jpg');
      expect(c.editOf(asset)?.width, 10);
    });

    test('edits are dropped with the item', () {
      final c = SelectionController(maxCount: 3);
      final asset = a('1');
      c.add(asset);
      c.setEdit(asset, edit);
      c.remove(asset);
      expect(c.editOf(asset), isNull);
      c.add(asset);
      expect(c.displayPath(asset), isNull);
    });

    test('clear drops every edit', () {
      final c = SelectionController(maxCount: 3);
      final asset = a('1');
      c.add(asset);
      c.setEdit(asset, edit);
      c.clear();
      expect(c.editOf(asset), isNull);
    });
  });
}
