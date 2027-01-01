import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/camera/camera_service.dart';

void main() {
  test('mime types from extensions', () {
    expect(mimeTypeForPath('/a/b.JPG', video: false), 'image/jpeg');
    expect(mimeTypeForPath('/a/b.png', video: false), 'image/png');
    expect(mimeTypeForPath('/a/b.mov', video: true), 'video/quicktime');
    expect(mimeTypeForPath('/a/b.mp4', video: true), 'video/mp4');
    expect(mimeTypeForPath('/a/noext', video: true), 'video/mp4');
    expect(mimeTypeForPath('/a/noext', video: false), 'image/jpeg');
  });

  test('describes a capture as PickedMedia', () async {
    final dir = await Directory.systemTemp.createTemp('snap_cam');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/clip.mp4')..writeAsBytesSync(List<int>.filled(321, 1));
    final picked = pickedMediaFromCapture(CameraCapture(
      path: file.path,
      isVideo: true,
      duration: const Duration(seconds: 7),
    ));
    expect(picked.type, MediaType.video);
    expect(picked.sizeBytes, 321);
    expect(picked.duration, const Duration(seconds: 7));
    expect(picked.name, 'clip.mp4');
    expect(picked.path, file.path);
    expect(picked.mimeType, 'video/mp4');
    expect(picked.isTemporary, isTrue);
    expect(picked.uri, startsWith('file:'));
  });
}
