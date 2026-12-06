import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/platform/messages.g.dart';
import 'package:snap_gallery/src/platform/pigeon_snap_gallery_platform.dart';

class _FakeHost extends SnapGalleryHostApi {
  Object? error;
  QueryMessage? lastQuery;
  SystemPickerMessage? lastPicker;

  void _maybeThrow() {
    final e = error;
    if (e != null) throw e;
  }

  @override
  Future<PermissionStatusMessage> getPermissionStatus(
      PermissionRequestMessage request) async {
    _maybeThrow();
    return PermissionStatusMessage.limited;
  }

  @override
  Future<MediaPageMessage> queryAssets(QueryMessage query) async {
    _maybeThrow();
    lastQuery = query;
    return MediaPageMessage(
      assets: <AssetMessage>[
        AssetMessage(
          id: '7',
          type: MediaTypeMessage.video,
          width: 1920,
          height: 1080,
          durationMs: 4000,
          createdAtMs: 1700000000000,
          mimeType: 'video/mp4',
          name: 'clip.mp4',
          sizeBytes: 99,
        ),
      ],
      nextCursor: 'c1',
      totalCount: 1,
    );
  }

  @override
  Future<Uint8List?> loadThumbnail(ThumbnailRequestMessage request) async =>
      null;

  @override
  Future<List<PickedMediaMessage>?> openSystemPicker(
      SystemPickerMessage options) async {
    lastPicker = options;
    return null; // user cancelled
  }

  @override
  Future<List<PickedMediaMessage>> exportToCache(
      ExportMessage request) async {
    return <PickedMediaMessage>[
      PickedMediaMessage(
        id: 'x',
        uri: 'file:///c/a.jpg',
        path: '/c/a.jpg',
        name: 'a.jpg',
        mimeType: 'image/jpeg',
        type: MediaTypeMessage.image,
        width: 10,
        height: 20,
        durationMs: 0,
        sizeBytes: 3,
        createdAtMs: 0,
        isTemporary: true,
      ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeHost host;
  late PigeonSnapGalleryPlatform platform;

  setUp(() {
    host = _FakeHost();
    platform = PigeonSnapGalleryPlatform(api: host);
  });

  test('normalises permission status', () async {
    expect(await platform.getPermissionStatus(PickerMediaType.images),
        MediaPermissionStatus.limited);
  });

  test('maps assets and forwards the query', () async {
    final page = await platform.getAssets(
      const SnapGalleryFilter(
        albumId: 'bucket',
        sort: SortOrder.oldestFirst,
        searchQuery: '  cat ',
        pageSize: 20,
      ),
      cursor: 'abc',
      requestId: 'r1',
    );
    expect(host.lastQuery!.albumId, 'bucket');
    expect(host.lastQuery!.sort, SortOrderMessage.oldestFirst);
    expect(host.lastQuery!.searchQuery, 'cat');
    expect(host.lastQuery!.pageSize, 20);
    expect(host.lastQuery!.cursor, 'abc');
    final a = page.items.single;
    expect(a.type, MediaType.video);
    expect(a.duration, const Duration(seconds: 4));
    expect(a.createdAt, DateTime.fromMillisecondsSinceEpoch(1700000000000));
    expect(page.hasMore, isTrue);
  });

  test('the Recent album id is not sent to native code', () async {
    await platform.getAssets(
      const SnapGalleryFilter(albumId: MediaAlbum.recentId),
      requestId: 'r',
    );
    expect(host.lastQuery!.albumId, isNull);
  });

  test('cancellation from the system picker is null', () async {
    final r = await platform.openSystemPicker(
      mediaType: PickerMediaType.imagesAndVideos,
      allowMultiple: true,
      maxCount: 4,
      copyToCache: false,
    );
    expect(r, isNull);
    expect(host.lastPicker!.maxCount, 4);
  });

  test('exports map to temporary picked media', () async {
    final r = await platform.exportToCache(<String>['content://x']);
    expect(r.single.isTemporary, isTrue);
    expect(r.single.path, '/c/a.jpg');
  });

  test('native errors are not swallowed', () async {
    host.error = PlatformException(code: 'permission_denied', message: 'nope');
    await expectLater(
      platform.getPermissionStatus(PickerMediaType.images),
      throwsA(isA<SnapGalleryException>()
          .having((e) => e.code, 'code', SnapGalleryErrorCode.permissionDenied)
          .having((e) => e.message, 'message', 'nope')
          .having((e) => e.nativeCode, 'nativeCode', 'permission_denied')),
    );
    host.error = PlatformException(code: 'boom', message: 'weird');
    await expectLater(
      platform.getPermissionStatus(PickerMediaType.images),
      throwsA(isA<SnapGalleryException>()
          .having((e) => e.code, 'code', SnapGalleryErrorCode.unknown)
          .having((e) => e.nativeCode, 'nativeCode', 'boom')),
    );
  });
}
