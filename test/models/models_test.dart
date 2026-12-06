import 'dart:ui' show Brightness, Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';

void main() {
  group('SnapGalleryFilter', () {
    test('defaults to page size 60, newest first, images and videos', () {
      const f = SnapGalleryFilter();
      expect(f.pageSize, 60);
      expect(f.sort, SortOrder.newestFirst);
      expect(f.mediaType, PickerMediaType.imagesAndVideos);
    });

    test('copyWith replaces and clears nullable fields', () {
      const f = SnapGalleryFilter(albumId: 'a', searchQuery: 'x');
      expect(f.copyWith(pageSize: 10).albumId, 'a');
      expect(f.copyWith(clearAlbum: true).albumId, isNull);
      expect(f.copyWith(clearSearch: true).searchQuery, isNull);
      expect(f.copyWith(sort: SortOrder.oldestFirst).sort,
          SortOrder.oldestFirst);
    });

    test('has value equality', () {
      expect(const SnapGalleryFilter(), const SnapGalleryFilter());
      expect(const SnapGalleryFilter(pageSize: 5),
          isNot(const SnapGalleryFilter()));
    });
  });

  group('SnapGalleryConfig', () {
    test('effectiveMax is 1 for single selection', () {
      const c = SnapGalleryConfig(allowMultiple: false, maxSelection: 8);
      expect(c.effectiveMax, 1);
      expect(const SnapGalleryConfig(maxSelection: 8).effectiveMax, 8);
    });

    test('rejects invalid values', () {
      expect(() => SnapGalleryConfig(maxSelection: 0), throwsAssertionError);
      expect(() => SnapGalleryConfig(gridColumns: 1), throwsAssertionError);
      expect(() => SnapGalleryConfig(gridColumns: 7), throwsAssertionError);
    });

    test('copyWith keeps untouched fields', () {
      const c = SnapGalleryConfig(maxSelection: 3, showSearch: true);
      final d = c.copyWith(showCamera: false);
      expect(d.maxSelection, 3);
      expect(d.showSearch, isTrue);
      expect(d.showCamera, isFalse);
    });
  });

  group('SnapGalleryResult', () {
    test('is unmodifiable and keeps order', () {
      final items = <PickedMedia>[
        const PickedMedia(id: 'b', uri: 'u:b', name: 'b', type: MediaType.image, sizeBytes: 5),
        const PickedMedia(id: 'a', uri: 'u:a', name: 'a', type: MediaType.video, sizeBytes: 7),
      ];
      final r = SnapGalleryResult(items: items, mode: PickerMode.custom);
      items.clear();
      expect(r.items.map((e) => e.id), <String>['b', 'a']);
      expect(r.count, 2);
      expect(r.totalSizeBytes, 12);
      expect(() => r.items.add(r.items.first), throwsUnsupportedError);
    });
  });

  group('MediaPermissionStatus', () {
    test('hasAccess / canRequest', () {
      expect(MediaPermissionStatus.granted.hasAccess, isTrue);
      expect(MediaPermissionStatus.limited.hasAccess, isTrue);
      expect(MediaPermissionStatus.denied.hasAccess, isFalse);
      expect(MediaPermissionStatus.restricted.hasAccess, isFalse);
      expect(MediaPermissionStatus.notDetermined.canRequest, isTrue);
      expect(MediaPermissionStatus.denied.canRequest, isFalse);
    });
  });

  group('SnapGalleryException', () {
    test('maps native codes', () {
      expect(SnapGalleryException.codeFromNative('permission_denied'),
          SnapGalleryErrorCode.permissionDenied);
      expect(SnapGalleryException.codeFromNative('camera_unavailable'),
          SnapGalleryErrorCode.cameraUnavailable);
      expect(SnapGalleryException.codeFromNative('cancelled'),
          SnapGalleryErrorCode.cancelled);
      expect(SnapGalleryException.codeFromNative('weird'),
          SnapGalleryErrorCode.unknown);
    });
  });

  group('SnapGalleryTheme', () {
    test('defaults to the premium dark palette', () {
      const theme = SnapGalleryTheme();
      final c = theme.resolveColors(Brightness.light);
      expect(c.background, const Color(0xFF090D16));
      expect(c.surface, const Color(0xFF151D2C));
      expect(c.primary, const Color(0xFF3B82F6));
      expect(c.accent, const Color(0xFF00D6A0));
      expect(c.text, const Color(0xFFF8FAFC));
      expect(c.secondary, const Color(0xFF9CA3AF));
      expect(c.error, const Color(0xFFF05252));
    });

    test('system mode follows brightness; custom colors win', () {
      const system = SnapGalleryTheme.system();
      expect(system.resolveColors(Brightness.dark), SnapGalleryColors.dark);
      expect(system.resolveColors(Brightness.light), SnapGalleryColors.light);
      final custom = SnapGalleryTheme(
        colors: SnapGalleryColors.dark.copyWith(primary: const Color(0xFFFF00FF)),
      );
      expect(custom.resolveColors(Brightness.light).primary,
          const Color(0xFFFF00FF));
    });
  });
}
