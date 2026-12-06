import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:snapgallery_example/main.dart';

void main() {
  testWidgets('home screen lists every demo', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SnapGalleryExampleApp());
    expect(find.text('Pick memories. Beautifully.'), findsOneWidget);
    for (final title in [
      'Custom image picker',
      'Native system picker',
      'Video picker',
      'Single selection',
      'Multiple selection',
      'Album browsing',
      'Permissions',
      'Theme customization',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
  });
}
