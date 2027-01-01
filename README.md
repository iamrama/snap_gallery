# SnapGallery

**Pick memories. Beautifully.**

SnapGallery is a customizable, modern photo and video picker for
Flutter on Android and iOS. It offers two picker experiences behind **one Dart
API** and one set of result models:

| Mode | What it is | Permission needed |
|------|------------|-------------------|
| `PickerMode.custom` | A fully Flutter-rendered gallery on top of native media-library access (Android MediaStore, iOS PhotoKit) | Yes (see [Permission setup](#permission-setup)) |
| `PickerMode.system` | Android Photo Picker / iOS `PHPickerViewController` | **None** |

No backend, no authentication, no analytics, no network access. Photos are never
uploaded, logged or transmitted.

## Screenshots

<p align="center">
  <img src="docs/screenshots/home.png" width="280" alt="Example app home screen">
  &nbsp;&nbsp;
  <img src="docs/screenshots/custom-picker-settings.png" width="280" alt="Custom image picker demo settings">
</p>

The example app: demo home screen and the custom picker's configuration screen.

## Features

- One API: `pickImages`, `pickVideos`, `pickMedia`, `openCamera`, `getAlbums`,
  `getAssets`, `requestPermission`, `getPermissionStatus`.
- Custom gallery: responsive grid, camera tile, lazy native thumbnails, numbered
  selection badges, selected-items strip, sticky action bar, album selector,
  search by file name, full-screen preview (pinch zoom, previous / next,
  remove, drag to reorder, confirm), loading / empty / denied / restricted /
  limited-access / error states.
- Selection order is preserved. Cancelling returns `null`.
- Cursor pagination (default page size 60); thousands of assets are browsed
  without loading them all into memory. Thumbnails come from native thumbnail
  APIs and are held in a bounded LRU cache.
- Limits (file size, video length, photos / videos per pick), photo
  compression and resizing, a crop and rotate editor, an optional Flutter
  camera, in-app video preview, smart albums, sort and group by day,
  swipe-to-select and haptics. See [Advanced features](#advanced-features).
- Dark (default), light, system and fully custom themes.
- Type-safe Pigeon platform channel; native errors surface as
  `SnapGalleryException` with a stable error code.
- Temporary content URIs plus an explicit, safe cache-export API. Nothing is
  copied to permanent storage.

## Supported platforms

| Platform | Minimum | Notes |
|----------|---------|-------|
| Android  | API 24 (set `minSdk = 24` in your app) | Photo Picker via `ACTION_PICK_IMAGES` (Android 13+, or R/S/T with the picker extension), Storage Access Framework fallback below that |
| iOS      | 14.0   | `PHPickerViewController` requires iOS 14; ordered selection in the system picker requires iOS 15 |

Web, desktop: not supported.

## Installation

```yaml
dependencies:
  snap_gallery: ^0.2.0
```

```dart
import 'package:snap_gallery/snap_gallery.dart';
```

## Basic usage

```dart
final result = await SnapGallery.pickImages(
  context,
  config: const SnapGalleryConfig(maxSelection: 5),
);

if (result == null) return; // the user cancelled

for (final media in result.items) {
  print('${media.name} ${media.width}x${media.height} ${media.uri}');
}
```

`result.items` is in the order the user selected the items.

### Custom picker usage

```dart
final result = await SnapGallery.pickMedia(
  context,
  config: SnapGalleryConfig(
    mode: PickerMode.custom,          // default
    maxSelection: 10,
    showCamera: true,
    showAlbums: true,
    showPreview: true,                // long-press a photo to preview
    showSearch: true,
    gridColumns: 3,
    filter: const SnapGalleryFilter(sort: SortOrder.newestFirst, pageSize: 60),
    theme: const SnapGalleryTheme.dark(),
  ),
);
```

### System picker usage

```dart
final result = await SnapGallery.pickImages(
  context,
  config: const SnapGalleryConfig(
    mode: PickerMode.system,          // no permission prompt
    maxSelection: 4,
    exportOptions: ExportOptions(copyToCache: true),
  ),
);
```

Custom-gallery-only options (`showCamera`, `showAlbums`, `showPreview`,
`showSearch`, `gridColumns`, `theme`) are ignored in system mode.

### Multiple selection

`allowMultiple: true` (default) with `maxSelection` (default 10). With
`allowMultiple: false` exactly one item is picked and `maxSelection` is
ignored.

### Video selection

```dart
final videos = await SnapGallery.pickVideos(context);
final first = videos?.items.first;
print(first?.duration);
```

The preview shows the poster frame and duration; tap play to watch the video
in the app (see [Advanced features](#advanced-features)).

### Album browsing

```dart
final albums = await SnapGallery.getAlbums(mediaType: PickerMediaType.images);

var page = await SnapGallery.getAssets(
  filter: SnapGalleryFilter(albumId: albums[1].id, pageSize: 60),
);
while (true) {
  for (final asset in page.items) { /* asset.id, asset.name, ... */ }
  if (!page.hasMore) break;
  page = await SnapGallery.getAssets(
    filter: SnapGalleryFilter(albumId: albums[1].id),
    cursor: page.nextCursor,
  );
}
```

Show thumbnails with the `SnapGalleryThumbnail(assetId: ...)` widget or
`SnapGallery.loadThumbnail`. These APIs request permission first if it has not
been decided yet and throw `SnapGalleryException(permissionDenied)` otherwise.

### Camera integration

```dart
final photo = await SnapGallery.openCamera();          // null if cancelled
final video = await SnapGallery.openCamera(captureVideo: true);
```

`SnapGallery.openCamera` uses the system camera UI (live preview, front / rear
switching, flash, retake / use). The file is written to the app cache, not to
the photo library. The custom gallery's camera tile can use SnapGallery's own
camera instead (`cameraMode: CameraMode.custom`).
In the custom gallery the camera tile appends the capture to the current
selection.

### Exporting to a file

Picked items always have a `uri`. A local file `path` exists only for captured
or exported items.

```dart
final files = await SnapGallery.exportToCache(result.items);
print(files.first.path);        // temporary file
await SnapGallery.clearCache(); // delete every exported / captured file
```

`ExportOptions(copyToCache: true)` does the same automatically when picking.

## Advanced features

Every option below is off by default or harmless when unused. They live on
`SnapGalleryConfig`; everything except the gallery-only items also works with
`PickerMode.system`.

```dart
final result = await SnapGallery.pickMedia(
  context,
  config: SnapGalleryConfig(
    maxSelection: 6,
    // Limits: refused items show a message in the custom gallery and are
    // reported in `result.rejected` for the system picker.
    limits: const SnapGalleryLimits(
      maxFileSizeBytes: 10 * 1024 * 1024,
      maxVideoDuration: Duration(seconds: 60),
      maxVideos: 2,
    ),
    // Resize and re-encode photos (a temporary copy; originals are untouched).
    processing: const MediaProcessingOptions(
      maxWidth: 1600,
      maxHeight: 1600,
      quality: 82,
    ),
    // Custom gallery only:
    showSmartAlbums: true,   // "All photos" / "All videos" in the album sheet
    groupByDate: true,       // sticky day headers; also in the sort menu
    enableEditing: true,     // crop and rotate in the preview
    cameraMode: CameraMode.custom, // SnapGallery's own Flutter camera
    enableDragSelect: true,  // swipe across tiles to select / deselect
    hapticFeedback: true,
  ),
);
for (final r in result?.rejected ?? const <RejectedMedia>[]) {
  debugPrint('${r.media.name}: ${r.violation.message}');
}
```

- **Limits.** `SnapGalleryLimits` supports a maximum file size, minimum and
  maximum video length, and separate photo and video counts. The custom
  gallery refuses an item as soon as it is tapped. Items whose size is unknown
  while browsing are re-checked when you confirm, and items that break a limit
  end up in `SnapGalleryResult.rejected`. If every item is refused,
  `SnapGalleryException` with `SnapGalleryErrorCode.limitExceeded` is thrown.
- **Compression and resize.** `MediaProcessingOptions` limits the longest side
  and sets JPEG quality (or PNG output). Only photos are processed; a photo that
  cannot be decoded is returned unchanged. Output files are temporary and are
  removed by `SnapGallery.clearCache()`.
- **Crop and rotate.** With `enableEditing`, the preview shows an edit button
  for photos. Free crop, 1:1, 4:3, 3:4, 16:9 and 9:16 presets and 90-degree
  rotation. The edited copy replaces the original in the result.
- **Smart albums, sort and group.** The header sort menu switches between
  newest and oldest first and turns day grouping on or off.
- **Drag to select.** Swipe horizontally starting on a tile; the first tile
  decides whether the swipe selects or deselects.
- **In-app video preview.** Videos play inside the preview (tap play). Nothing
  is loaded until you tap. Turn off with `enableVideoPlayback: false`.
- **SnapGallery camera.** `CameraMode.custom` opens a Flutter camera screen
  (preview, flash, pinch zoom, tap to focus, front / rear switch, photo and
  video) built on the `camera` package. It needs these permissions:
  - iOS: `NSCameraUsageDescription`, plus `NSMicrophoneUsageDescription` for
    video.
  - Android: `CAMERA`, plus `RECORD_AUDIO` for video, declared in your app
    manifest if they are not already merged in. **Once your app declares
    `CAMERA`, the Android system camera (`CameraMode.system`) only works after
    the permission has been granted**, so pick one camera mode per app, or
    request the permission yourself first.

New dependencies in 0.2: `camera`, `video_player` (first-party Flutter
plugins) and the pure Dart `image` package (used only to encode JPEG).

## Permission setup

Permissions are requested only when the user opens a feature that needs them
(the custom gallery, `getAlbums`, `getAssets`, or `requestPermission`).

### What each mode requires

| | Android | iOS |
|-|---------|-----|
| **System picker** | Nothing | Nothing |
| **Custom gallery** | 12L and earlier: `READ_EXTERNAL_STORAGE`<br>13: `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` (only the types you pick)<br>14+: additionally `READ_MEDIA_VISUAL_USER_SELECTED` (partial access) | `NSPhotoLibraryUsageDescription` |
| **Camera** | Nothing (the system camera app is used). If *your* app declares `android.permission.CAMERA`, the system requires it to be granted. | `NSCameraUsageDescription`; for video also `NSMicrophoneUsageDescription` |

### Android

The plugin manifest declares the media permissions used by the custom gallery,
plus `<queries>` entries for the camera / picker intents and a `FileProvider`
(cache directory only). If your app uses **only** `PickerMode.system`, remove
the permissions from your merged manifest:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
          xmlns:tools="http://schemas.android.com/tools">
  <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove" />
  <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />
  <uses-permission android:name="android.permission.READ_MEDIA_VIDEO" tools:node="remove" />
  <uses-permission android:name="android.permission.READ_MEDIA_VISUAL_USER_SELECTED" tools:node="remove" />
</manifest>
```

Google Play restricts broad photo / video permissions; apps that only need a
one-off pick should use system mode.

Statuses: `notDetermined` (never asked), `granted`, `limited` (Android 14+
partial access), `denied`, `restricted`, `unavailable`. Android cannot tell
"never asked" from "denied" by itself, so the plugin records whether it has
asked (a boolean in app-private `SharedPreferences`).

### iOS

Add to `Info.plist` (only the keys for features you use):

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose photos and videos from your library.</string>
<key>NSCameraUsageDescription</key>
<string>Capture a photo or video.</string>
<key>NSMicrophoneUsageDescription</key>
<string>Record sound with videos.</string>
```

The plugin checks that the key exists and returns an `unavailable` error
instead of letting iOS crash the app. Limited library access is supported: only
accessible assets are shown, with a banner that opens the system "manage
selection" UI. Set your iOS deployment target to 14.0 or later.

## Theme customization

```dart
SnapGalleryConfig(
  theme: SnapGalleryTheme(
    mode: SnapGalleryThemeMode.dark,           // dark | light | system
    colors: SnapGalleryColors.dark.copyWith(primary: const Color(0xFFEC4899)),
    typography: const SnapGalleryTypography(fontFamily: 'Inter'),
    selectionIndicator: const SelectionIndicatorStyle(
      shape: SelectionIndicatorShape.roundedSquare,
      size: 26,
      showNumber: true,
    ),
    header: const SnapGalleryHeaderStyle(height: 56),
    bottomAction: const SnapGalleryBottomActionStyle(label: 'Done', borderRadius: 24),
    tileSpacing: 2,
  ),
);
```

Default dark palette: background `#090D16`, surface `#151D2C`, primary
`#3B82F6`, accent `#00D6A0`, text `#F8FAFC`, secondary `#9CA3AF`, error
`#F05252`.

## API reference

| Symbol | Purpose |
|--------|---------|
| `SnapGallery.pickImages(context, {config})` | Pick photos. `null` on cancel |
| `SnapGallery.pickVideos(context, {config})` | Pick videos. `null` on cancel |
| `SnapGallery.pickMedia(context, {config})` | Pick photos and videos. `null` on cancel |
| `SnapGallery.openCamera({captureVideo, preferFrontCamera})` | System camera. `null` on cancel |
| `SnapGallery.getAlbums({mediaType})` | Albums, "Recent" first |
| `SnapGallery.getAssets({filter, cursor})` | One `MediaPage` |
| `SnapGallery.loadThumbnail(id, {width, height})` | JPEG bytes |
| `SnapGallery.requestPermission({mediaType})` | Prompts only if undecided |
| `SnapGallery.getPermissionStatus({mediaType})` | Never prompts |
| `SnapGallery.openAppSettings()` | Opens the app's settings page |
| `SnapGallery.exportToCache(items)` / `clearCache()` | Temporary file copies |
| `SnapGallery.libraryChanges` | Stream: the media library changed |
| `SnapGalleryConfig` | Mode, selection, visibility flags, grid, theme, export |
| `SnapGalleryFilter` | Media type, sort, album, search, page size (default 60) |
| `SnapGalleryResult` | `items`, `mode`, `count`, `totalSizeBytes` |
| `PickedMedia` | `uri`, `path?`, `name`, `mimeType`, `width`, `height`, `duration`, `sizeBytes`, `isTemporary` |
| `MediaAsset`, `MediaAlbum`, `MediaPage` | Library browsing models |
| `MediaPermissionStatus` | `notDetermined`, `granted`, `limited`, `denied`, `restricted`, `unavailable` |
| `SnapGalleryTheme` (+ colors, typography, indicator, header, bottom action) | Visual styling |
| `SnapGalleryException` | `code` (`SnapGalleryErrorCode`), `message`, `nativeCode`, `details` |

Error codes: `permissionDenied`, `cameraUnavailable`, `assetNotFound`,
`exportFailed`, `cancelled`, `invalidArgument`, `unavailable`, `unknown`.

## Known limitations

- **Camera UI is the system camera by default.** `CameraMode.custom` is
  opt-in and built on the `camera` package; it has no timer, filters or
  resolution picker.
- **Editing is crop and rotate only** (no filters, drawing or video trimming).
  The editor works on a copy decoded at up to 4096 px on the longest side.
- **Video preview** plays through `video_player`. iOS videos are copied to the
  cache first, which can take a moment for long clips. Compression, resizing and
  editing apply to photos only.
- **Compression** decodes with the platform codec (so HEIC works on iOS) and
  encodes JPEG in Dart; it is slower than native encoders on large photos.
- **Limits in the system picker** cannot stop the OS picker from showing an
  item; they are applied afterwards and refused items are listed in
  `SnapGalleryResult.rejected`.
- **Android size limits** for library photos are known while browsing only
  when MediaStore reports a size; others are checked when you confirm.
- **iOS custom mode:** `sizeBytes` and `mimeType` are exact only after export
  (PhotoKit does not expose file size without reading the resource); the
  asset `name` is empty in grid pages and resolved when the selection is
  loaded. Search scans file names and can be slower on huge libraries.
  Pagination cursors are offsets, so a library change during paging can shift
  items.
- **iOS system picker** returns temporary file copies (the OS only provides
  them for the duration of the callback); HEIC stays HEIC.
- **Android system picker** returns `content://` URIs with temporary read
  access; use `ExportOptions(copyToCache: true)` or `exportToCache` for files.
  On Android versions without a Photo Picker the Storage Access Framework
  picker is used and the `maxSelection` limit is enforced by truncation.
- **Android < 10:** thumbnails use the legacy MediaStore thumbnail tables.
- **Process death:** if Android kills your app while the camera is open, the
  pending result is lost (no crash).
- Selection limits in the system picker are enforced by the OS where
  supported.

## Privacy statement

SnapGallery has no backend, no network permission use, no analytics, no
telemetry and no tracking. It never uploads, logs or transmits image data and
never copies media to permanent storage. Files created by camera capture or
export live in the app's cache directory and are removed by
`SnapGallery.clearCache()` (or when the OS clears the cache). The Android
plugin stores one boolean ("have we asked for media permission") in private
`SharedPreferences`. The iOS privacy manifest declares no tracking and no
collected data.

## Example app

```bash
cd example
flutter pub get
flutter run
```

The example consumes the package only through its public API (`path: ../`).
It demonstrates the custom picker, system picker, video picker, single and
multiple selection, album browsing, permission information, result details
(thumbnail, file name, dimensions, size, MIME type, count, picker mode) and
theme customization.

## Build and verification status

Nothing in this repository has been compiled or executed by its author yet.
Before relying on it, run:

```bash
flutter pub get
dart run pigeon --input pigeons/messages.dart   # regenerate the bindings
dart format .
flutter analyze
flutter test

cd example && flutter pub get && flutter analyze && flutter test
flutter build apk --debug                        # Android (JDK 17)
flutter build ios --simulator --no-codesign      # iOS (macOS + Xcode)
cd android && ./gradlew :snap_gallery:testDebugUnitTest
flutter test integration_test -d <deviceId>      # device integration tests
```

Also walk through [docs/MANUAL_TESTS.md](docs/MANUAL_TESTS.md) on real devices.
The scrolling / thumbnail benchmark on low-end devices has not been done.

## Development

- Platform API: `pigeons/messages.dart`. Regenerate with
  `tool/generate_pigeon.sh` (macOS / Linux) or `tool/generate_pigeon.ps1`
  (Windows). CI fails if the committed bindings are out of date.
- Layout: `lib/src/{models,config,platform,permissions,camera,thumbnails,gallery,ui}`,
  Kotlin in `android/src/main/kotlin/com/iamrama/snapgallery`, Swift in
  `ios/snap_gallery/Sources/snap_gallery`.

## Contributing

Issues and pull requests are welcome at
<https://github.com/iamrama/snap_gallery>. Please:

1. Keep the public API minimal and null-safe, and document every public symbol.
2. Keep platform logic out of the public Dart API.
3. Add tests for behaviour changes; never mark tests as passing unless they ran.
4. Run `dart format .`, `flutter analyze` and `flutter test` before opening a PR.
5. Do not add dependencies, network access, analytics or telemetry.

## License

Apache License 2.0. See [LICENSE](LICENSE).
