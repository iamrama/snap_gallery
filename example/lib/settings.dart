import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

/// Which demo is being opened.
enum DemoPreset { customImages, system, videos, single, multiple }

/// Mutable demo options. Converted into an immutable [SnapGalleryConfig]
/// for every call, which is how an app would normally use the SDK.
class ExampleSettings extends ChangeNotifier {
  PickerMode mode = PickerMode.custom;
  PickerMediaType mediaType = PickerMediaType.images;
  bool allowMultiple = true;
  int maxSelection = 10;
  bool showCamera = true;
  bool showAlbums = true;
  bool showPreview = true;
  bool showSearch = false;
  int gridColumns = 3;
  bool copyToCache = true;

  // Added in 0.2.0
  bool limitFileSize = false;
  bool limitVideoLength = false;
  int maxFileSizeMb = 5;
  int maxVideoSeconds = 30;
  bool compress = false;
  int maxSide = 1280;
  int quality = 80;
  bool smartAlbums = true;
  bool groupByDate = false;
  bool enableEditing = true;
  bool customCamera = true;
  bool dragSelect = true;
  bool haptics = true;

  SnapGalleryThemeMode themeMode = SnapGalleryThemeMode.dark;
  Color primary = const Color(0xFF3B82F6);
  SelectionIndicatorShape indicatorShape = SelectionIndicatorShape.circle;
  bool showNumbers = true;

  SnapGalleryResult? lastResult;

  void applyPreset(DemoPreset preset) {
    switch (preset) {
      case DemoPreset.customImages:
        mode = PickerMode.custom;
        mediaType = PickerMediaType.images;
        allowMultiple = true;
      case DemoPreset.system:
        mode = PickerMode.system;
        mediaType = PickerMediaType.imagesAndVideos;
        allowMultiple = true;
      case DemoPreset.videos:
        mode = PickerMode.custom;
        mediaType = PickerMediaType.videos;
        allowMultiple = true;
      case DemoPreset.single:
        mode = PickerMode.custom;
        mediaType = PickerMediaType.images;
        allowMultiple = false;
      case DemoPreset.multiple:
        mode = PickerMode.custom;
        mediaType = PickerMediaType.images;
        allowMultiple = true;
        maxSelection = maxSelection < 2 ? 10 : maxSelection;
    }
    notifyListeners();
  }

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  SnapGalleryTheme get theme {
    final base = themeMode == SnapGalleryThemeMode.light
        ? SnapGalleryColors.light
        : SnapGalleryColors.dark;
    return SnapGalleryTheme(
      mode: themeMode,
      colors: base.copyWith(primary: primary),
      selectionIndicator: SelectionIndicatorStyle(
        shape: indicatorShape,
        showNumber: showNumbers,
      ),
    );
  }

  SnapGalleryConfig toConfig() => SnapGalleryConfig(
        mode: mode,
        allowMultiple: allowMultiple,
        maxSelection: maxSelection,
        filter: SnapGalleryFilter(mediaType: mediaType),
        showCamera: showCamera,
        showAlbums: showAlbums,
        showPreview: showPreview,
        showSearch: showSearch,
        gridColumns: gridColumns,
        theme: theme,
        exportOptions: ExportOptions(copyToCache: copyToCache),
        limits: SnapGalleryLimits(
          maxFileSizeBytes: limitFileSize ? maxFileSizeMb * 1024 * 1024 : null,
          maxVideoDuration:
              limitVideoLength ? Duration(seconds: maxVideoSeconds) : null,
        ),
        processing: compress
            ? MediaProcessingOptions(
                maxWidth: maxSide,
                maxHeight: maxSide,
                quality: quality,
              )
            : null,
        showSmartAlbums: smartAlbums,
        groupByDate: groupByDate,
        enableEditing: enableEditing,
        cameraMode: customCamera ? CameraMode.custom : CameraMode.system,
        enableDragSelect: dragSelect,
        hapticFeedback: haptics,
      );

  /// Calls the public API that matches the configured media type.
  Future<SnapGalleryResult?> pick(BuildContext context) {
    final config = toConfig();
    switch (mediaType) {
      case PickerMediaType.images:
        return SnapGallery.pickImages(context, config: config);
      case PickerMediaType.videos:
        return SnapGallery.pickVideos(context, config: config);
      case PickerMediaType.imagesAndVideos:
        return SnapGallery.pickMedia(context, config: config);
    }
  }
}
