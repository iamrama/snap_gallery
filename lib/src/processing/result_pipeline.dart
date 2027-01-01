import '../config/snap_gallery_config.dart';
import '../config/snap_gallery_limits.dart';
import '../models/enums.dart';
import '../models/picked_media.dart';
import '../models/snap_gallery_exception.dart';
import '../models/snap_gallery_result.dart';
import '../platform/snap_gallery_platform.dart';
import 'image_processor.dart';

/// Applies photo processing and limits to picked items, in that order, and
/// builds the final [SnapGalleryResult]. Shared by both picker modes.
class ResultPipeline {
  /// Creates a pipeline.
  const ResultPipeline({
    required this.platform,
    required this.config,
    this.processor = const ImageProcessor(),
  });

  /// Platform used to export items that have no local file yet.
  final SnapGalleryPlatform platform;

  /// Configuration carrying `processing` and `limits`.
  final SnapGalleryConfig config;

  /// Photo processor.
  final ImageProcessor processor;

  /// Processes [items] (keeping their order), drops those that break a
  /// limit into [SnapGalleryResult.rejected], and returns the result.
  ///
  /// Throws [SnapGalleryException] with
  /// [SnapGalleryErrorCode.limitExceeded] when limits removed every item.
  Future<SnapGalleryResult> finalize(
    List<PickedMedia> items, {
    required PickerMode mode,
  }) async {
    var working = items;
    final options = config.processing;
    if (options != null) {
      final processed = <PickedMedia>[];
      for (final media in working) {
        if (media.isVideo) {
          processed.add(media);
          continue;
        }
        var file = media;
        if (file.path == null) {
          try {
            final exported = await platform.exportToCache(<String>[media.uri]);
            if (exported.isNotEmpty) {
              file = exported.first.copyWith(id: media.id);
            }
          } on SnapGalleryException {
            processed.add(media);
            continue;
          }
        }
        processed.add(await processor.process(file, options));
      }
      working = processed;
    }

    final limits = config.limits;
    if (!limits.isActive) {
      return SnapGalleryResult(items: working, mode: mode);
    }
    final accepted = <PickedMedia>[];
    final rejected = <RejectedMedia>[];
    var images = 0;
    var videos = 0;
    for (final media in working) {
      final violation = limits.checkMedia(
        media,
        imagesSelected: images,
        videosSelected: videos,
      );
      if (violation == null) {
        accepted.add(media);
        if (media.isVideo) {
          videos++;
        } else {
          images++;
        }
      } else {
        rejected.add(RejectedMedia(media, violation));
      }
    }
    if (accepted.isEmpty && rejected.isNotEmpty) {
      throw SnapGalleryException(
        SnapGalleryErrorCode.limitExceeded,
        rejected.first.violation.message,
      );
    }
    return SnapGalleryResult(items: accepted, mode: mode, rejected: rejected);
  }
}
