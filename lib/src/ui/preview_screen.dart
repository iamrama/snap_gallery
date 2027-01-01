import 'package:flutter/material.dart';

import '../gallery/selection_controller.dart';
import '../models/media_asset.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'asset_tile.dart' show formatDuration;
import 'gallery_style.dart';
import 'snap_gallery_thumbnail.dart';
import 'video_preview.dart';

/// Full-screen preview of the current selection with pinch zoom, previous /
/// next navigation, removal, reordering and confirmation.
///
/// Pops with `true` when the user confirms, `false`/null otherwise.
class PreviewScreen extends StatefulWidget {
  /// Creates the preview screen.
  const PreviewScreen({
    super.key,
    required this.selection,
    required this.loader,
    required this.style,
    required this.initialIndex,
    this.onEdit,
    this.resolvePlayable,
  });

  /// Opens the crop editor for a photo. When null the edit button is hidden.
  final Future<void> Function(MediaAsset asset)? onEdit;

  /// Finds a playable source for a video. When null videos only show their
  /// poster frame.
  final PlayableResolver? resolvePlayable;

  /// The selection being previewed (mutated by remove / reorder).
  final SelectionController selection;

  /// Thumbnail loader.
  final ThumbnailLoader loader;

  /// Resolved style.
  final GalleryStyle style;

  /// Page to show first.
  final int initialIndex;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final PageController _pages;
  late int _index;
  bool _zoomed = false;

  SelectionController get _sel => widget.selection;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, _sel.count == 0 ? 0 : _sel.count - 1);
    _pages = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i < 0 || i >= _sel.count) return;
    _pages.animateToPage(i,
        duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _removeCurrent() {
    if (_sel.isEmpty) return;
    final item = _sel.items[_index];
    _sel.remove(item);
    if (_sel.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _index = _index.clamp(0, _sel.count - 1);
      _zoomed = false;
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    final current = _sel.items[_index];
    _sel.reorder(oldIndex, newIndex);
    final moved = _sel.indexOf(current);
    setState(() => _index = moved);
    if (_pages.hasClients) _pages.jumpToPage(moved);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: style.isDark ? Brightness.dark : Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _sel,
            builder: (context, _) {
              final items = _sel.items;
              if (items.isEmpty) return const SizedBox.shrink();
              final safeIndex = _index.clamp(0, items.length - 1);
              return Column(
                children: [
                  _TopBar(
                    style: style,
                    title: '${safeIndex + 1} of ${items.length}',
                    onBack: () => Navigator.of(context).pop(false),
                    onRemove: _removeCurrent,
                    onEdit: widget.onEdit != null && !items[safeIndex].isVideo
                        ? () => widget.onEdit!(items[safeIndex])
                        : null,
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        PageView.builder(
                          controller: _pages,
                          physics: _zoomed
                              ? const NeverScrollableScrollPhysics()
                              : const PageScrollPhysics(),
                          itemCount: items.length,
                          onPageChanged: (i) => setState(() {
                            _index = i;
                            _zoomed = false;
                          }),
                          itemBuilder: (context, i) => _PreviewPage(
                            key: ValueKey('${items[i].id}|${_sel.displayPath(items[i])}'),
                            asset: items[i],
                            displayPath: _sel.displayPath(items[i]),
                            resolvePlayable: widget.resolvePlayable,
                            loader: widget.loader,
                            onZoomChanged: (z) {
                              if (z != _zoomed) setState(() => _zoomed = z);
                            },
                          ),
                        ),
                        if (safeIndex > 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _NavButton(
                              icon: Icons.chevron_left,
                              label: 'Previous',
                              onTap: () => _go(safeIndex - 1),
                            ),
                          ),
                        if (safeIndex < items.length - 1)
                          Align(
                            alignment: Alignment.centerRight,
                            child: _NavButton(
                              icon: Icons.chevron_right,
                              label: 'Next',
                              onTap: () => _go(safeIndex + 1),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    color: style.colors.surface,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 64,
                          child: ReorderableListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: items.length,
                            onReorderItem: (oldIndex, newIndex) =>
                                _reorder(oldIndex,
                                    newIndex > oldIndex ? newIndex + 1 : newIndex),
                            buildDefaultDragHandles: true,
                            proxyDecorator: (child, _, _) =>
                                Material(color: Colors.transparent, child: child),
                            itemBuilder: (context, i) {
                              final a = items[i];
                              final active = i == safeIndex;
                              return Padding(
                                key: ValueKey('strip-${a.id}-${a.filePath}'),
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => _go(i),
                                  child: Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: active
                                            ? style.colors.primary
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          SnapGalleryThumbnail(
                                            assetId: a.id,
                                            filePath: _sel.displayPath(a),
                                            loader: widget.loader,
                                            placeholderColor: style.colors.background,
                                          ),
                                          Positioned(
                                            left: 4,
                                            top: 4,
                                            child: CircleAvatar(
                                              radius: 9,
                                              backgroundColor: style.colors.primary,
                                              child: Text('${i + 1}',
                                                  style: const TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.w700)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('Press and hold a thumbnail to reorder',
                            style: style.caption),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: style.buttonColor,
                              foregroundColor: style.buttonTextColor,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                    style.theme.bottomAction.borderRadius),
                              ),
                            ),
                            onPressed: () => Navigator.of(context).pop(true),
                            child: Text('Use ${items.length} selected'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.style,
    required this.title,
    required this.onBack,
    required this.onRemove,
    this.onEdit,
  });

  final VoidCallback? onEdit;

  final GalleryStyle style;
  final String title;
  final VoidCallback onBack;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: style.theme.header.height,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(title,
                textAlign: TextAlign.center,
                style: style.title.copyWith(color: Colors.white)),
          ),
          if (onEdit != null)
            IconButton(
              tooltip: 'Crop and rotate',
              icon: const Icon(Icons.crop_rotate, color: Colors.white),
              onPressed: onEdit,
            ),
          IconButton(
            tooltip: 'Remove from selection',
            icon: Icon(Icons.delete_outline, color: style.colors.error),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: label,
          icon: Icon(icon, color: Colors.white),
          onPressed: onTap,
        ),
      ),
    );
  }
}

class _PreviewPage extends StatefulWidget {
  const _PreviewPage({
    super.key,
    required this.asset,
    required this.loader,
    required this.onZoomChanged,
    this.displayPath,
    this.resolvePlayable,
  });

  final String? displayPath;
  final PlayableResolver? resolvePlayable;
  final MediaAsset asset;
  final ThumbnailLoader loader;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<_PreviewPage> {
  final TransformationController _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  void _onTransform() {
    widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.02);
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransform);
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = widget.asset;
    final resolver = widget.resolvePlayable;
    if (asset.isVideo && resolver != null) {
      return VideoPreview(
        asset: asset,
        loader: widget.loader,
        resolver: resolver,
      );
    }
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size.longestSide * dpr).round().clamp(256, 2048);
    return GestureDetector(
      onDoubleTap: () => _transform.value = Matrix4.identity(),
      child: LayoutBuilder(
        builder: (context, constraints) => InteractiveViewer(
          transformationController: _transform,
          minScale: 1,
          maxScale: 5,
          child: SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                SnapGalleryThumbnail(
                  assetId: asset.id,
                  filePath: widget.displayPath ?? asset.filePath,
                  loader: widget.loader,
                  fit: BoxFit.contain,
                  pixelSize: px,
                  placeholderColor: Colors.black,
                ),
                if (asset.isVideo) ...[
                  const Center(
                    child: Icon(Icons.play_circle_outline,
                        size: 64, color: Colors.white70),
                  ),
                  Positioned(
                    bottom: 16,
                    right: 16,
                    child: Text(formatDuration(asset.duration),
                        style: const TextStyle(color: Colors.white70)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
