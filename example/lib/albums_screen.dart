import 'package:flutter/material.dart';
import 'package:snap_gallery/snap_gallery.dart';

/// Album browsing with the data API: getAlbums() and paginated getAssets().
class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});

  @override
  State<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends State<AlbumsScreen> {
  late Future<List<MediaAlbum>> _albums = SnapGallery.getAlbums();

  void _reload() => setState(() => _albums = SnapGallery.getAlbums());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Album browsing')),
      body: FutureBuilder<List<MediaAlbum>>(
        future: _albums,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final e = snapshot.error;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(e is SnapGalleryException ? e.message : '$e', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _reload, child: const Text('Try again')),
                    TextButton(onPressed: SnapGallery.openAppSettings, child: const Text('Open settings')),
                  ],
                ),
              ),
            );
          }
          final albums = snapshot.data!;
          if (albums.isEmpty) return const Center(child: Text('No albums'));
          return ListView.builder(
            itemCount: albums.length,
            itemBuilder: (context, i) {
              final a = albums[i];
              return ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: a.coverAssetId == null
                        ? const Icon(Icons.photo_library_outlined)
                        : SnapGalleryThumbnail(assetId: a.coverAssetId!),
                  ),
                ),
                title: Text(a.name),
                subtitle: Text('${a.assetCount} items'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => AlbumAssetsScreen(album: a),
                )),
              );
            },
          );
        },
      ),
    );
  }
}

class AlbumAssetsScreen extends StatefulWidget {
  const AlbumAssetsScreen({super.key, required this.album});

  final MediaAlbum album;

  @override
  State<AlbumAssetsScreen> createState() => _AlbumAssetsScreenState();
}

class _AlbumAssetsScreenState extends State<AlbumAssetsScreen> {
  final List<MediaAsset> _assets = [];
  String? _cursor;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await SnapGallery.getAssets(
        filter: SnapGalleryFilter(
          albumId: widget.album.isRecent ? null : widget.album.id,
          pageSize: 60,
        ),
        cursor: _cursor,
      );
      if (!mounted) return;
      setState(() {
        _assets.addAll(page.items);
        _cursor = page.nextCursor;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } on SnapGalleryException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.album.name} (${widget.album.assetCount})')),
      body: _error != null
          ? Center(child: Text('$_error'))
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 800) _loadMore();
                return false;
              },
              child: GridView.builder(
                padding: const EdgeInsets.all(2),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                ),
                itemCount: _assets.length,
                itemBuilder: (context, i) => SnapGalleryThumbnail(assetId: _assets[i].id),
              ),
            ),
    );
  }
}
