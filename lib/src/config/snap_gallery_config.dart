import 'package:flutter/foundation.dart';

import '../models/enums.dart';
import '../models/snap_gallery_filter.dart';
import 'media_processing_options.dart';
import 'snap_gallery_limits.dart';
import 'snap_gallery_theme.dart';

/// How selected media is delivered.
@immutable
class ExportOptions {
  /// Creates export options.
  const ExportOptions({this.copyToCache = false});

  /// Copy every selected item into the app cache directory and report its
  /// file path. Files are temporary; the plugin never writes to permanent
  /// storage. Defaults to false (content URIs only), except on iOS system
  /// picker where the OS only provides temporary copies anyway.
  final bool copyToCache;
}

/// Immutable configuration shared by the custom and system pickers.
@immutable
class SnapGalleryConfig {
  /// Creates a configuration.
  const SnapGalleryConfig({
    this.mode = PickerMode.custom,
    this.allowMultiple = true,
    this.maxSelection = 10,
    this.filter = const SnapGalleryFilter(),
    this.showAlbums = true,
    this.showCamera = true,
    this.showPreview = true,
    this.showSearch = false,
    this.gridColumns = 3,
    this.theme = const SnapGalleryTheme(),
    this.exportOptions = const ExportOptions(),
    this.limits = SnapGalleryLimits.none,
    this.processing,
    this.hapticFeedback = true,
    this.enableDragSelect = true,
    this.showSortMenu = true,
    this.showSmartAlbums = false,
    this.groupByDate = false,
    this.enableEditing = false,
    this.cameraMode = CameraMode.system,
    this.enableVideoPlayback = true,
  })  : assert(maxSelection >= 1, 'maxSelection must be at least 1'),
        assert(gridColumns >= 2 && gridColumns <= 6,
            'gridColumns must be between 2 and 6');

  /// Custom (Flutter UI) or system picker.
  final PickerMode mode;

  /// Allow more than one item. When false, [maxSelection] is ignored.
  final bool allowMultiple;

  /// Maximum number of selectable items.
  final int maxSelection;

  /// Media type, sort order, page size and initial album.
  final SnapGalleryFilter filter;

  /// Show the album selector (custom mode).
  final bool showAlbums;

  /// Show the camera tile (custom mode).
  final bool showCamera;

  /// Allow full-screen preview (custom mode).
  final bool showPreview;

  /// Show file-name search (custom mode).
  final bool showSearch;

  /// Grid columns on phones; wider screens add columns automatically.
  final int gridColumns;

  /// Visual theme (custom mode).
  final SnapGalleryTheme theme;

  /// Result export options.
  final ExportOptions exportOptions;

  /// Optional size / duration / per-type restrictions.
  final SnapGalleryLimits limits;

  /// Resize and re-encode photos before returning them. Null (default)
  /// returns photos untouched.
  final MediaProcessingOptions? processing;

  /// Light vibration when selecting (custom mode).
  final bool hapticFeedback;

  /// Swipe horizontally across the grid to select or deselect many items
  /// (custom mode, multiple selection only).
  final bool enableDragSelect;

  /// Show the sort / group menu in the header (custom mode).
  final bool showSortMenu;

  /// Add "All photos" and "All videos" entries to the album selector when
  /// both media types are shown (custom mode).
  final bool showSmartAlbums;

  /// Start with the grid grouped by day, with sticky date headers.
  final bool groupByDate;

  /// Show a crop and rotate editor for photos in the preview (custom mode).
  final bool enableEditing;

  /// Camera used by the camera tile (custom mode).
  final CameraMode cameraMode;

  /// Play videos inside the preview (custom mode).
  final bool enableVideoPlayback;

  /// The effective selection limit.
  int get effectiveMax => allowMultiple ? maxSelection : 1;

  /// Returns a copy with the given fields replaced.
  SnapGalleryConfig copyWith({
    PickerMode? mode,
    bool? allowMultiple,
    int? maxSelection,
    SnapGalleryFilter? filter,
    bool? showAlbums,
    bool? showCamera,
    bool? showPreview,
    bool? showSearch,
    int? gridColumns,
    SnapGalleryTheme? theme,
    ExportOptions? exportOptions,
    SnapGalleryLimits? limits,
    MediaProcessingOptions? processing,
    bool clearProcessing = false,
    bool? hapticFeedback,
    bool? enableDragSelect,
    bool? showSortMenu,
    bool? showSmartAlbums,
    bool? groupByDate,
    bool? enableEditing,
    CameraMode? cameraMode,
    bool? enableVideoPlayback,
  }) {
    return SnapGalleryConfig(
      mode: mode ?? this.mode,
      allowMultiple: allowMultiple ?? this.allowMultiple,
      maxSelection: maxSelection ?? this.maxSelection,
      filter: filter ?? this.filter,
      showAlbums: showAlbums ?? this.showAlbums,
      showCamera: showCamera ?? this.showCamera,
      showPreview: showPreview ?? this.showPreview,
      showSearch: showSearch ?? this.showSearch,
      gridColumns: gridColumns ?? this.gridColumns,
      theme: theme ?? this.theme,
      exportOptions: exportOptions ?? this.exportOptions,
      limits: limits ?? this.limits,
      processing: clearProcessing ? null : (processing ?? this.processing),
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      enableDragSelect: enableDragSelect ?? this.enableDragSelect,
      showSortMenu: showSortMenu ?? this.showSortMenu,
      showSmartAlbums: showSmartAlbums ?? this.showSmartAlbums,
      groupByDate: groupByDate ?? this.groupByDate,
      enableEditing: enableEditing ?? this.enableEditing,
      cameraMode: cameraMode ?? this.cameraMode,
      enableVideoPlayback: enableVideoPlayback ?? this.enableVideoPlayback,
    );
  }
}
