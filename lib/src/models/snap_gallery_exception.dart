/// Machine-readable error categories.
enum SnapGalleryErrorCode {
  /// Media permission was denied or restricted.
  permissionDenied,

  /// The device has no camera or it cannot be used (e.g. iOS simulator).
  cameraUnavailable,

  /// A referenced asset no longer exists.
  assetNotFound,

  /// Copying / exporting an asset failed.
  exportFailed,

  /// The operation was cancelled (e.g. superseded query).
  cancelled,

  /// An argument was invalid.
  invalidArgument,

  /// No foreground activity / view controller was available, or another
  /// operation is already active.
  unavailable,

  /// Every selected item broke a configured limit (see `SnapGalleryLimits`).
  limitExceeded,

  /// Any other native failure. See [SnapGalleryException.details].
  unknown,
}

/// Thrown for every failure surfaced by SnapGallery. Native errors are never
/// swallowed: their original code and message are kept in [nativeCode] and
/// [message].
class SnapGalleryException implements Exception {
  /// Creates a [SnapGalleryException].
  const SnapGalleryException(
    this.code,
    this.message, {
    this.nativeCode,
    this.details,
  });

  /// Normalised error category.
  final SnapGalleryErrorCode code;

  /// Human readable description.
  final String message;

  /// The raw platform error code, if the error originated natively.
  final String? nativeCode;

  /// Additional platform details, if any.
  final Object? details;

  /// Maps a native error code string to a [SnapGalleryErrorCode].
  static SnapGalleryErrorCode codeFromNative(String? native) {
    switch (native) {
      case 'permission_denied':
        return SnapGalleryErrorCode.permissionDenied;
      case 'camera_unavailable':
        return SnapGalleryErrorCode.cameraUnavailable;
      case 'asset_not_found':
        return SnapGalleryErrorCode.assetNotFound;
      case 'export_failed':
        return SnapGalleryErrorCode.exportFailed;
      case 'cancelled':
        return SnapGalleryErrorCode.cancelled;
      case 'invalid_argument':
        return SnapGalleryErrorCode.invalidArgument;
      case 'unavailable':
        return SnapGalleryErrorCode.unavailable;
      default:
        return SnapGalleryErrorCode.unknown;
    }
  }

  @override
  String toString() => 'SnapGalleryException(${code.name}): $message'
      '${nativeCode != null ? ' [native: $nativeCode]' : ''}';
}
