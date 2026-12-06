import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

/// Permission status, request flow and what each picker mode needs.
class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  MediaPermissionStatus? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final s = await SnapGallery.getPermissionStatus();
      if (mounted) setState(() => _status = s);
    } on SnapGalleryException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _request() async {
    try {
      final s = await SnapGallery.requestPermission();
      if (mounted) setState(() => _status = s);
    } on SnapGalleryException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Custom gallery access'),
                  const SizedBox(height: 4),
                  Text(_status?.name ?? _error ?? 'checking...',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    FilledButton(onPressed: _request, child: const Text('Request')),
                    OutlinedButton(onPressed: _refresh, child: const Text('Refresh')),
                    OutlinedButton(onPressed: SnapGallery.openAppSettings, child: const Text('Open settings')),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const _Info('System picker', [
            'Android: Photo Picker (ACTION_PICK_IMAGES). No permission required.',
            'iOS: PHPickerViewController. No permission required.',
          ]),
          const _Info('Custom gallery, Android', [
            'Android 12L and earlier: READ_EXTERNAL_STORAGE.',
            'Android 13: READ_MEDIA_IMAGES and/or READ_MEDIA_VIDEO.',
            'Android 14+: also READ_MEDIA_VISUAL_USER_SELECTED (limited access).',
          ]),
          const _Info('Custom gallery, iOS', [
            'NSPhotoLibraryUsageDescription (read/write authorization, limited library supported).',
          ]),
          const _Info('Camera', [
            'Android: none (system camera app).',
            'iOS: NSCameraUsageDescription, plus NSMicrophoneUsageDescription for video.',
          ]),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.title, this.lines);

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              for (final l in lines)
                Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $l')),
            ],
          ),
        ),
      );
}
