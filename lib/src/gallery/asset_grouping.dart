import '../models/media_asset.dart';

/// A run of consecutive assets that share a calendar day.
class AssetGroup {
  /// Creates a group.
  const AssetGroup(this.label, this.assets);

  /// Header text, for example "Today" or "Mon, 3 Dec".
  final String label;

  /// Assets of the day, in their original order.
  final List<MediaAsset> assets;
}

const List<String> _weekdays = <String>[
  'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', //
];
const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Header text for [day] relative to [now].
String dayLabel(DateTime day, DateTime now) {
  final d = DateTime(day.year, day.month, day.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  final text = '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  return d.year == today.year ? text : '$text ${d.year}';
}

/// Splits [assets] into consecutive same-day groups. Assets without a date
/// form their own "Unknown date" group. The input order is kept, so sort the
/// assets first (the gallery already does).
List<AssetGroup> groupAssetsByDay(List<MediaAsset> assets, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final groups = <AssetGroup>[];
  String? currentKey;
  var current = <MediaAsset>[];
  var currentLabel = '';
  void flush() {
    if (current.isNotEmpty) groups.add(AssetGroup(currentLabel, current));
  }

  for (final asset in assets) {
    final created = asset.createdAt?.toLocal();
    final key = created == null
        ? 'unknown'
        : '${created.year}-${created.month}-${created.day}';
    if (key != currentKey) {
      flush();
      current = <MediaAsset>[];
      currentKey = key;
      currentLabel =
          created == null ? 'Unknown date' : dayLabel(created, reference);
    }
    current.add(asset);
  }
  flush();
  return groups;
}
