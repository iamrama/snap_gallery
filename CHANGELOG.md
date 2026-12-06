# Changelog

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
