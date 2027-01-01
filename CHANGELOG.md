# Changelog

## 0.2.0

- Limits: `SnapGalleryLimits` (maximum file size, minimum / maximum video
  length, maximum photos and videos). Refused items are explained in the
  custom gallery and reported in `SnapGalleryResult.rejected`; new error code
  `SnapGalleryErrorCode.limitExceeded`.
- Photo processing: `MediaProcessingOptions` (maximum width / height, JPEG
  quality, JPEG or PNG output).
- Crop and rotate editor (`enableEditing`) with free and fixed aspect presets.
- Smart albums ("All photos", "All videos"), sort menu (newest / oldest) and
  grouping by day with sticky headers.
- Drag-to-select across the grid; `hapticFeedback` option.
- Optional Flutter camera screen (`CameraMode.custom`) built on `camera`.
- In-app video preview with seek bar, built on `video_player`.
- New dependencies: `camera`, `video_player`, `image`.
- None of the new options changes the default behaviour of 0.1.x.

## 0.1.2

Initial development release.

- Public API: `SnapGallery.pickImages / pickVideos / pickMedia / openCamera /
  getAlbums / getAssets / requestPermission / getPermissionStatus`, plus
  `exportToCache`, `clearCache`, `loadThumbnail`, `openAppSettings`.
- Custom gallery (Flutter UI): three-column responsive grid, camera tile,
  lazy native thumbnails, numbered selection badges, selected strip, album
  selector, full-screen preview with pinch zoom, removal and reordering,
  search, loading / empty / denied / limited / error states.
- System pickers: Android Photo Picker (with Storage Access Framework
  fallback) and iOS `PHPickerViewController`.
- Android: MediaStore keyset pagination, MediaStore thumbnails, runtime
  permissions for Android 12L / 13 / 14+ (partial access), camera capture,
  content-URI results, cache export, library change observer.
- iOS: PhotoKit queries, `PHCachingImageManager` thumbnails, limited library,
  camera capture, cache export, library change observer.
- Type-safe Pigeon platform channel.
- Theme system: dark (default), light, system, custom colors, typography,
  selection indicator, header and bottom-action styles.
- Example app, unit / widget tests, GitHub Actions CI and OIDC publishing.
