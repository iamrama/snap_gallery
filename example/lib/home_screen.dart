import 'package:flutter/material.dart';

import 'albums_screen.dart';
import 'permission_screen.dart';
import 'pick_demo_screen.dart';
import 'result_screen.dart';
import 'settings.dart';
import 'theme_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.settings});

  final ExampleSettings settings;

  void _go(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final entries = <_Entry>[
      _Entry(
        Icons.photo_library_outlined,
        'Custom image picker',
        'Instagram-like gallery rendered in Flutter',
        () => _go(context, PickDemoScreen(settings: settings, preset: DemoPreset.customImages, title: 'Custom image picker')),
      ),
      _Entry(
        Icons.phone_android,
        'Native system picker',
        'Android Photo Picker / iOS PHPicker',
        () => _go(context, PickDemoScreen(settings: settings, preset: DemoPreset.system, title: 'System picker')),
      ),
      _Entry(
        Icons.play_circle_outline,
        'Video picker',
        'Pick videos with durations',
        () => _go(context, PickDemoScreen(settings: settings, preset: DemoPreset.videos, title: 'Video picker')),
      ),
      _Entry(
        Icons.looks_one_outlined,
        'Single selection',
        'Pick exactly one item',
        () => _go(context, PickDemoScreen(settings: settings, preset: DemoPreset.single, title: 'Single selection')),
      ),
      _Entry(
        Icons.collections_outlined,
        'Multiple selection',
        'Numbered, reorderable, with a maximum',
        () => _go(context, PickDemoScreen(settings: settings, preset: DemoPreset.multiple, title: 'Multiple selection')),
      ),
      _Entry(
        Icons.folder_outlined,
        'Album browsing',
        'getAlbums() and paginated getAssets()',
        () => _go(context, const AlbumsScreen()),
      ),
      _Entry(
        Icons.lock_outline,
        'Permissions',
        'Status, request and exactly what each mode needs',
        () => _go(context, const PermissionScreen()),
      ),
      _Entry(
        Icons.palette_outlined,
        'Theme customization',
        'Dark, light, system and custom colors',
        () => _go(context, ThemeScreen(settings: settings)),
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('SnapGallery')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Pick memories. Beautifully.',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'One Dart API, two picker experiences. No backend, no analytics, '
              'no network.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white60),
            ),
            const SizedBox(height: 16),
            if (settings.lastResult != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.check_circle, color: Color(0xFF00D6A0)),
                  title: Text('Last result: ${settings.lastResult!.count} item(s)'),
                  subtitle: Text('Mode: ${settings.lastResult!.mode.name}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go(context, ResultScreen(result: settings.lastResult!)),
                ),
              ),
            for (final e in entries)
              Card(
                child: ListTile(
                  leading: Icon(e.icon),
                  title: Text(e.title),
                  subtitle: Text(e.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: e.onTap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Entry {
  const _Entry(this.icon, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}
