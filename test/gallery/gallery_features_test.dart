import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/gallery_controller.dart';
import 'package:snap_gallery/src/gallery/selection_controller.dart';
import 'package:snap_gallery/src/processing/result_pipeline.dart';

import '../support/fake_platform.dart';

GalleryController make(FakePlatform platform, SnapGalleryConfig config) =>
    GalleryController(
      platform: platform,
      config: config,
      searchDebounce: Duration.zero,
    );

PickedMedia media(String id, {int size = 10, MediaType type = MediaType.image, int seconds = 0}) =>
    PickedMedia(
      id: id,
      uri: 'content://x/$id',
      path: '/cache/$id.jpg',
      name: '$id.jpg',
      type: type,
      sizeBytes: size,
      duration: Duration(seconds: seconds),
    );

void main() {
  group('smart albums', () {
    test('are off by default', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig(
        filter: SnapGalleryFilter(mediaType: PickerMediaType.imagesAndVideos),
      ));
      await c.initialize();
      expect(c.albums.map((a) => a.name), <String>['Recent']);
      c.dispose();
    });

    test('add All photos and All videos after Recent', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig(
        showSmartAlbums: true,
        filter: SnapGalleryFilter(mediaType: PickerMediaType.imagesAndVideos),
      ));
      await c.initialize();
      expect(c.albums.map((a) => a.name),
          <String>['Recent', 'All photos', 'All videos']);
      expect(c.albums[1].assetCount, 8);
      expect(c.albums[2].assetCount, 2);
      c.dispose();
    });

    test('are hidden when the picker is already limited to one type', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig(
        showSmartAlbums: true,
        filter: SnapGalleryFilter(mediaType: PickerMediaType.images),
      ));
      await c.initialize();
      expect(c.albums.map((a) => a.name), <String>['Recent']);
      c.dispose();
    });

    test('selecting one filters by type and Recent restores it', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig(
        showSmartAlbums: true,
        filter: SnapGalleryFilter(mediaType: PickerMediaType.imagesAndVideos),
      ));
      await c.initialize();
      expect(c.assetCount, 10);
      await c.selectAlbum(c.albums.firstWhere((a) => a.name == 'All videos'));
      expect(c.assetCount, 2);
      expect(c.assets.every((a) => a.isVideo), isTrue);
      expect(c.album?.name, 'All videos');
      await c.selectAlbum(c.albums.first);
      expect(c.assetCount, 10);
      c.dispose();
    });
  });

  group('sort and group', () {
    test('setSort reloads and remembers the order', () async {
      final p = FakePlatform();
      final c = make(p, const SnapGalleryConfig());
      await c.initialize();
      expect(c.sort, SortOrder.newestFirst);
      final before = p.queriedAlbumIds.length;
      await c.setSort(SortOrder.oldestFirst);
      expect(c.sort, SortOrder.oldestFirst);
      expect(p.queriedAlbumIds.length, greaterThan(before));
      c.dispose();
    });

    test('grouping toggles and notifies', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig());
      await c.initialize();
      var notified = 0;
      c.addListener(() => notified++);
      expect(c.groupByDate, isFalse);
      c.setGroupByDate(true);
      expect(c.groupByDate, isTrue);
      expect(notified, 1);
      c.setGroupByDate(true);
      expect(notified, 1);
      expect(c.assetGroups, isNotEmpty);
      c.dispose();
    });

    test('config can start grouped', () {
      final c = make(FakePlatform(), const SnapGalleryConfig(groupByDate: true));
      expect(c.groupByDate, isTrue);
      c.dispose();
    });
  });

  group('captured and edited items', () {
    test('addCaptured respects limits', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig(
        limits: SnapGalleryLimits(maxFileSizeBytes: 100),
      ));
      await c.initialize();
      expect(c.addCaptured(media('ok', size: 50)), SelectionChange.added);
      expect(c.addCaptured(media('big', size: 500)), SelectionChange.rejected);
      expect(c.selection.count, 1);
      c.dispose();
    });

    test('an edit replaces the file in the result', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig());
      await c.initialize();
      final asset = c.assetAt(0);
      c.selection.add(asset);
      c.applyEdit(
        asset,
        const EditedMedia(path: '/tmp/cropped.jpg', width: 50, height: 40, sizeBytes: 123),
      );
      final result = await c.buildResult();
      final item = result.items.single;
      expect(item.id, asset.id);
      expect(item.path, '/tmp/cropped.jpg');
      expect((item.width, item.height), (50, 40));
      expect(item.sizeBytes, 123);
      expect(item.isTemporary, isTrue);
      expect(item.name, 'cropped.jpg');
      c.dispose();
    });

    test('pathForEditing exports library photos once', () async {
      final p = FakePlatform();
      final c = make(p, const SnapGalleryConfig());
      await c.initialize();
      final first = await c.pathForEditing(c.assetAt(0));
      final again = await c.pathForEditing(c.assetAt(0));
      expect(first, isNotNull);
      expect(again, first);
      c.dispose();
    });

    test('resolvePlayable gives a content URI on Android-style ids', () async {
      final c = make(FakePlatform(), const SnapGalleryConfig());
      await c.initialize();
      final source = await c.resolvePlayable(c.assetAt(4));
      expect(source?.contentUri.toString(), startsWith('content://'));
      c.dispose();
    });
  });

  group('ResultPipeline', () {
    test('passes items through when nothing is configured', () async {
      final p = FakePlatform();
      final r = await ResultPipeline(platform: p, config: const SnapGalleryConfig())
          .finalize(<PickedMedia>[media('a'), media('b')], mode: PickerMode.system);
      expect(r.items.map((m) => m.id), <String>['a', 'b']);
      expect(r.rejected, isEmpty);
      expect(r.mode, PickerMode.system);
    });

    test('drops items over the size limit and reports them', () async {
      final p = FakePlatform();
      final r = await ResultPipeline(
        platform: p,
        config: const SnapGalleryConfig(
          limits: SnapGalleryLimits(maxFileSizeBytes: 100),
        ),
      ).finalize(<PickedMedia>[media('a', size: 50), media('b', size: 500)],
          mode: PickerMode.system);
      expect(r.items.map((m) => m.id), <String>['a']);
      expect(r.rejected.single.media.id, 'b');
      expect(r.rejected.single.violation.type, LimitViolationType.fileTooLarge);
    });

    test('keeps only the first N of each type', () async {
      final p = FakePlatform();
      final r = await ResultPipeline(
        platform: p,
        config: const SnapGalleryConfig(limits: SnapGalleryLimits(maxImages: 1)),
      ).finalize(<PickedMedia>[
        media('a'),
        media('b'),
        media('v', type: MediaType.video),
      ], mode: PickerMode.system);
      expect(r.items.map((m) => m.id), <String>['a', 'v']);
      expect(r.rejected.single.violation.type, LimitViolationType.tooManyImages);
    });

    test('throws limitExceeded when nothing is left', () async {
      final p = FakePlatform();
      expect(
        () => ResultPipeline(
          platform: p,
          config: const SnapGalleryConfig(
            limits: SnapGalleryLimits(maxFileSizeBytes: 1),
          ),
        ).finalize(<PickedMedia>[media('a', size: 5)], mode: PickerMode.system),
        throwsA(isA<SnapGalleryException>()
            .having((e) => e.code, 'code', SnapGalleryErrorCode.limitExceeded)),
      );
    });

    test('processing exports photos without a file first', () async {
      final p = FakePlatform();
      const noFile = PickedMedia(
        id: 'x',
        uri: 'content://x/1',
        name: 'x.jpg',
        type: MediaType.image,
      );
      final r = await ResultPipeline(
        platform: p,
        config: const SnapGalleryConfig(
          processing: MediaProcessingOptions(maxWidth: 100),
        ),
      ).finalize(<PickedMedia>[noFile], mode: PickerMode.system);
      expect(r.items.single.id, 'x');
      expect(r.items.single.path, isNotNull);
    });
  });
}
