import 'package:flutter/material.dart';

import '../models/media_album.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'gallery_style.dart';
import 'snap_gallery_thumbnail.dart';

/// Shows the album selector as a bottom sheet and returns the chosen album.
/// Resolves with [MediaAlbum.recentId]-based album for "Recent".
Future<MediaAlbum?> showAlbumSheet(
  BuildContext context, {
  required List<MediaAlbum> albums,
  required MediaAlbum? current,
  required GalleryStyle style,
  required ThumbnailLoader loader,
}) {
  return showModalBottomSheet<MediaAlbum>(
    context: context,
    isScrollControlled: true,
    backgroundColor: style.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: style.colors.secondary.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text('Albums', style: style.title.copyWith(color: style.colors.text)),
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: albums.length,
              itemBuilder: (context, i) {
                final album = albums[i];
                final selected =
                    (current == null && album.isRecent) || current == album;
                return ListTile(
                  onTap: () => Navigator.of(context).pop(album),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: album.coverAssetId == null
                          ? ColoredBox(
                              color: style.colors.background,
                              child: Icon(Icons.photo_library_outlined,
                                  color: style.colors.secondary),
                            )
                          : SnapGalleryThumbnail(
                              assetId: album.coverAssetId!,
                              loader: loader,
                              placeholderColor: style.colors.background,
                            ),
                    ),
                  ),
                  title: Text(album.name,
                      style: style.body.copyWith(fontWeight: FontWeight.w600)),
                  subtitle: Text('${album.assetCount}', style: style.caption),
                  trailing: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? style.colors.primary : style.colors.secondary,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
