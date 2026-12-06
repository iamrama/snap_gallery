import 'package:flutter/foundation.dart';

import '../models/enums.dart';
import '../models/snap_gallery_filter.dart';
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
    );
  }
}
