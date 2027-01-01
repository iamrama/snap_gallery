import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/ui/asset_tile.dart';

import 'support/fake_platform.dart';

PickedMedia media(String id) => PickedMedia(
      id: id,
      uri: 'content://x/$id',
      name: '$id.jpg',
      type: MediaType.image,
    );

void main() {
  late FakePlatform platform;

  setUp(() {
    platform = FakePlatform(assetCount: 8);
    SnapGallery.platformForTesting = platform;
  });

  group('system picker', () {
    Future<SnapGalleryResult?> pickSystem(
      WidgetTester tester,
      SnapGalleryConfig config,
    ) async {
      SnapGalleryResult? result;
      var finished = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await SnapGallery.pickImages(context, config: config);
              finished = true;
            },
            child: const Text('pick'),
          ),
        ),
      ));
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      expect(finished, isTrue);
      return result;
    }

    testWidgets('cancellation returns null', (tester) async {
      platform.systemResult = null;
      final r = await pickSystem(
          tester, const SnapGalleryConfig(mode: PickerMode.system));
      expect(r, isNull);
    });

    testWidgets('success preserves order and reports the system mode',
        (tester) async {
      platform.systemResult = <PickedMedia>[media('z'), media('a'), media('m')];
      final r = await pickSystem(
        tester,
        const SnapGalleryConfig(mode: PickerMode.system, maxSelection: 3),
      );
      expect(r, isNotNull);
      expect(r!.items.map((m) => m.id), <String>['z', 'a', 'm']);
      expect(r.mode, PickerMode.system);
      expect(platform.lastSystemMaxCount, 3);
      expect(platform.lastSystemAllowMultiple, isTrue);
      expect(platform.lastSystemMediaType, PickerMediaType.images);
    });

    testWidgets('single selection limits the picker to one item',
        (tester) async {
      platform.systemResult = <PickedMedia>[media('only')];
      await pickSystem(
        tester,
        const SnapGalleryConfig(mode: PickerMode.system, allowMultiple: false),
      );
      expect(platform.lastSystemAllowMultiple, isFalse);
      expect(platform.lastSystemMaxCount, 1);
    });

    testWidgets('copyToCache is forwarded', (tester) async {
      platform.systemResult = <PickedMedia>[media('a')];
      await pickSystem(
        tester,
        const SnapGalleryConfig(
          mode: PickerMode.system,
          exportOptions: ExportOptions(copyToCache: true),
        ),
      );
      expect(platform.lastSystemCopyToCache, isTrue);
    });
  });

  group('custom picker', () {
    testWidgets('close returns null; confirm returns ordered result',
        (tester) async {
      SnapGalleryResult? result;
      var finished = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              finished = false;
              result = await SnapGallery.pickMedia(
                context,
                config: const SnapGalleryConfig(showCamera: false),
              );
              finished = true;
            },
            child: const Text('pick'),
          ),
        ),
      ));

      // Cancel.
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(finished, isTrue);
      expect(result, isNull);

      // Select two items (third, then first) and confirm.
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AssetTile).at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AssetTile).at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.items.map((m) => m.id), <String>['2', '0']);
      expect(result!.mode, PickerMode.custom);
    });
  });

  group('data API', () {
    test('getAssets pages with a cursor', () async {
      final first = await SnapGallery.getAssets(
          filter: const SnapGalleryFilter(pageSize: 5));
      expect(first.items, hasLength(5));
      expect(first.hasMore, isTrue);
      final second = await SnapGallery.getAssets(
        filter: const SnapGalleryFilter(pageSize: 5),
        cursor: first.nextCursor,
      );
      expect(second.items, hasLength(3));
      expect(second.hasMore, isFalse);
    });

    test('getAlbums asks for permission only when undecided', () async {
      platform.permission = MediaPermissionStatus.notDetermined;
      await SnapGallery.getAlbums();
      expect(platform.requestedPermissions, hasLength(1));
      await SnapGallery.getAlbums();
      expect(platform.requestedPermissions, hasLength(1));
    });

    test('data calls throw when permission is denied', () async {
      platform.permission = MediaPermissionStatus.denied;
      expect(
        SnapGallery.getAssets(),
        throwsA(isA<SnapGalleryException>().having(
            (e) => e.code, 'code', SnapGalleryErrorCode.permissionDenied)),
      );
    });

    test('permission helpers pass through', () async {
      platform.permission = MediaPermissionStatus.limited;
      expect(await SnapGallery.getPermissionStatus(),
          MediaPermissionStatus.limited);
      expect(platform.requestedPermissions, isEmpty);
    });

    test('exportToCache returns temporary files in the same order', () async {
      final out = await SnapGallery.exportToCache(
          <PickedMedia>[media('b'), media('a')]);
      expect(out.map((m) => m.id), <String>['b', 'a']);
      expect(out.every((m) => m.path != null && m.isTemporary), isTrue);
      expect(await SnapGallery.exportToCache(const <PickedMedia>[]), isEmpty);
    });

    test('clearCache reaches the platform', () async {
      await SnapGallery.clearCache();
      expect(platform.clearCacheCalls, 1);
    });

    test('openCamera returns null when cancelled', () async {
      expect(await SnapGallery.openCamera(), isNull);
      expect(platform.cameraCalls, 1);
    });
  });
}
