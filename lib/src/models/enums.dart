/// Which picker implementation is used.
enum PickerMode {
  /// Fully Flutter-rendered gallery backed by native media-library access
  /// (MediaStore on Android, PhotoKit on iOS).
  custom,

  /// The platform system picker: Android Photo Picker and iOS
  /// `PHPickerViewController`. Requires no broad media permission.
  system,
}

/// Which kinds of media a picker or query should include.
enum PickerMediaType {
  /// Photos only.
  images,

  /// Videos only.
  videos,

  /// Photos and videos.
  imagesAndVideos,
}

/// The kind of a single media item.
enum MediaType {
  /// A still image.
  image,

  /// A video clip.
  video,
}

/// Sort order of media queries. Sorting is by the date the item was added to
/// the library.
enum SortOrder {
  /// Most recent first (default).
  newestFirst,

  /// Oldest first.
  oldestFirst,
}

/// Which camera the custom gallery opens from its camera tile.
enum CameraMode {
  /// The platform camera app / UI (default; no extra permissions in the
  /// plugin itself).
  system,

  /// SnapGallery's own Flutter camera screen (preview, flash, zoom, front /
  /// rear switch, photo and video). Uses the `camera` package.
  custom,
}
