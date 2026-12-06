import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

import 'result_screen.dart';
import 'settings.dart';

/// Shows the options of one demo, runs the picker and opens the result.
class PickDemoScreen extends StatefulWidget {
  const PickDemoScreen({
    super.key,
    required this.settings,
    required this.preset,
    required this.title,
  });

  final ExampleSettings settings;
  final DemoPreset preset;
  final String title;

  @override
  State<PickDemoScreen> createState() => _PickDemoScreenState();
}

class _PickDemoScreenState extends State<PickDemoScreen> {
  ExampleSettings get s => widget.settings;

  @override
  void initState() {
    super.initState();
    s.applyPreset(widget.preset);
  }

  Future<void> _open() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final result = await s.pick(context);
      if (result == null) {
        messenger.showSnackBar(const SnackBar(content: Text('Cancelled (null result)')));
        return;
      }
      s.update(() => s.lastResult = result);
      await navigator.push(MaterialPageRoute<void>(builder: (_) => ResultScreen(result: result)));
    } on SnapGalleryException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${e.code.name}: ${e.message}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSystem = s.mode == PickerMode.system;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Row('Picker mode', child: SegmentedButton<PickerMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: PickerMode.custom, label: Text('Custom', softWrap: false)),
                ButtonSegment(value: PickerMode.system, label: Text('System', softWrap: false)),
              ],
              selected: {s.mode},
              onSelectionChanged: (v) => s.update(() => s.mode = v.first),
            )),
            _Row('Media type', child: DropdownButton<PickerMediaType>(
              value: s.mediaType,
              items: const [
                DropdownMenuItem(value: PickerMediaType.images, child: Text('Images')),
                DropdownMenuItem(value: PickerMediaType.videos, child: Text('Videos')),
                DropdownMenuItem(value: PickerMediaType.imagesAndVideos, child: Text('Images & videos')),
              ],
              onChanged: (v) => s.update(() => s.mediaType = v ?? s.mediaType),
            )),
            SwitchListTile(
              title: const Text('Multiple selection'),
              value: s.allowMultiple,
              onChanged: (v) => s.update(() => s.allowMultiple = v),
            ),
            if (s.allowMultiple)
              _Row('Max selection: ${s.maxSelection}', child: Slider(
                min: 2,
                max: 30,
                divisions: 28,
                value: s.maxSelection.toDouble().clamp(2, 30),
                onChanged: (v) => s.update(() => s.maxSelection = v.round()),
              )),
            SwitchListTile(
              title: const Text('Copy results to cache (file paths)'),
              subtitle: const Text('Needed to show thumbnails of system-picker results on Android'),
              value: s.copyToCache,
              onChanged: (v) => s.update(() => s.copyToCache = v),
            ),
            if (!isSystem) ...[
              SwitchListTile(title: const Text('Show camera'), value: s.showCamera, onChanged: (v) => s.update(() => s.showCamera = v)),
              SwitchListTile(title: const Text('Show albums'), value: s.showAlbums, onChanged: (v) => s.update(() => s.showAlbums = v)),
              SwitchListTile(title: const Text('Enable preview (long-press a photo)'), value: s.showPreview, onChanged: (v) => s.update(() => s.showPreview = v)),
              SwitchListTile(title: const Text('Enable search'), value: s.showSearch, onChanged: (v) => s.update(() => s.showSearch = v)),
              _Row('Grid columns: ${s.gridColumns}', child: Slider(
                min: 2,
                max: 6,
                divisions: 4,
                value: s.gridColumns.toDouble(),
                onChanged: (v) => s.update(() => s.gridColumns = v.round()),
              )),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _open,
              icon: const Icon(Icons.photo_library),
              label: Text(isSystem ? 'Open system picker' : 'Open gallery'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, {required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Flexible(child: child),
          ],
        ),
      );
}
