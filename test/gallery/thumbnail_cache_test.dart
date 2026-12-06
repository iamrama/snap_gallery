import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/src/thumbnails/thumbnail_cache.dart';
import 'package:snap_gallery/src/thumbnails/thumbnail_loader.dart';

import '../support/fake_platform.dart';

Uint8List bytes(int n) => Uint8List(n);

void main() {
  group('ThumbnailCache', () {
    test('never exceeds its byte budget', () {
      final cache = ThumbnailCache(maxBytes: 100, maxEntries: 1000);
      for (var i = 0; i < 50; i++) {
        cache.put('k$i', bytes(30));
      }
      expect(cache.sizeBytes, lessThanOrEqualTo(100));
      expect(cache.length, 3);
    });

    test('never exceeds its entry budget', () {
      final cache = ThumbnailCache(maxBytes: 1 << 20, maxEntries: 5);
      for (var i = 0; i < 20; i++) {
        cache.put('k$i', bytes(1));
      }
      expect(cache.length, 5);
    });

    test('evicts the least recently used entry', () {
      final cache = ThumbnailCache(maxBytes: 1 << 20, maxEntries: 2);
      cache.put('a', bytes(1));
      cache.put('b', bytes(1));
      cache.get('a'); // a is now most recent
      cache.put('c', bytes(1));
      expect(cache.get('b'), isNull);
      expect(cache.get('a'), isNotNull);
      expect(cache.get('c'), isNotNull);
    });

    test('ignores entries larger than the whole budget', () {
      final cache = ThumbnailCache(maxBytes: 10);
      cache.put('big', bytes(11));
      expect(cache.length, 0);
    });

    test('replacing a key keeps the byte count correct', () {
      final cache = ThumbnailCache(maxBytes: 100);
      cache.put('a', bytes(40));
      cache.put('a', bytes(10));
      expect(cache.sizeBytes, 10);
    });
  });

  group('ThumbnailLoader', () {
    test('serves repeated requests from cache', () async {
      final loader = ThumbnailLoader(platform: FakePlatform());
      final first = loader.request('1', 100, 100);
      expect(first.cached, isNull);
      await first.future;
      final second = loader.request('1', 100, 100);
      expect(second.cached, isNotNull);
    });

    test('cancel forwards the request id once', () async {
      final platform = FakePlatform();
      final loader = ThumbnailLoader(platform: platform);
      final r = loader.request('1', 100, 100);
      r.cancel();
      r.cancel();
      await Future<void>.delayed(Duration.zero);
      expect(platform.cancelled.length, 1);
    });
  });
}
