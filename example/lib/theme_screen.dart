import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

import 'result_screen.dart';
import 'settings.dart';

/// Edits the SnapGalleryTheme and previews it in the real gallery.
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key, required this.settings});

  final ExampleSettings settings;

  static const _colors = <String, Color>{
    'Blue': Color(0xFF3B82F6),
    'Mint': Color(0xFF00D6A0),
    'Pink': Color(0xFFEC4899),
    'Orange': Color(0xFFF59E0B),
    'Purple': Color(0xFF8B5CF6),
  };

  Future<void> _preview(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    settings.update(() {
      settings.mode = PickerMode.custom;
      settings.mediaType = PickerMediaType.images;
    });
    try {
      final result = await settings.pick(context);
      if (result == null) return;
      settings.update(() => settings.lastResult = result);
      await navigator.push(MaterialPageRoute<void>(builder: (_) => ResultScreen(result: result)));
    } on SnapGalleryException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Theme customization')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Theme mode'),
            const SizedBox(height: 8),
            SegmentedButton<SnapGalleryThemeMode>(
              segments: const [
                ButtonSegment(value: SnapGalleryThemeMode.dark, label: Text('Dark')),
                ButtonSegment(value: SnapGalleryThemeMode.light, label: Text('Light')),
                ButtonSegment(value: SnapGalleryThemeMode.system, label: Text('System')),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (v) => settings.update(() => settings.themeMode = v.first),
            ),
            const SizedBox(height: 20),
            const Text('Primary color'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: [
                for (final e in _colors.entries)
                  ChoiceChip(
                    label: Text(e.key),
                    avatar: CircleAvatar(backgroundColor: e.value),
                    selected: settings.primary == e.value,
                    onSelected: (_) => settings.update(() => settings.primary = e.value),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Selection indicator'),
            const SizedBox(height: 8),
            SegmentedButton<SelectionIndicatorShape>(
              segments: const [
                ButtonSegment(value: SelectionIndicatorShape.circle, label: Text('Circle')),
                ButtonSegment(value: SelectionIndicatorShape.roundedSquare, label: Text('Square')),
              ],
              selected: {settings.indicatorShape},
              onSelectionChanged: (v) => settings.update(() => settings.indicatorShape = v.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show selection numbers'),
              value: settings.showNumbers,
              onChanged: (v) => settings.update(() => settings.showNumbers = v),
            ),
            Text('Grid columns: ${settings.gridColumns}'),
            Slider(
              min: 2,
              max: 6,
              divisions: 4,
              value: settings.gridColumns.toDouble(),
              onChanged: (v) => settings.update(() => settings.gridColumns = v.round()),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _preview(context),
              icon: const Icon(Icons.visibility),
              label: const Text('Preview in the gallery'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            ),
          ],
        ),
      ),
    );
  }
}
