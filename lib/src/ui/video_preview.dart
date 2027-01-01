import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../gallery/playable_source.dart';
import '../models/media_asset.dart';
import '../thumbnails/thumbnail_loader.dart';
import 'asset_tile.dart' show formatDuration;
import 'snap_gallery_thumbnail.dart';

/// Resolves where a video can be played from.
typedef PlayableResolver = Future<PlayableSource?> Function(MediaAsset asset);

/// A video page of the preview: poster with a play button; tapping it loads
/// the video and plays it with a seek bar. Nothing is loaded before the
/// user taps play, and the player is released when the page goes away.
class VideoPreview extends StatefulWidget {
  /// Creates the video preview.
  const VideoPreview({
    super.key,
    required this.asset,
    required this.loader,
    required this.resolver,
    this.posterPath,
  });

  /// The video.
  final MediaAsset asset;

  /// Thumbnail loader for the poster.
  final ThumbnailLoader loader;

  /// Finds a playable source for the video.
  final PlayableResolver resolver;

  /// Optional file shown as poster instead of a native thumbnail.
  final String? posterPath;

  @override
  State<VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<VideoPreview> {
  VideoPlayerController? _player;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    final p = _player;
    _player = null;
    unawaited(p?.dispose());
    super.dispose();
  }

  Future<void> _play() async {
    if (_loading) return;
    final existing = _player;
    if (existing != null) {
      await (existing.value.isPlaying ? existing.pause() : existing.play());
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final source = await widget.resolver(widget.asset);
      if (source == null) throw StateError('unavailable');
      final controller = source.path != null
          ? VideoPlayerController.file(File(source.path!))
          : VideoPlayerController.contentUri(source.contentUri!);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      await controller.play();
      setState(() {
        _player = controller;
        _loading = false;
      });
    } on Object {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'This video cannot be played.';
        });
      }
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    if (player != null && player.value.isInitialized) {
      final v = player.value;
      return Stack(
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: _play,
            child: Center(
              child: AspectRatio(
                aspectRatio: v.aspectRatio == 0 ? 16 / 9 : v.aspectRatio,
                child: VideoPlayer(player),
              ),
            ),
          ),
          if (!v.isPlaying)
            const IgnorePointer(
              child: Icon(Icons.play_circle_fill,
                  size: 72, color: Colors.white70),
            ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: Row(
              children: [
                Text(formatDuration(v.position),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(width: 8),
                Expanded(
                  child: VideoProgressIndicator(
                    player,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: Colors.white,
                      bufferedColor: Colors.white30,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatDuration(v.duration),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      );
    }
    return Stack(
      alignment: Alignment.center,
      fit: StackFit.expand,
      children: [
        SnapGalleryThumbnail(
          assetId: widget.asset.id,
          filePath: widget.posterPath ?? widget.asset.filePath,
          loader: widget.loader,
          fit: BoxFit.contain,
          pixelSize: 1024,
          placeholderColor: Colors.black,
        ),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else
          Center(
            child: Semantics(
              button: true,
              label: 'Play video',
              child: IconButton(
                iconSize: 72,
                icon: const Icon(Icons.play_circle_outline, color: Colors.white70),
                onPressed: _play,
              ),
            ),
          ),
        if (_error != null)
          Positioned(
            bottom: 24,
            left: 16,
            right: 16,
            child: Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70)),
          ),
        Positioned(
          bottom: 16,
          right: 16,
          child: Text(formatDuration(widget.asset.duration),
              style: const TextStyle(color: Colors.white70)),
        ),
      ],
    );
  }
}
