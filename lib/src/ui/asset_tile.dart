import 'package:flutter/material.dart';

import '../models/media_asset.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'gallery_style.dart';
import 'selection_badge.dart';
import 'snap_gallery_thumbnail.dart';

/// Formats [d] as `m:ss`, or `h:mm:ss` for an hour or more.
String formatDuration(Duration d) {
  final total = d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// One cell of the gallery grid.
class AssetTile extends StatelessWidget {
  /// Creates a tile.
  const AssetTile({
    super.key,
    required this.asset,
    required this.selectionIndex,
    required this.dimmed,
    required this.style,
    required this.loader,
    required this.onTap,
    this.onLongPress,
  });

  /// The asset shown.
  final MediaAsset asset;

  /// Selection order, or -1 if not selected.
  final int selectionIndex;

  /// Whether the tile should be dimmed (selection limit reached).
  final bool dimmed;

  /// Resolved style.
  final GalleryStyle style;

  /// Thumbnail loader.
  final ThumbnailLoader loader;

  /// Tap handler (toggle selection).
  final VoidCallback onTap;

  /// Long-press handler (preview).
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final selected = selectionIndex >= 0;
    return Semantics(
      button: true,
      selected: selected,
      label: asset.isVideo ? 'Video' : 'Photo',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(style.theme.tileRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              SnapGalleryThumbnail(
                assetId: asset.id,
                filePath: asset.filePath,
                loader: loader,
                placeholderColor: style.colors.surface,
              ),
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.colors.primary.withValues(alpha: 0.18),
                    border: Border.all(color: style.colors.primary, width: 2.5),
                  ),
                )
              else if (dimmed)
                ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
              if (asset.isVideo)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_arrow,
                              size: 12, color: Colors.white),
                          const SizedBox(width: 2),
                          Text(
                            formatDuration(asset.duration),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: SelectionBadge(index: selectionIndex, style: style),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
