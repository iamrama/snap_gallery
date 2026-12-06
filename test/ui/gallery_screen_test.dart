import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/ui/asset_tile.dart';
import 'package:snap_gallery/src/ui/gallery_screen.dart';
import 'package:snap_gallery/src/ui/selection_badge.dart';

import '../support/fake_platform.dart';

Future<void> pumpGallery(
  WidgetTester tester,
  FakePlatform platform, {
  SnapGalleryConfig config = const SnapGalleryConfig(showCamera: false),
}) async {
  // Phone-sized surface so the default three-column layout applies.
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: SnapGalleryScreen(config: config, platform: platform)),
  );
  await tester.pumpAndSettle();
}

Finder tile(int i) => find.byType(AssetTile).at(i);

void main() {
  testWidgets('renders a three-column grid of lazily built tiles',
      (tester) async {
    await pumpGallery(tester, FakePlatform(assetCount: 500));
    expect(find.byType(AssetTile), findsWidgets);
    // Far fewer widgets than assets: tiles are built lazily.
    expect(find.byType(AssetTile).evaluate().length, lessThan(30));
    final first = tester.getTopLeft(tile(0));
    final second = tester.getTopLeft(tile(1));
    final third = tester.getTopLeft(tile(2));
    final fourth = tester.getTopLeft(tile(3));
    expect(first.dy, second.dy);
    expect(second.dy, third.dy);
    expect(fourth.dy, greaterThan(first.dy));
  });

  testWidgets('shows numbered badges in selection order', (tester) async {
    await pumpGallery(tester, FakePlatform());
    await tester.tap(tile(2));
    await tester.pump();
    await tester.tap(tile(0));
    await tester.pump();
    final badges = tester
        .widgetList<SelectionBadge>(find.byType(SelectionBadge))
        .map((b) => b.index)
        .where((i) => i >= 0)
        .toList()
      ..sort();
    expect(badges, <int>[0, 1]);
    expect(find.text('2 of 10 selected'), findsOneWidget);
    expect(find.text('Next (2)'), findsOneWidget);
  });

  testWidgets('maximum selection is enforced with feedback', (tester) async {
    await pumpGallery(
      tester,
      FakePlatform(),
      config: const SnapGalleryConfig(showCamera: false, maxSelection: 2),
    );
    await tester.tap(tile(0));
    await tester.tap(tile(1));
    await tester.pump();
    await tester.tap(tile(2));
    await tester.pump();
    expect(find.text('You can select up to 2 items.'), findsOneWidget);
    expect(find.text('2 of 2 selected'), findsOneWidget);
  });

  testWidgets('single selection replaces the previous choice',
      (tester) async {
    await pumpGallery(
      tester,
      FakePlatform(),
      config: const SnapGalleryConfig(showCamera: false, allowMultiple: false),
    );
    await tester.tap(tile(0));
    await tester.pump();
    await tester.tap(tile(1));
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);
    final selected = tester
        .widgetList<AssetTile>(find.byType(AssetTile))
        .where((t) => t.selectionIndex >= 0)
        .toList();
    expect(selected, hasLength(1));
    expect(selected.single.asset.id, '1');
  });

  testWidgets('permission denied shows guidance and settings action',
      (tester) async {
    final platform = FakePlatform(permission: MediaPermissionStatus.denied);
    await pumpGallery(tester, platform);
    expect(find.text('Allow access to your photos'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await tester.pump();
    expect(platform.openSettingsCalls, 1);
    expect(find.byType(AssetTile), findsNothing);
  });

  testWidgets('restricted access explains that it cannot be changed',
      (tester) async {
    await pumpGallery(
        tester, FakePlatform(permission: MediaPermissionStatus.restricted));
    expect(find.text('Photo access is restricted'), findsOneWidget);
    expect(find.text('Open Settings'), findsNothing);
  });

  testWidgets('limited access shows a banner', (tester) async {
    await pumpGallery(
        tester, FakePlatform(permission: MediaPermissionStatus.limited));
    expect(find.text('You have given access to selected photos only.'),
        findsOneWidget);
    expect(find.byType(AssetTile), findsWidgets);
  });

  testWidgets('empty gallery shows the empty state', (tester) async {
    await pumpGallery(tester, FakePlatform(assetCount: 0));
    expect(find.text('No photos yet'), findsOneWidget);
  });

  testWidgets('the camera is the first tile when enabled', (tester) async {
    await pumpGallery(
      tester,
      FakePlatform(),
      config: const SnapGalleryConfig(
        filter: SnapGalleryFilter(mediaType: PickerMediaType.images),
      ),
    );
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    final cameraTopLeft =
        tester.getTopLeft(find.byIcon(Icons.photo_camera_outlined));
    final firstAsset = tester.getTopLeft(tile(0));
    expect(cameraTopLeft.dx, lessThan(firstAsset.dx));
  });

  testWidgets('cancelling the camera preserves previous selections',
      (tester) async {
    final platform = FakePlatform(); // cameraResult == null -> cancelled
    await pumpGallery(
      tester,
      platform,
      config: const SnapGalleryConfig(
        filter: SnapGalleryFilter(mediaType: PickerMediaType.images),
      ),
    );
    await tester.tap(tile(0));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await tester.pumpAndSettle();
    expect(platform.cameraCalls, 1);
    expect(find.text('1 of 10 selected'), findsOneWidget);
  });

  testWidgets('camera errors are shown, not swallowed', (tester) async {
    final platform = FakePlatform()
      ..cameraError = const SnapGalleryException(
        SnapGalleryErrorCode.cameraUnavailable,
        'This device has no camera.',
      );
    await pumpGallery(
      tester,
      platform,
      config: const SnapGalleryConfig(
        filter: SnapGalleryFilter(mediaType: PickerMediaType.images),
      ),
    );
    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await tester.pumpAndSettle();
    expect(find.text('This device has no camera.'), findsOneWidget);
  });

  testWidgets('album switching keeps valid selections', (tester) async {
    final platform = FakePlatform(
      assetCount: 6,
      albums: const <MediaAlbum>[
        MediaAlbum(id: MediaAlbum.recentId, name: 'Recent', assetCount: 6),
        MediaAlbum(id: 'trip', name: 'Trip', assetCount: 2),
      ],
      albumAssets: <String, List<MediaAsset>>{
        'trip': const <MediaAsset>[
          MediaAsset(id: 't1', type: MediaType.image, name: 'trip1.jpg'),
          MediaAsset(id: 't2', type: MediaType.image, name: 'trip2.jpg'),
        ],
      },
    );
    await pumpGallery(tester, platform);
    await tester.tap(tile(0));
    await tester.pump();
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    expect(find.byType(AssetTile).evaluate().length, 2);
    expect(find.text('1 of 10 selected'), findsOneWidget);
  });

  testWidgets('returns to the foreground after Settings re-checks permission',
      (tester) async {
    final platform = FakePlatform(permission: MediaPermissionStatus.denied);
    await pumpGallery(tester, platform);
    expect(find.byType(AssetTile), findsNothing);
    platform.permission = MediaPermissionStatus.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AssetTile), findsWidgets);
  });

  testWidgets('scrolling loads further pages lazily',
      (tester) async {
    final platform = FakePlatform(assetCount: 400);
    await pumpGallery(tester, platform);
    await tester.drag(find.byType(GridView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    // Loading further pages happened lazily, never the whole library.
    expect(platform.returnedPageSizes.every((n) => n <= 60), isTrue);
  });
}
