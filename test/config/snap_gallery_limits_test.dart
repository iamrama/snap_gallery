import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';

MediaAsset image({int size = 0}) =>
    MediaAsset(id: 'i', type: MediaType.image, sizeBytes: size);

MediaAsset video({int seconds = 0, int size = 0}) => MediaAsset(
      id: 'v',
      type: MediaType.video,
      duration: Duration(seconds: seconds),
      sizeBytes: size,
    );

void main() {
  group('SnapGalleryLimits', () {
    test('default restricts nothing', () {
      expect(SnapGalleryLimits.none.isActive, isFalse);
      expect(SnapGalleryLimits.none.checkAsset(image(size: 1 << 30)), isNull);
    });

    test('rejects files over the size limit', () {
      const limits = SnapGalleryLimits(maxFileSizeBytes: 1000);
      expect(limits.checkAsset(image(size: 1000)), isNull);
      final v = limits.checkAsset(image(size: 1001));
      expect(v?.type, LimitViolationType.fileTooLarge);
    });

    test('unknown size is not rejected while browsing', () {
      const limits = SnapGalleryLimits(maxFileSizeBytes: 1000);
      expect(limits.checkAsset(image(size: 0)), isNull);
    });

    test('video duration bounds', () {
      const limits = SnapGalleryLimits(
        maxVideoDuration: Duration(seconds: 30),
        minVideoDuration: Duration(seconds: 3),
      );
      expect(limits.checkAsset(video(seconds: 10)), isNull);
      expect(limits.checkAsset(video(seconds: 31))?.type,
          LimitViolationType.videoTooLong);
      expect(limits.checkAsset(video(seconds: 1))?.type,
          LimitViolationType.videoTooShort);
      // Unknown duration (0) is allowed.
      expect(limits.checkAsset(video(seconds: 0)), isNull);
      // Photos ignore video limits.
      expect(limits.checkAsset(image()), isNull);
    });

    test('per-type counts', () {
      const limits = SnapGalleryLimits(maxImages: 2, maxVideos: 1);
      expect(limits.checkAsset(image(), imagesSelected: 1), isNull);
      expect(limits.checkAsset(image(), imagesSelected: 2)?.type,
          LimitViolationType.tooManyImages);
      expect(limits.checkAsset(video(), videosSelected: 1)?.type,
          LimitViolationType.tooManyVideos);
    });

    test('messages are readable', () {
      const limits = SnapGalleryLimits(
        maxFileSizeBytes: 5 * 1024 * 1024,
        maxVideoDuration: Duration(seconds: 90),
      );
      expect(limits.checkAsset(image(size: 6 * 1024 * 1024))?.message,
          contains('5.0 MB'));
      expect(limits.checkAsset(video(seconds: 100))?.message,
          contains('1 min 30 s'));
    });

    test('equality', () {
      expect(const SnapGalleryLimits(maxImages: 2),
          const SnapGalleryLimits(maxImages: 2));
      expect(const SnapGalleryLimits(maxImages: 2),
          isNot(const SnapGalleryLimits(maxImages: 3)));
    });
  });
}
