import 'dart:io';

import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

/// Shows every field of a [SnapGalleryResult].
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.result});

  final SnapGalleryResult result;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late List<PickedMedia> _items = widget.result.items;
  String? _message;

  static String formatBytes(int bytes) {
    if (bytes <= 0) return 'unknown';
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }

  Future<void> _export() async {
    try {
      final exported = await SnapGallery.exportToCache(_items);
      setState(() {
        _items = exported;
        _message = 'Copied ${exported.length} item(s) to the temporary cache.';
      });
    } on SnapGalleryException catch (e) {
      setState(() => _message = '${e.code.name}: ${e.message}');
    }
  }

  Future<void> _clear() async {
    await SnapGallery.clearCache();
    setState(() => _message = 'Cache cleared. Exported files were deleted.');
  }

  Widget _thumb(PickedMedia m) {
    final path = m.path;
    Widget child;
    if (path != null && !m.isVideo) {
      child = Image.file(File(path), fit: BoxFit.cover, cacheWidth: 200,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image));
    } else if (widget.result.mode == PickerMode.custom && !m.id.startsWith('camera:') && path == null) {
      child = SnapGalleryThumbnail(assetId: m.id);
    } else {
      child = Icon(m.isVideo ? Icons.videocam : Icons.image_outlined);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(width: 64, height: 64, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<int>(0, (sum, m) => sum + m.sizeBytes);
    return Scaffold(
      appBar: AppBar(title: const Text('Result details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Selection complete', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text('Selection count: ${_items.length}'),
                  Text('Picker mode: ${widget.result.mode.name}'),
                  Text('Total size: ${formatBytes(total)}'),
                  if (widget.result.rejected.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Rejected by limits: ${widget.result.rejected.length}',
                        style: const TextStyle(color: Color(0xFFF05252))),
                    for (final r in widget.result.rejected)
                      Text('- ${r.media.name}: ${r.violation.message}',
                          style: const TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_message!, style: const TextStyle(color: Color(0xFF00D6A0))),
            ),
          Wrap(spacing: 8, children: [
            OutlinedButton(onPressed: _export, child: const Text('Export to cache')),
            OutlinedButton(onPressed: _clear, child: const Text('Clear cache')),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _thumb(_items[i]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i + 1}. ${_items[i].name}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('Dimensions: ${_items[i].width} x ${_items[i].height}'),
                          Text('File size: ${formatBytes(_items[i].sizeBytes)}'),
                          Text('MIME type: ${_items[i].mimeType.isEmpty ? 'unknown' : _items[i].mimeType}'),
                          if (_items[i].isVideo)
                            Text('Duration: ${_items[i].duration.inSeconds}s'),
                          Text('Temporary file: ${_items[i].isTemporary}'),
                          SelectableText('URI: ${_items[i].uri}',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                          if (_items[i].path != null)
                            SelectableText('Path: ${_items[i].path}',
                                style: const TextStyle(fontSize: 11, color: Colors.white54)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
