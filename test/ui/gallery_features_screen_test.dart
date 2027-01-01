import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/ui/asset_tile.dart';
import 'package:snap_gallery/src/ui/gallery_screen.dart';
import 'package:snap_gallery/src/ui/selection_badge.dart';

import '../support/fake_platform.dart';

Future<void> pump(
  WidgetTester tester,
  SnapGalleryConfig config, {
  FakePlatform? platform,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: SnapGalleryScreen(
        config: config,
        platform: platform ?? FakePlatform(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder tile(int i) => find.byType(AssetTile).at(i);

int selectedCount(WidgetTester tester) => tester
    .widgetList<SelectionBadge>(find.byType(SelectionBadge))
    .where((b) => b.index >= 0)
    .length;

void main() {
  testWidgets('a video over the duration limit is refused with a message',
      (tester) async {
    await pump(
      tester,
      const SnapGalleryConfig(
        showCamera: false,
        limits: SnapGalleryLimits(maxVideoDuration: Duration(seconds: 5)),
      ),
    );
    await tester.tap(tile(4)); // the fake library's first video (12 s)
    await tester.pump();
    expect(find.text('Videos can be at most 5 s long.'), findsOneWidget);
    expect(selectedCount(tester), 0);
    await tester.tap(tile(0));
    await tester.pump();
    expect(selectedCount(tester), 1);
  });

  testWidgets('group by day shows sticky headers and keeps the grid',
      (tester) async {
    await pump(
      tester,
      const SnapGalleryConfig(showCamera: false, groupByDate: true),
    );
    expect(find.text('Unknown date'), findsOneWidget);
    expect(find.byType(AssetTile), findsWidgets);
    await tester.tap(tile(1));
    await tester.pump();
    expect(selectedCount(tester), 1);
  });

  testWidgets('the sort menu can switch grouping on', (tester) async {
    await pump(tester, const SnapGalleryConfig(showCamera: false));
    expect(find.text('Unknown date'), findsNothing);
    await tester.tap(find.byIcon(Icons.sort));
    await tester.pumpAndSettle();
    expect(find.text('Newest first'), findsOneWidget);
    expect(find.text('Oldest first'), findsOneWidget);
    await tester.tap(find.text('Group by day'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Unknown date'), findsOneWidget);
  });

  testWidgets('the sort menu can be hidden', (tester) async {
    await pump(
      tester,
      const SnapGalleryConfig(showCamera: false, showSortMenu: false),
    );
    expect(find.byIcon(Icons.sort), findsNothing);
  });

  testWidgets('swiping across tiles selects them', (tester) async {
    await pump(tester, const SnapGalleryConfig(showCamera: false));
    await tester.timedDragFrom(
      tester.getCenter(tile(0)),
      const Offset(280, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(selectedCount(tester), greaterThanOrEqualTo(2));
  });

  testWidgets('drag select can be turned off', (tester) async {
    await pump(
      tester,
      const SnapGalleryConfig(showCamera: false, enableDragSelect: false),
    );
    await tester.timedDragFrom(
      tester.getCenter(tile(0)),
      const Offset(280, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(selectedCount(tester), 0);
  });

  testWidgets('smart albums appear in the album sheet', (tester) async {
    await pump(
      tester,
      const SnapGalleryConfig(
        showCamera: false,
        showSmartAlbums: true,
        filter: SnapGalleryFilter(mediaType: PickerMediaType.imagesAndVideos),
      ),
    );
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    expect(find.text('All photos'), findsOneWidget);
    expect(find.text('All videos'), findsOneWidget);
    await tester.tap(find.text('All videos'));
    await tester.pumpAndSettle();
    expect(find.byType(AssetTile).evaluate().length, 2);
  });
}
