import 'package:flutter/material.dart';

import '../models/media_permission_status.dart';
import 'gallery_style.dart';

/// Centered message with optional actions, used for the loading, empty,
/// permission-denied and error states.
class StateView extends StatelessWidget {
  /// Creates a state view.
  const StateView({
    super.key,
    required this.style,
    required this.icon,
    required this.title,
    this.message,
    this.actions = const <Widget>[],
  });

  /// Resolved style.
  final GalleryStyle style;

  /// Leading icon.
  final IconData icon;

  /// Headline.
  final String title;

  /// Supporting text.
  final String? message;

  /// Buttons shown below the text.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: style.colors.secondary),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: style.title.copyWith(color: style.colors.text)),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!,
                  textAlign: TextAlign.center, style: style.caption.copyWith(fontSize: 14)),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 24),
              Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}

/// Builds a filled action button in the gallery style.
Widget stateButton(GalleryStyle style, String label, VoidCallback onPressed,
    {bool filled = true}) {
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(style.theme.bottomAction.borderRadius),
  );
  return filled
      ? FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: style.buttonColor,
            foregroundColor: style.buttonTextColor,
            shape: shape,
          ),
          onPressed: onPressed,
          child: Text(label),
        )
      : OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: style.colors.text,
            side: BorderSide(color: style.colors.secondary),
            shape: shape,
          ),
          onPressed: onPressed,
          child: Text(label),
        );
}

/// Guidance text for a non-granted permission state.
String permissionTitle(MediaPermissionStatus status) {
  switch (status) {
    case MediaPermissionStatus.restricted:
      return 'Photo access is restricted';
    case MediaPermissionStatus.unavailable:
      return 'Media library unavailable';
    default:
      return 'Allow access to your photos';
  }
}

/// Explains what the user can do about a non-granted permission state.
String permissionMessage(MediaPermissionStatus status) {
  switch (status) {
    case MediaPermissionStatus.restricted:
      return 'Access to photos is restricted by a device policy such as '
          'parental controls. It cannot be changed from this app.';
    case MediaPermissionStatus.unavailable:
      return 'This device does not provide a photo and video library.';
    case MediaPermissionStatus.denied:
      return 'Photos and videos stay on your device. To pick from your '
          'library, allow access in Settings.';
    default:
      return 'Photos and videos stay on your device. Allow access to browse '
          'your library.';
  }
}
