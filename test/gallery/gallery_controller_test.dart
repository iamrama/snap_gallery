import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/gallery_controller.dart';

import '../support/fake_platform.dart';

GalleryController make(
  FakePlatform platform, {
  SnapGalleryConfig config = const SnapGalleryConfig(),
}) =>
    GalleryController(
      platform: platform,
      config: config,
      searchDebounce: Duration.zero,
    );

void main() {
  group('permissions', () {
    test('asks only when not determined, only once the gallery opens',
        () async {
      final p = FakePlatform(
        permission: MediaPermissionStatus.notDetermined,
        requestResult: MediaPermissionStatus.granted,
      );
      expect(p.requestedPermissions, isEmpty); // nothing before opening
      final c = make(p);
      await c.initialize();
      expect(p.requestedPermissions, hasLength(1));
      expect(c.status, GalleryStatus.ready);
      c.dispose();
    });

    test('does not prompt again when already denied', () async {
      final p = FakePlatform(permission: MediaPermissionStatus.denied);
      final c = make(p);
      await c.initialize();
      expect(p.requestedPermissions, isEmpty);
      expect(c.status, GalleryStatus.permissionRequired);
      expect(c.assets, isEmpty);
      c.dispose();
    });

    test('restricted shows the permission state', () async {
      final p = FakePlatform(permission: MediaPermissionStatus.restricted);
      final c = make(p);
      await c.initialize();
      expect(c.status, GalleryStatus.permissionRequired);
      expect(c.permission, MediaPermissionStatus.restricted);
      c.dispose();
    });

    test('user denies the prompt', () async {
      final p = FakePlatform(
        permission: MediaPermissionStatus.notDetermined,
        requestResult: MediaPermissionStatus.denied,
      );
      final c = make(p);
      await c.initialize();
      expect(c.status, GalleryStatus.permissionRequired);
      c.dispose();
    });

    test('limited access still shows the accessible assets', () async {
      final p = FakePlatform(
          assetCount: 3, permission: MediaPermissionStatus.limited);
      final c = make(p);
      await c.initialize();
      expect(c.isLimited, isTrue);
      expect(c.status, GalleryStatus.ready);
      expect(c.assetCount, 3);
      c.dispose();
    });

    test('openSettings and retryPermission', () async {
      final p = FakePlatform(permission: MediaPermissionStatus.denied);
      final c = make(p);
      await c.initialize();
      await c.openSettings();
      expect(p.openSettingsCalls, 1);
      p.permission = MediaPermissionStatus.granted; // user fixed it in Settings
      await c.retryPermission();
      expect(c.status, GalleryStatus.ready);
      c.dispose();
    });
  });

  group('states', () {
    test('empty gallery', () async {
      final c = make(FakePlatform(assetCount: 0));
      await c.initialize();
      expect(c.status, GalleryStatus.empty);
      c.dispose();
    });
  });

  group('pagination', () {
    test('loads the default page size of 60 and then more', () async {
      final p = FakePlatform(assetCount: 150);
      final c = make(p);
      await c.initialize();
      expect(c.assetCount, 60);
      expect(c.hasMore, isTrue);
      expect(c.totalCount, 150);
      await c.loadMore();
      expect(c.assetCount, 120);
      await c.loadMore();
      expect(c.assetCount, 150);
      expect(c.hasMore, isFalse);
      await c.loadMore(); // no-op at the end
      expect(p.returnedPageSizes, <int>[60, 60, 30]);
      c.dispose();
    });

    test('browses a large library without loading it all', () async {
      final p = FakePlatform(assetCount: 20000);
      final c = make(p);
      await c.initialize();
      for (var i = 0; i < 5; i++) {
        await c.loadMore();
      }
      expect(c.assetCount, 360);
      expect(p.returnedPageSizes.every((n) => n <= 60), isTrue);
      c.dispose();
    });

    test('honours a custom page size', () async {
      final p = FakePlatform(assetCount: 100);
      final c = make(p,
          config: const SnapGalleryConfig(
              filter: SnapGalleryFilter(pageSize: 25)));
      await c.initialize();
      expect(c.assetCount, 25);
      c.dispose();
    });

    test('an outdated query result is ignored and the query cancelled',
        () async {
      final p = FakePlatform(assetCount: 5);
      final c = make(p);
      await c.initialize();
      final gate = Completer<void>();
      p.holdAssets = gate;
      final slow = c.refresh(); // will be superseded
      p.holdAssets = null;
      p.library = FakePlatform(assetCount: 2).library;
      await c.refresh();
      gate.complete();
      await slow;
      expect(c.assetCount, 2);
      expect(p.cancelled, isNotEmpty);
      c.dispose();
    });
  });

  group('albums', () {
    FakePlatform withAlbums() {
      final trip = <MediaAsset>[
        const MediaAsset(id: 't1', type: MediaType.image, name: 'trip1.jpg'),
        const MediaAsset(id: 't2', type: MediaType.image, name: 'trip2.jpg'),
      ];
      return FakePlatform(
        assetCount: 6,
        albums: const <MediaAlbum>[
          MediaAlbum(id: MediaAlbum.recentId, name: 'Recent', assetCount: 6),
          MediaAlbum(id: 'trip', name: 'Trip', assetCount: 2),
        ],
        albumAssets: <String, List<MediaAsset>>{'trip': trip},
      );
    }

    test('switching albums keeps the selection', () async {
      final p = withAlbums();
      final c = make(p);
      await c.initialize();
      c.selection.toggle(c.assetAt(0));
      c.selection.toggle(c.assetAt(1));
      await c.selectAlbum(c.albums[1]);
      expect(c.assets.map((a) => a.id), <String>['t1', 't2']);
      expect(c.selection.count, 2);
      expect(p.queriedAlbumIds.last, 'trip');
      await c.selectAlbum(c.albums[0]); // back to Recent
      expect(c.album, isNull);
      expect(c.assetCount, 6);
      expect(c.selection.count, 2);
      c.dispose();
    });
  });

  group('search', () {
    test('filters by file name', () async {
      final p = FakePlatform(assetCount: 30);
      final c = make(p);
      await c.initialize();
      c.setSearch('IMG_2');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await Future<void>.delayed(Duration.zero);
      expect(c.assets.every((a) => a.name.contains('IMG_2')), isTrue);
      expect(c.assetCount, 11); // 2, 20..29
      c.dispose();
    });
  });

  group('library changes', () {
    test('refreshes and drops selected assets that vanished', () async {
      final p = FakePlatform(assetCount: 5);
      final c = make(p);
      await c.initialize();
      c.selection.toggle(c.assetAt(0));
      c.selection.toggle(c.assetAt(1));
      p.library = p.library.where((a) => a.id != '0').toList();
      p.emitLibraryChange();
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(c.assetCount, 4);
      expect(c.selection.items.map((a) => a.id), <String>['1']);
      c.dispose();
    });
  });

  group('result', () {
    test('preserves the original selection order', () async {
      final p = FakePlatform(assetCount: 10);
      final c = make(p);
      await c.initialize();
      for (final i in [5, 1, 3]) {
        c.selection.toggle(c.assetAt(i));
      }
      final r = await c.buildResult();
      expect(r.items.map((m) => m.id), <String>['5', '1', '3']);
      expect(r.mode, PickerMode.custom);
      c.dispose();
    });

    test('copyToCache exports and keeps ids and order', () async {
      final p = FakePlatform(assetCount: 4);
      final c = make(p,
          config: const SnapGalleryConfig(
              exportOptions: ExportOptions(copyToCache: true)));
      await c.initialize();
      c.selection.toggle(c.assetAt(2));
      c.selection.toggle(c.assetAt(0));
      final r = await c.buildResult();
      expect(r.items.map((m) => m.id), <String>['2', '0']);
      expect(r.items.every((m) => m.path != null && m.isTemporary), isTrue);
      c.dispose();
    });

    test('drops assets deleted before confirming; fails if none remain',
        () async {
      final p = FakePlatform(assetCount: 3);
      final c = make(p);
      await c.initialize();
      c.selection.toggle(c.assetAt(0));
      p.library = <MediaAsset>[];
      expect(
        c.buildResult(),
        throwsA(isA<SnapGalleryException>().having(
            (e) => e.code, 'code', SnapGalleryErrorCode.assetNotFound)),
      );
      c.dispose();
    });
  });

  group('camera', () {
    test('cancelled capture keeps previous selections', () async {
      final p = FakePlatform(assetCount: 3);
      final c = make(p);
      await c.initialize();
      c.selection.toggle(c.assetAt(0));
      final media = await c.capture(video: false);
      expect(media, isNull);
      expect(p.cameraCalls, 1);
      expect(c.selection.count, 1);
      c.dispose();
    });

    test('captured photo is added after existing selections', () async {
      final p = FakePlatform(assetCount: 3)
        ..cameraResult = const PickedMedia(
          id: 'camera:IMG_1.jpg',
          uri: 'file:///cache/IMG_1.jpg',
          path: '/cache/IMG_1.jpg',
          name: 'IMG_1.jpg',
          type: MediaType.image,
          isTemporary: true,
        );
      final c = make(p);
      await c.initialize();
      c.selection.toggle(c.assetAt(2));
      await c.capture(video: false);
      expect(c.selection.items.map((a) => a.id), <String>['2', 'camera:IMG_1.jpg']);
      final r = await c.buildResult();
      expect(r.items.last.path, '/cache/IMG_1.jpg');
      c.dispose();
    });
  });
}
