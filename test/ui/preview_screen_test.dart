import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/selection_controller.dart';
import 'package:snap_gallery/src/thumbnails/thumbnail_loader.dart';
import 'package:snap_gallery/src/ui/gallery_style.dart';
import 'package:snap_gallery/src/ui/preview_screen.dart';

import '../support/fake_platform.dart';

void main() {
  late SelectionController selection;
  late ThumbnailLoader loader;
  bool? popped;

  Future<void> open(WidgetTester tester, {int initial = 0}) async {
    popped = null;
    selection = SelectionController(maxCount: 5);
    for (final id in ['a', 'b', 'c']) {
      selection.toggle(MediaAsset(id: id, type: MediaType.image));
    }
    loader = ThumbnailLoader(platform: FakePlatform());
    final style = GalleryStyle(const SnapGalleryTheme(), Brightness.dark);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                popped = await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => PreviewScreen(
                      selection: selection,
                      loader: loader,
                      style: style,
                      initialIndex: initial,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows position and navigates with next / previous',
      (tester) async {
    await open(tester);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3'), findsOneWidget);
  });

  testWidgets('removes the current item from the selection', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Remove from selection'));
    await tester.pumpAndSettle();
    expect(selection.items.map((e) => e.id), <String>['b', 'c']);
    expect(find.text('1 of 2'), findsOneWidget);
  });

  testWidgets('removing the last item closes the preview', (tester) async {
    await open(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Remove from selection'));
      await tester.pumpAndSettle();
    }
    expect(selection.isEmpty, isTrue);
    expect(popped, isFalse);
  });

  testWidgets('confirm pops with true', (tester) async {
    await open(tester);
    await tester.tap(find.text('Use 3 selected'));
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  });

  testWidgets('supports pinch zoom (InteractiveViewer present)',
      (tester) async {
    await open(tester);
    final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer).first);
    expect(viewer.maxScale, greaterThan(1));
  });
}
