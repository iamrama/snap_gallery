import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../platform/platform_registry.dart';
import '../thumbnails/thumbnail_loader.dart';

/// Displays a lazily loaded native thumbnail for a library asset.
///
/// Thumbnails are produced by the platform thumbnail APIs (never by decoding
/// the full-resolution file), cached in a bounded LRU cache and cancelled
/// when the widget leaves the tree.
class SnapGalleryThumbnail extends StatefulWidget {
  /// Creates a thumbnail for the asset with id [assetId].
  const SnapGalleryThumbnail({
    super.key,
    required this.assetId,
    this.filePath,
    this.fit = BoxFit.cover,
    this.placeholderColor = const Color(0xFF151D2C),
    this.loader,
    this.pixelSize,
  });

  /// Platform asset id.
  final String assetId;

  /// For items that are plain files (camera captures); shown with
  /// [Image.file] instead of a native thumbnail.
  final String? filePath;

  /// How the image fills its box.
  final BoxFit fit;

  /// Colour shown while loading or when unavailable.
  final Color placeholderColor;

  /// Loader to use. Defaults to the shared one.
  final ThumbnailLoader? loader;

  /// Requested square edge in physical pixels. Defaults to the widget size
  /// times the device pixel ratio.
  final int? pixelSize;

  @override
  State<SnapGalleryThumbnail> createState() => _SnapGalleryThumbnailState();
}

class _SnapGalleryThumbnailState extends State<SnapGalleryThumbnail> {
  ThumbnailRequest? _request;
  Uint8List? _bytes;
  String? _key;

  ThumbnailLoader get _loader => widget.loader ?? SnapGalleryRegistry.loader;

  int _bucket(double logical, double dpr) {
    final px = (logical * dpr).ceil();
    final rounded = ((px + 31) ~/ 32) * 32;
    return rounded.clamp(64, 2048);
  }

  void _load(int w, int h) {
    final key = '${widget.assetId}@${w}x$h';
    if (key == _key) return;
    _request?.cancel();
    _key = key;
    final request = _loader.request(widget.assetId, w, h);
    _request = request;
    _bytes = request.cached;
    if (request.cached == null) {
      request.future.then((bytes) {
        if (!mounted || _request != request) return;
        setState(() => _bytes = bytes);
      });
    }
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.filePath;
    if (path != null) {
      return Image.file(
        File(path),
        fit: widget.fit,
        cacheWidth: widget.pixelSize ?? 400,
        errorBuilder: (_, _, _) => ColoredBox(
          color: widget.placeholderColor,
          child: const Center(child: Icon(Icons.videocam, color: Colors.white54)),
        ),
      );
    }
    return LayoutBuilder(builder: (context, constraints) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final w = widget.pixelSize ??
          _bucket(
            constraints.hasBoundedWidth ? constraints.maxWidth : 120,
            dpr,
          );
      final h = widget.pixelSize ??
          _bucket(
            constraints.hasBoundedHeight ? constraints.maxHeight : 120,
            dpr,
          );
      _load(w, h);
      final bytes = _bytes;
      return ColoredBox(
        color: widget.placeholderColor,
        child: bytes == null
            ? const SizedBox.expand()
            : Image.memory(
                bytes,
                fit: widget.fit,
                gaplessPlayback: true,
                width: double.infinity,
                height: double.infinity,
                filterQuality: FilterQuality.low,
              ),
      );
    });
  }
}
