import 'package:flutter_test/flutter_test.dart';
import 'package:snap_gallery/snap_gallery.dart';
import 'package:snap_gallery/src/gallery/asset_grouping.dart';

MediaAsset at(String id, DateTime? t) =>
    MediaAsset(id: id, type: MediaType.image, createdAt: t);

void main() {
  final now = DateTime(2026, 12, 11, 15);

  test('labels', () {
    expect(dayLabel(DateTime(2026, 12, 11, 1), now), 'Today');
    expect(dayLabel(DateTime(2026, 12, 10, 23), now), 'Yesterday');
    expect(dayLabel(DateTime(2026, 12, 3), now), 'Thu, 3 Dec');
    expect(dayLabel(DateTime(2025, 12, 3), now), 'Wed, 3 Dec 2025');
  });

  test('groups consecutive same-day assets and keeps order', () {
    final groups = groupAssetsByDay(<MediaAsset>[
      at('a', DateTime(2026, 12, 11, 14)),
      at('b', DateTime(2026, 12, 11, 9)),
      at('c', DateTime(2026, 12, 10, 20)),
      at('d', DateTime(2026, 12, 3, 8)),
    ], now: now);
    expect(groups.map((g) => g.label), <String>['Today', 'Yesterday', 'Thu, 3 Dec']);
    expect(groups[0].assets.map((e) => e.id), <String>['a', 'b']);
    expect(groups[2].assets.single.id, 'd');
  });

  test('assets without a date get their own group', () {
    final groups = groupAssetsByDay(<MediaAsset>[
      at('a', DateTime(2026, 12, 11)),
      at('b', null),
      at('c', null),
    ], now: now);
    expect(groups.last.label, 'Unknown date');
    expect(groups.last.assets, hasLength(2));
  });

  test('empty input', () {
    expect(groupAssetsByDay(const <MediaAsset>[]), isEmpty);
  });
}
