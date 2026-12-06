import '../models/enums.dart';
import '../models/media_permission_status.dart';
import '../platform/snap_gallery_platform.dart';

/// Thin wrapper over the platform permission calls.
///
/// Permissions are never requested implicitly: [request] is only called when
/// the user opens a feature that needs access.
class PermissionService {
  /// Creates the service.
  const PermissionService(this._platform);

  final SnapGalleryPlatform _platform;

  /// Current status.
  Future<MediaPermissionStatus> status(PickerMediaType mediaType) =>
      _platform.getPermissionStatus(mediaType);

  /// Prompts the user when the status is not yet determined, otherwise
  /// returns the current status without prompting.
  Future<MediaPermissionStatus> request(PickerMediaType mediaType) async {
    final current = await _platform.getPermissionStatus(mediaType);
    if (!current.canRequest) return current;
    return _platform.requestPermission(mediaType);
  }

  /// Lets the user change the limited selection.
  Future<MediaPermissionStatus> manageLimited(PickerMediaType mediaType) =>
      _platform.manageLimitedAccess(mediaType);

  /// Opens the app settings page.
  Future<void> openSettings() => _platform.openAppSettings();
}
