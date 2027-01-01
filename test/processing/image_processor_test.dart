import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/processing/image_processor.dart';

void main() {
  group('fitWithin', () {
    test('never upscales', () {
      final r = fitWithin(800, 600, 2000, 2000);
      expect((r.width, r.height), (800, 600));
    });

    test('limits the longest side keeping the ratio', () {
      final r = fitWithin(4000, 3000, 1000, 1000);
      expect((r.width, r.height), (1000, 750));
    });

    test('portrait photo', () {
      final r = fitWithin(3000, 4000, 1000, 1000);
      expect((r.width, r.height), (750, 1000));
    });

    test('only a max width', () {
      final r = fitWithin(4000, 2000, 1000, null);
      expect((r.width, r.height), (1000, 500));
    });

    test('both limits, tighter one wins', () {
      final r = fitWithin(4000, 2000, 3000, 500);
      expect((r.width, r.height), (1000, 500));
    });

    test('no limits', () {
      final r = fitWithin(4000, 2000, null, null);
      expect((r.width, r.height), (4000, 2000));
    });
  });

  group('encodeJpegFromRgba', () {
    test('produces a JPEG', () {
      final rgba = Uint8List(4 * 4 * 4);
      for (var i = 0; i < rgba.length; i += 4) {
        rgba[i] = 200;
        rgba[i + 1] = 30;
        rgba[i + 2] = 60;
        rgba[i + 3] = 255;
      }
      final jpg = encodeJpegFromRgba(rgba, 4, 4, 80);
      expect(jpg[0], 0xFF);
      expect(jpg[1], 0xD8);
      final decoded = img.decodeJpg(jpg)!;
      expect((decoded.width, decoded.height), (4, 4));
    });

    test('flattens transparency onto white', () {
      final rgba = Uint8List.fromList(<int>[0, 0, 0, 0]);
      final jpg = encodeJpegFromRgba(rgba, 1, 1, 100);
      final px = img.decodeJpg(jpg)!.getPixel(0, 0);
      expect(px.r, greaterThan(240));
      expect(px.g, greaterThan(240));
    });
  });

  group('MediaProcessingOptions', () {
    test('equality and defaults', () {
      expect(const MediaProcessingOptions(),
          const MediaProcessingOptions(quality: 85));
      expect(const MediaProcessingOptions().format, ImageOutputFormat.jpeg);
    });
  });

  testWidgets('ImageProcessor resizes and re-encodes a photo', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('snap_gallery_test');
      addTearDown(() => dir.delete(recursive: true));
      final source = img.Image(width: 400, height: 200);
      img.fill(source, color: img.ColorRgb8(10, 120, 200));
      final file = File('${dir.path}/big.png')
        ..writeAsBytesSync(img.encodePng(source));
      final media = PickedMedia(
        id: '1',
        uri: file.uri.toString(),
        path: file.path,
        name: 'big.png',
        type: MediaType.image,
        sizeBytes: file.lengthSync(),
      );
      final out = await const ImageProcessor().process(
        media,
        const MediaProcessingOptions(maxWidth: 100, maxHeight: 100, quality: 70),
      );
      expect(out.width, 100);
      expect(out.height, 50);
      expect(out.mimeType, 'image/jpeg');
      expect(out.name, 'big.jpg');
      expect(out.isTemporary, isTrue);
      expect(File(out.path!).existsSync(), isTrue);
      expect(out.sizeBytes, File(out.path!).lengthSync());
      await clearProcessedFiles();
    });
  });

  testWidgets('videos and undecodable files pass through untouched',
      (tester) async {
    await tester.runAsync(() async {
      const video = PickedMedia(
        id: 'v',
        uri: 'file:///v.mp4',
        path: '/v.mp4',
        name: 'v.mp4',
        type: MediaType.video,
      );
      final same = await const ImageProcessor()
          .process(video, const MediaProcessingOptions(maxWidth: 10));
      expect(identical(same, video), isTrue);

      const missing = PickedMedia(
        id: 'm',
        uri: 'file:///nope.jpg',
        path: '/definitely/not/here.jpg',
        name: 'nope.jpg',
        type: MediaType.image,
      );
      final unchanged = await const ImageProcessor()
          .process(missing, const MediaProcessingOptions(maxWidth: 10));
      expect(identical(unchanged, missing), isTrue);
    });
  });
}
