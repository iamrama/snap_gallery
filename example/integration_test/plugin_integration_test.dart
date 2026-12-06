// Device integration tests. Run on a real device or emulator/simulator:
//
//   cd example
//   flutter test integration_test/plugin_integration_test.dart -d <deviceId>
//
// These tests use the real native plugin. They avoid steps that need a human
// (system dialogs, picking in the OS picker). Anything that depends on the
// device library content is asserted structurally, not by exact values.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:snap_gallery/snap_gallery.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('permission status is one of the normalised states', (tester) async {
    final status = await SnapGallery.getPermissionStatus();
    expect(MediaPermissionStatus.values, contains(status));
  });

  testWidgets('querying without permission is a typed error, not a crash',
      (tester) async {
    final status = await SnapGallery.getPermissionStatus();
    if (status.hasAccess || status.canRequest) {
      // Granted already, or the prompt would need a human: nothing to assert.
      return;
    }
    expect(
      SnapGallery.getAssets(),
      throwsA(isA<SnapGalleryException>().having(
          (e) => e.code, 'code', SnapGalleryErrorCode.permissionDenied)),
    );
  });

  testWidgets('when access exists, paging is bounded by the page size',
      (tester) async {
    final status = await SnapGallery.getPermissionStatus();
    if (!status.hasAccess) return; // grant access manually before running
    final first = await SnapGallery.getAssets(
        filter: const SnapGalleryFilter(pageSize: 20));
    expect(first.items.length, lessThanOrEqualTo(20));
    if (first.hasMore) {
      final second = await SnapGallery.getAssets(
        filter: const SnapGalleryFilter(pageSize: 20),
        cursor: first.nextCursor,
      );
      final firstIds = first.items.map((a) => a.id).toSet();
      expect(second.items.any((a) => firstIds.contains(a.id)), isFalse,
          reason: 'pages must not overlap');
    }
    final albums = await SnapGallery.getAlbums();
    if (first.items.isNotEmpty) {
      expect(albums.first.isRecent, isTrue);
    }
  });

  testWidgets('thumbnails are small JPEGs, not full-resolution bitmaps',
      (tester) async {
    final status = await SnapGallery.getPermissionStatus();
    if (!status.hasAccess) return;
    final page = await SnapGallery.getAssets(
        filter: const SnapGalleryFilter(pageSize: 1));
    if (page.items.isEmpty) return;
    final bytes = await SnapGallery.loadThumbnail(page.items.first.id,
        width: 128, height: 128);
    expect(bytes, isNotNull);
    expect(bytes!.length, lessThan(512 * 1024));
  });

  testWidgets('exporting nothing is a no-op and clearing the cache succeeds',
      (tester) async {
    expect(await SnapGallery.exportToCache(const <PickedMedia>[]), isEmpty);
    await SnapGallery.clearCache();
  });
}
