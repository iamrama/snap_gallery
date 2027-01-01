import 'package:flutter/foundation.dart';

import '../models/media_asset.dart';
import '../models/picked_media.dart';

/// Why an item was refused by [SnapGalleryLimits].
enum LimitViolationType {
  /// The file is larger than [SnapGalleryLimits.maxFileSizeBytes].
  fileTooLarge,

  /// The video is longer than [SnapGalleryLimits.maxVideoDuration].
  videoTooLong,

  /// The video is shorter than [SnapGalleryLimits.minVideoDuration].
  videoTooShort,

  /// More photos than [SnapGalleryLimits.maxImages].
  tooManyImages,

  /// More videos than [SnapGalleryLimits.maxVideos].
  tooManyVideos,
}

/// A refused item together with a human readable reason.
@immutable
class LimitViolation {
  /// Creates a violation.
  const LimitViolation(this.type, this.message);

  /// Machine readable category.
  final LimitViolationType type;

  /// Text that is safe to show to the user.
  final String message;

  @override
  String toString() => 'LimitViolation(${type.name}: $message)';
}

/// A picked item that was dropped because it broke a limit.
@immutable
class RejectedMedia {
  /// Creates a rejected item.
  const RejectedMedia(this.media, this.violation);

  /// The item that was dropped.
  final PickedMedia media;

  /// Why it was dropped.
  final LimitViolation violation;

  @override
  String toString() => 'RejectedMedia(${media.name}, ${violation.type.name})';
}

String _formatBytes(int bytes) {
  const mb = 1024 * 1024;
  if (bytes >= mb) {
    final v = bytes / mb;
    return '${v.toStringAsFixed(v >= 10 ? 0 : 1)} MB';
  }
  return '${(bytes / 1024).ceil()} KB';
}

String _formatSeconds(Duration d) {
  final s = d.inSeconds;
  if (s >= 60 && s % 60 == 0) return '${s ~/ 60} min';
  if (s >= 60) return '${s ~/ 60} min ${s % 60} s';
  return '$s s';
}

/// Optional restrictions on what can be picked. Every field is optional;
/// the default instance restricts nothing.
@immutable
class SnapGalleryLimits {
  /// Creates limits.
  const SnapGalleryLimits({
    this.maxFileSizeBytes,
    this.maxVideoDuration,
    this.minVideoDuration,
    this.maxImages,
    this.maxVideos,
  })  : assert(maxFileSizeBytes == null || maxFileSizeBytes > 0),
        assert(maxImages == null || maxImages >= 0),
        assert(maxVideos == null || maxVideos >= 0);

  /// No restrictions.
  static const SnapGalleryLimits none = SnapGalleryLimits();

  /// Largest allowed file in bytes. Items whose size is not known while the
  /// grid is shown are re-checked when the selection is confirmed.
  final int? maxFileSizeBytes;

  /// Longest allowed video.
  final Duration? maxVideoDuration;

  /// Shortest allowed video.
  final Duration? minVideoDuration;

  /// Maximum number of photos in one pick.
  final int? maxImages;

  /// Maximum number of videos in one pick.
  final int? maxVideos;

  /// Whether any limit is set.
  bool get isActive =>
      maxFileSizeBytes != null ||
      maxVideoDuration != null ||
      minVideoDuration != null ||
      maxImages != null ||
      maxVideos != null;

  /// Checks a library item before it is added to the selection.
  ///
  /// [imagesSelected] / [videosSelected] are the counts already selected.
  /// An unknown size (0) or duration is never rejected here.
  LimitViolation? checkAsset(
    MediaAsset asset, {
    int imagesSelected = 0,
    int videosSelected = 0,
  }) {
    return _check(
      isVideo: asset.isVideo,
      sizeBytes: asset.sizeBytes,
      duration: asset.duration,
      imagesSelected: imagesSelected,
      videosSelected: videosSelected,
    );
  }

  /// Checks a finished item. [imagesSelected] / [videosSelected] count the
  /// items already accepted before this one.
  LimitViolation? checkMedia(
    PickedMedia media, {
    int imagesSelected = 0,
    int videosSelected = 0,
  }) {
    return _check(
      isVideo: media.isVideo,
      sizeBytes: media.sizeBytes,
      duration: media.duration,
      imagesSelected: imagesSelected,
      videosSelected: videosSelected,
    );
  }

  LimitViolation? _check({
    required bool isVideo,
    required int sizeBytes,
    required Duration duration,
    required int imagesSelected,
    required int videosSelected,
  }) {
    final maxSize = maxFileSizeBytes;
    if (maxSize != null && sizeBytes > maxSize) {
      return LimitViolation(
        LimitViolationType.fileTooLarge,
        'Files can be at most ${_formatBytes(maxSize)}.',
      );
    }
    if (isVideo) {
      final maxDur = maxVideoDuration;
      if (maxDur != null && duration > maxDur) {
        return LimitViolation(
          LimitViolationType.videoTooLong,
          'Videos can be at most ${_formatSeconds(maxDur)} long.',
        );
      }
      final minDur = minVideoDuration;
      if (minDur != null && duration > Duration.zero && duration < minDur) {
        return LimitViolation(
          LimitViolationType.videoTooShort,
          'Videos must be at least ${_formatSeconds(minDur)} long.',
        );
      }
      final maxV = maxVideos;
      if (maxV != null && videosSelected >= maxV) {
        return LimitViolation(
          LimitViolationType.tooManyVideos,
          maxV == 0
              ? 'Videos cannot be selected.'
              : 'You can select up to $maxV video${maxV == 1 ? '' : 's'}.',
        );
      }
    } else {
      final maxI = maxImages;
      if (maxI != null && imagesSelected >= maxI) {
        return LimitViolation(
          LimitViolationType.tooManyImages,
          maxI == 0
              ? 'Photos cannot be selected.'
              : 'You can select up to $maxI photo${maxI == 1 ? '' : 's'}.',
        );
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is SnapGalleryLimits &&
      other.maxFileSizeBytes == maxFileSizeBytes &&
      other.maxVideoDuration == maxVideoDuration &&
      other.minVideoDuration == minVideoDuration &&
      other.maxImages == maxImages &&
      other.maxVideos == maxVideos;

  @override
  int get hashCode => Object.hash(maxFileSizeBytes, maxVideoDuration,
      minVideoDuration, maxImages, maxVideos);
}
