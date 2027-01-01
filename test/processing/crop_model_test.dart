import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/src/processing/crop_model.dart';

void main() {
  test('starts as the whole image', () {
    final m = CropModel(imageWidth: 400, imageHeight: 200);
    expect(m.isIdentity, isTrue);
    expect((m.outputWidth, m.outputHeight), (400, 200));
  });

  test('rotation swaps the output size and tracks the crop', () {
    final m = CropModel(imageWidth: 400, imageHeight: 200);
    m.rotateClockwise();
    expect((m.rotatedWidth, m.rotatedHeight), (200, 400));
    expect(m.quarterTurns, 1);
    expect(m.isIdentity, isFalse);
    m.rotateClockwise();
    m.rotateClockwise();
    m.rotateClockwise();
    expect(m.quarterTurns, 0);
    expect(m.isIdentity, isTrue);
  });

  test('a crop in a corner moves with the rotation', () {
    final m = CropModel(imageWidth: 100, imageHeight: 100)
      ..crop = const ui.Rect.fromLTRB(0, 0, 0.5, 0.25);
    m.rotateClockwise();
    // Top-left of the original ends up at the top-right.
    expect(m.crop.left, closeTo(0.75, 1e-9));
    expect(m.crop.top, closeTo(0, 1e-9));
    expect(m.crop.right, closeTo(1, 1e-9));
    expect(m.crop.bottom, closeTo(0.5, 1e-9));
  });

  test('aspect lock gives the exact pixel ratio', () {
    final m = CropModel(imageWidth: 400, imageHeight: 300)..setAspect(1);
    expect(m.outputWidth, m.outputHeight);
    expect(m.crop.left, greaterThanOrEqualTo(0));
    expect(m.crop.right, lessThanOrEqualTo(1));
    m.setAspect(16 / 9);
    expect(m.outputWidth / m.outputHeight, closeTo(16 / 9, 0.02));
  });

  test('rotating swaps a locked ratio', () {
    final m = CropModel(imageWidth: 400, imageHeight: 300)..setAspect(4 / 3);
    m.rotateClockwise();
    expect(m.aspect, closeTo(3 / 4, 1e-9));
    expect(m.outputWidth / m.outputHeight, closeTo(3 / 4, 0.02));
  });

  test('move stays inside the image', () {
    final m = CropModel(imageWidth: 100, imageHeight: 100)
      ..crop = const ui.Rect.fromLTWH(0.2, 0.2, 0.5, 0.5);
    m.moveBy(const ui.Offset(5, 5));
    expect(m.crop.right, closeTo(1, 1e-9));
    expect(m.crop.bottom, closeTo(1, 1e-9));
    m.moveBy(const ui.Offset(-5, -5));
    expect(m.crop.left, closeTo(0, 1e-9));
    expect(m.crop.top, closeTo(0, 1e-9));
    expect(m.crop.width, closeTo(0.5, 1e-9));
  });

  test('free corner drag keeps the opposite corner and a minimum size', () {
    final m = CropModel(imageWidth: 100, imageHeight: 100);
    m.dragHandle(CropHandle.topLeft, const ui.Offset(0.3, 0.4));
    expect(m.crop.left, closeTo(0.3, 1e-9));
    expect(m.crop.top, closeTo(0.4, 1e-9));
    expect(m.crop.right, closeTo(1, 1e-9));
    expect(m.crop.bottom, closeTo(1, 1e-9));
    m.dragHandle(CropHandle.topLeft, const ui.Offset(5, 5));
    expect(m.crop.width, closeTo(CropModel.minFraction, 1e-9));
    expect(m.crop.height, closeTo(CropModel.minFraction, 1e-9));
    expect(m.crop.right, closeTo(1, 1e-9));
  });

  test('locked corner drag keeps the ratio and stays inside', () {
    final m = CropModel(imageWidth: 400, imageHeight: 200)..setAspect(1);
    m.dragHandle(CropHandle.bottomRight, const ui.Offset(0.2, 0.2));
    expect(m.outputWidth / m.outputHeight, closeTo(1, 0.02));
    expect(m.crop.right, lessThanOrEqualTo(1 + 1e-9));
    expect(m.crop.bottom, lessThanOrEqualTo(1 + 1e-9));
    m.dragHandle(CropHandle.topLeft, const ui.Offset(0.1, 0.0));
    expect(m.outputWidth / m.outputHeight, closeTo(1, 0.03));
    expect(m.crop.left, greaterThanOrEqualTo(0));
  });

  test('reset restores everything', () {
    final m = CropModel(imageWidth: 100, imageHeight: 50)
      ..rotateClockwise()
      ..setAspect(1);
    m.reset();
    expect(m.isIdentity, isTrue);
    expect(m.aspect, isNull);
  });

  testWidgets('render produces the cropped, rotated size', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(const ui.Rect.fromLTWH(0, 0, 40, 20),
          ui.Paint()..color = const ui.Color(0xFFFF0000));
      final source = await recorder.endRecording().toImage(40, 20);
      final m = CropModel(imageWidth: 40, imageHeight: 20)
        ..rotateClockwise()
        ..crop = const ui.Rect.fromLTWH(0, 0, 1, 0.5);
      final out = await m.render(source);
      expect((out.width, out.height), (20, 20));
      out.dispose();
      source.dispose();
    });
  });
}
