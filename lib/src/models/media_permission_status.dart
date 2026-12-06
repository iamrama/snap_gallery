/// Normalised media-library permission state, identical on Android and iOS.
enum MediaPermissionStatus {
  /// The user has not been asked yet.
  notDetermined,

  /// Full access to the requested media types.
  granted,

  /// Access to a user-selected subset only (Android 14+ partial access, iOS
  /// limited library).
  limited,

  /// The user denied access.
  denied,

  /// Access is restricted by the system (parental controls, MDM). The user
  /// cannot change this in the app.
  restricted,

  /// The device has no media library or the feature is unavailable.
  unavailable;

  /// Whether at least some assets can be read.
  bool get hasAccess =>
      this == MediaPermissionStatus.granted ||
      this == MediaPermissionStatus.limited;

  /// Whether the user can still be prompted by the system.
  bool get canRequest => this == MediaPermissionStatus.notDetermined;
}
