import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../camera/camera_service.dart';
import '../config/snap_gallery_config.dart';
import '../gallery/gallery_controller.dart';
import '../gallery/selection_controller.dart';
import '../models/enums.dart';
import '../models/media_asset.dart';
import '../models/media_permission_status.dart';
import '../models/snap_gallery_exception.dart';
import '../models/snap_gallery_result.dart';
import '../platform/snap_gallery_platform.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'album_sheet.dart';
import 'asset_tile.dart';
import 'camera_screen.dart';
import 'crop_screen.dart';
import 'gallery_style.dart';
import 'preview_screen.dart';
import 'snap_gallery_thumbnail.dart';
import 'state_views.dart';

/// The custom, Flutter-rendered gallery. Pops with a [SnapGalleryResult] when
/// the user confirms and with `null` when the user closes it.
class SnapGalleryScreen extends StatefulWidget {
  /// Creates the gallery screen.
  const SnapGalleryScreen({
    super.key,
    required this.config,
    required this.platform,
  });

  /// Configuration.
  final SnapGalleryConfig config;

  /// Platform used for all native access.
  final SnapGalleryPlatform platform;

  @override
  State<SnapGalleryScreen> createState() => _SnapGalleryScreenState();
}

class _SnapGalleryScreenState extends State<SnapGalleryScreen>
    with WidgetsBindingObserver {
  late final ThumbnailLoader _loader;
  late final GalleryController _controller;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchText = TextEditingController();
  bool _searching = false;
  bool _busy = false;
  bool? _dragSelecting;
  bool _dragWarned = false;
  final Set<String> _dragVisited = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loader = ThumbnailLoader(platform: widget.platform);
    _controller = GalleryController(
      platform: widget.platform,
      config: widget.config,
      thumbnails: _loader,
    );
    unawaited(_controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from Settings (permission change) or the limited-access
    // picker: re-evaluate the permission.
    if (state == AppLifecycleState.resumed &&
        _controller.status == GalleryStatus.permissionRequired) {
      unawaited(_controller.retryPermission());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _searchText.dispose();
    _controller.dispose();
    _loader.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ actions

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _haptic({bool warning = false}) {
    if (!widget.config.hapticFeedback) return;
    if (warning) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _explain(SelectionChange change) {
    if (change == SelectionChange.limitReached) {
      _haptic(warning: true);
      _snack('You can select up to ${widget.config.effectiveMax} items.');
    } else if (change == SelectionChange.rejected) {
      _haptic(warning: true);
      _snack(_controller.selection.lastViolation?.message ??
          'This item cannot be selected.');
    }
  }

  void _onTapAsset(MediaAsset asset) {
    final change = _controller.selection.toggle(asset);
    if (change == SelectionChange.limitReached ||
        change == SelectionChange.rejected) {
      _explain(change);
    } else {
      _haptic();
    }
  }

  // ------------------------------------------------------- drag select

  MediaAsset? _assetAt(Offset global) {
    final result = HitTestResult();
    WidgetsBinding.instance
        .hitTestInView(result, global, View.of(context).viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderMetaData) {
        final tag = target.metaData;
        if (tag is _TileTag) return tag.asset;
      }
    }
    return null;
  }

  void _dragApply(MediaAsset asset) {
    if (!_dragVisited.add(asset.id)) return;
    final sel = _controller.selection;
    if (_dragSelecting == true) {
      final change = sel.select(asset);
      if (change == SelectionChange.added) {
        _haptic();
      } else if (!_dragWarned) {
        _dragWarned = true;
        _explain(change);
      }
    } else if (sel.contains(asset)) {
      sel.remove(asset);
      _haptic();
    }
  }

  void _dragStart(DragStartDetails d) {
    final asset = _assetAt(d.globalPosition);
    _dragVisited.clear();
    _dragWarned = false;
    if (asset == null) {
      _dragSelecting = null;
      return;
    }
    _dragSelecting = !_controller.selection.contains(asset);
    _dragApply(asset);
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (_dragSelecting == null) return;
    final asset = _assetAt(d.globalPosition);
    if (asset != null) _dragApply(asset);
  }

  void _dragEnd() {
    _dragSelecting = null;
    _dragVisited.clear();
  }

  Widget _withDragSelect(Widget child) {
    if (!widget.config.enableDragSelect || !widget.config.allowMultiple) {
      return child;
    }
    return RawGestureDetector(
      gestures: <Type, GestureRecognizerFactory>{
        HorizontalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
          HorizontalDragGestureRecognizer.new,
          (r) {
            r
              ..onStart = _dragStart
              ..onUpdate = _dragUpdate
              ..onEnd = (_) {
                _dragEnd();
              }
              ..onCancel = _dragEnd;
          },
        ),
      },
      child: child,
    );
  }

  Future<void> _openPreview(int selectionIndex) async {
    final style = _style(context);
    final confirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PreviewScreen(
          selection: _controller.selection,
          loader: _loader,
          style: style,
          initialIndex: selectionIndex,
          onEdit: widget.config.enableEditing ? _editAsset : null,
          resolvePlayable: widget.config.enableVideoPlayback
              ? _controller.resolvePlayable
              : null,
        ),
      ),
    );
    if (confirmed == true && mounted) await _finish();
  }

  Future<void> _editAsset(MediaAsset asset) async {
    final style = _style(context);
    String? path;
    try {
      path = await _controller.pathForEditing(asset);
    } on SnapGalleryException catch (e) {
      if (mounted) _snack(e.message);
      return;
    }
    if (!mounted) return;
    if (path == null) {
      _snack('This photo cannot be edited.');
      return;
    }
    final editPath = path;
    final result = await Navigator.of(context).push<CropResult>(
      MaterialPageRoute<CropResult>(
        fullscreenDialog: true,
        builder: (_) => CropScreen(path: editPath, style: style),
      ),
    );
    if (result == null) return;
    _controller.applyEdit(
      asset,
      EditedMedia(
        path: result.path,
        width: result.width,
        height: result.height,
        sizeBytes: result.sizeBytes,
      ),
    );
  }

  Future<void> _onLongPressAsset(MediaAsset asset) async {
    if (!widget.config.showPreview) return;
    if (!_controller.selection.contains(asset)) {
      final change = _controller.selection.select(asset);
      if (change != SelectionChange.added) {
        _explain(change);
        return;
      }
    }
    await _openPreview(_controller.selection.indexOf(asset));
  }

  Future<void> _onCustomCamera() async {
    if (_controller.selection.isFull) {
      _snack('You can select up to ${widget.config.effectiveMax} items.');
      return;
    }
    final type = widget.config.filter.mediaType;
    final capture = await Navigator.of(context).push<CameraCapture>(
      MaterialPageRoute<CameraCapture>(
        fullscreenDialog: true,
        builder: (_) => CameraScreen(
          allowPhoto: type != PickerMediaType.videos,
          allowVideo: type != PickerMediaType.images,
          style: _style(context),
          onOpenSettings: widget.platform.openAppSettings,
        ),
      ),
    );
    if (capture == null || !mounted) return;
    final change = _controller.addCaptured(pickedMediaFromCapture(capture));
    _explain(change);
  }

  Future<void> _onCamera() async {
    if (widget.config.cameraMode == CameraMode.custom) {
      await _onCustomCamera();
      return;
    }
    var video = widget.config.filter.mediaType == PickerMediaType.videos;
    if (widget.config.filter.mediaType == PickerMediaType.imagesAndVideos) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: _style(context).colors.surface,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Take photo'),
                onTap: () => Navigator.of(context).pop(false),
              ),
              ListTile(
                leading: const Icon(Icons.videocam),
                title: const Text('Record video'),
                onTap: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      video = choice;
    }
    if (_controller.selection.isFull) {
      _snack('You can select up to ${widget.config.effectiveMax} items.');
      return;
    }
    try {
      final before = _controller.selection.count;
      await _controller.capture(video: video);
      if (_controller.selection.count == before && mounted) {
        final v = _controller.selection.lastViolation;
        if (v != null) _snack(v.message);
      }
    } on SnapGalleryException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  Future<void> _onAlbums() async {
    final album = await showAlbumSheet(
      context,
      albums: _controller.albums,
      current: _controller.album,
      style: _style(context),
      loader: _loader,
    );
    if (album != null) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await _controller.selectAlbum(album);
    }
  }

  Future<void> _finish() async {
    if (_busy || _controller.selection.isEmpty) return;
    setState(() => _busy = true);
    try {
      final SnapGalleryResult result = await _controller.buildResult();
      if (mounted) Navigator.of(context).pop(result);
    } on SnapGalleryException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _snack(e.message);
      }
    }
  }

  GalleryStyle _style(BuildContext context) => GalleryStyle(
        widget.config.theme,
        MediaQuery.platformBrightnessOf(context),
      );

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    final overlay = style.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        backgroundColor: style.colors.background,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[_controller, _controller.selection]),
            builder: (context, _) => Stack(
              children: [
                Column(
                  children: [
                    _buildHeader(style),
                    if (_controller.isLimited) _buildLimitedBanner(style),
                    Expanded(child: _buildBody(style)),
                    _buildBottom(style),
                  ],
                ),
                if (_busy)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black54,
                      child: Center(
                        child: CircularProgressIndicator(color: style.colors.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(GalleryStyle style) {
    final sel = _controller.selection;
    final fg = style.headerForeground;
    final canNext = !sel.isEmpty && !_busy;
    final title = _controller.album?.name ?? 'Recent';
    return Container(
      height: style.theme.header.height,
      color: style.headerBackground,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close',
            icon: Icon(Icons.close, color: fg),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: _searching
                ? TextField(
                    controller: _searchText,
                    autofocus: true,
                    style: style.body,
                    cursorColor: style.colors.primary,
                    decoration: InputDecoration(
                      hintText: 'Search by file name',
                      hintStyle: style.caption.copyWith(fontSize: 15),
                      border: InputBorder.none,
                    ),
                    onChanged: _controller.setSearch,
                  )
                : Center(
                    child: widget.config.showAlbums
                        ? InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _controller.albums.isEmpty ? null : _onAlbums,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(title,
                                        overflow: TextOverflow.ellipsis,
                                        style: style.title),
                                  ),
                                  Icon(Icons.keyboard_arrow_down, color: fg),
                                ],
                              ),
                            ),
                          )
                        : Text(title, style: style.title),
                  ),
          ),
          if (widget.config.showSortMenu) _buildSortMenu(style),
          if (widget.config.showSearch)
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search',
              icon: Icon(_searching ? Icons.search_off : Icons.search, color: fg),
              onPressed: () {
                setState(() => _searching = !_searching);
                if (!_searching) {
                  _searchText.clear();
                  _controller.setSearch('');
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: canNext ? _finish : null,
              child: Text(
                sel.isEmpty || !widget.config.allowMultiple
                    ? style.theme.bottomAction.label
                    : '${style.theme.bottomAction.label} (${sel.count})',
                style: TextStyle(
                  color: canNext ? style.colors.primary : style.colors.secondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  fontFamily: style.theme.typography.fontFamily,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSortMenu(GalleryStyle style) {
    final c = _controller;
    return PopupMenuButton<_SortAction>(
      tooltip: 'Sort and group',
      icon: Icon(Icons.sort, color: style.headerForeground),
      color: style.colors.surface,
      onSelected: (action) {
        switch (action) {
          case _SortAction.newest:
            if (_scroll.hasClients) _scroll.jumpTo(0);
            unawaited(c.setSort(SortOrder.newestFirst));
          case _SortAction.oldest:
            if (_scroll.hasClients) _scroll.jumpTo(0);
            unawaited(c.setSort(SortOrder.oldestFirst));
          case _SortAction.group:
            c.setGroupByDate(!c.groupByDate);
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<_SortAction>>[
        CheckedPopupMenuItem<_SortAction>(
          value: _SortAction.newest,
          checked: c.sort == SortOrder.newestFirst,
          child: Text('Newest first', style: style.body),
        ),
        CheckedPopupMenuItem<_SortAction>(
          value: _SortAction.oldest,
          checked: c.sort == SortOrder.oldestFirst,
          child: Text('Oldest first', style: style.body),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem<_SortAction>(
          value: _SortAction.group,
          checked: c.groupByDate,
          child: Text('Group by day', style: style.body),
        ),
      ],
    );
  }

  Widget _buildLimitedBanner(GalleryStyle style) {
    return Material(
      color: style.colors.accent.withValues(alpha: 0.14),
      child: InkWell(
        onTap: _controller.manageLimitedAccess,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: style.colors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'You have given access to selected photos only.',
                  style: style.caption.copyWith(color: style.colors.text),
                ),
              ),
              Text('Manage',
                  style: style.caption.copyWith(
                      color: style.colors.accent, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(GalleryStyle style) {
    switch (_controller.status) {
      case GalleryStatus.initializing:
      case GalleryStatus.loading:
        return Center(
            child: CircularProgressIndicator(color: style.colors.primary));
      case GalleryStatus.permissionRequired:
        final p = _controller.permission;
        final canOpenSettings = p != MediaPermissionStatus.restricted &&
            p != MediaPermissionStatus.unavailable;
        return StateView(
          style: style,
          icon: Icons.lock_outline,
          title: permissionTitle(p),
          message: permissionMessage(p),
          actions: [
            if (canOpenSettings)
              stateButton(style, 'Open Settings', _controller.openSettings),
            if (p.canRequest || p == MediaPermissionStatus.denied)
              stateButton(style, 'Try again', _controller.retryPermission,
                  filled: false),
          ],
        );
      case GalleryStatus.error:
        final e = _controller.error;
        return StateView(
          style: style,
          icon: Icons.error_outline,
          title: 'Something went wrong',
          message: e is SnapGalleryException ? e.message : '$e',
          actions: [stateButton(style, 'Retry', _controller.refresh)],
        );
      case GalleryStatus.empty:
        return StateView(
          style: style,
          icon: Icons.photo_library_outlined,
          title: _controller.searchQuery.isEmpty ? 'No photos yet' : 'No results',
          message: _controller.searchQuery.isEmpty
              ? 'Nothing to show in this album.'
              : 'No file name matches "${_controller.searchQuery}".',
          actions: [
            if (widget.config.showCamera && _controller.searchQuery.isEmpty)
              stateButton(style, 'Open camera', _onCamera),
          ],
        );
      case GalleryStatus.ready:
        return _buildGrid(style);
    }
  }

  int _columnsFor(double width) {
    final base = widget.config.gridColumns;
    if (width < 600) return base;
    final byWidth = (width / 150).floor();
    return byWidth > base ? byWidth.clamp(base, 8) : base;
  }

  Widget _buildTile(MediaAsset asset, GalleryStyle style) {
    final c = _controller;
    final index = c.selection.indexOf(asset);
    return MetaData(
      key: ValueKey(asset.id),
      metaData: _TileTag(asset),
      behavior: HitTestBehavior.translucent,
      child: AssetTile(
        asset: asset,
        selectionIndex: index,
        dimmed: index < 0 && c.selection.isFull,
        style: style,
        loader: _loader,
        onTap: () => _onTapAsset(asset),
        onLongPress:
            widget.config.showPreview ? () => _onLongPressAsset(asset) : null,
      ),
    );
  }

  Widget _buildGrid(GalleryStyle style) {
    final c = _controller;
    final camera = widget.config.showCamera;
    final spacing = style.theme.tileSpacing;
    return LayoutBuilder(builder: (context, constraints) {
      final columns = _columnsFor(constraints.maxWidth);
      final delegate = SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
      );
      final Widget scrollView;
      if (c.groupByDate) {
        final groups = c.assetGroups;
        scrollView = CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverPadding(padding: EdgeInsets.only(top: spacing)),
            for (var g = 0; g < groups.length; g++)
              SliverMainAxisGroup(
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _DayHeaderDelegate(
                      label: groups[g].label,
                      style: style,
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(spacing, 0, spacing, spacing),
                    sliver: SliverGrid(
                      gridDelegate: delegate,
                      delegate: SliverChildBuilderDelegate(
                        (context, i) {
                          final first = camera && g == 0;
                          if (first && i == 0) {
                            return _CameraTile(style: style, onTap: _onCamera);
                          }
                          return _buildTile(
                              groups[g].assets[first ? i - 1 : i], style);
                        },
                        childCount:
                            groups[g].assets.length + (camera && g == 0 ? 1 : 0),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );
      } else {
        final extra = camera ? 1 : 0;
        scrollView = GridView.builder(
          controller: _scroll,
          padding: EdgeInsets.all(spacing),
          gridDelegate: delegate,
          itemCount: c.assetCount + extra,
          itemBuilder: (context, i) {
            if (camera && i == 0) {
              return _CameraTile(style: style, onTap: _onCamera);
            }
            return _buildTile(c.assetAt(i - extra), style);
          },
        );
      }
      return NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 900) unawaited(c.loadMore());
          return false;
        },
        child: _withDragSelect(scrollView),
      );
    });
  }

  Widget _buildBottom(GalleryStyle style) {
    final sel = _controller.selection;
    final showStrip = sel.count > 0 && widget.config.allowMultiple;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.bottomCenter,
      child: sel.isEmpty
          ? const SizedBox(width: double.infinity)
          : Container(
              color: style.barBackground,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showStrip)
                    SizedBox(
                      height: 64,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: sel.count,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final a = sel.items[i];
                          return _StripItem(
                            asset: a,
                            displayPath: sel.displayPath(a),
                            index: i,
                            style: style,
                            loader: _loader,
                            onTap: widget.config.showPreview
                                ? () => _openPreview(i)
                                : null,
                            onRemove: () => sel.remove(a),
                          );
                        },
                      ),
                    ),
                  if (showStrip) const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.config.allowMultiple
                              ? '${sel.count} of ${widget.config.effectiveMax} selected'
                              : '1 selected',
                          style: style.body,
                        ),
                      ),
                      SizedBox(
                        height: 46,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: style.buttonColor,
                            foregroundColor: style.buttonTextColor,
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  style.theme.bottomAction.borderRadius),
                            ),
                          ),
                          onPressed: _busy ? null : _finish,
                          child: Text(style.theme.bottomAction.label),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _CameraTile extends StatelessWidget {
  const _CameraTile({required this.style, required this.onTap});

  final GalleryStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Open camera',
      child: GestureDetector(
        onTap: onTap,
        child: ColoredBox(
          color: style.colors.surface,
          child: Center(
            child: Icon(Icons.photo_camera_outlined,
                size: 34, color: style.colors.text),
          ),
        ),
      ),
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({
    required this.asset,
    required this.index,
    required this.style,
    required this.loader,
    required this.onRemove,
    this.displayPath,
    this.onTap,
  });

  final String? displayPath;
  final MediaAsset asset;
  final int index;
  final GalleryStyle style;
  final ThumbnailLoader loader;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 64,
        height: 64,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SnapGalleryThumbnail(
                  assetId: asset.id,
                  filePath: displayPath ?? asset.filePath,
                  loader: loader,
                  placeholderColor: style.colors.background,
                ),
              ),
            ),
            Positioned(
              top: -6,
              right: -6,
              child: GestureDetector(
                onTap: onRemove,
                child: Semantics(
                  button: true,
                  label: 'Remove from selection',
                  child: const CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.black87,
                    child: Icon(Icons.close, size: 12, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SortAction { newest, oldest, group }

/// Marks a tile for drag-select hit testing.
class _TileTag {
  const _TileTag(this.asset);
  final MediaAsset asset;
}

class _DayHeaderDelegate extends SliverPersistentHeaderDelegate {
  _DayHeaderDelegate({required this.label, required this.style});

  final String label;
  final GalleryStyle style;

  @override
  double get minExtent => 36;

  @override
  double get maxExtent => 36;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: style.colors.background.withValues(alpha: 0.94),
      child: Text(label,
          style: style.caption.copyWith(
              color: style.colors.text, fontWeight: FontWeight.w700)),
    );
  }

  @override
  bool shouldRebuild(_DayHeaderDelegate old) =>
      old.label != label || old.style.theme != style.theme;
}
