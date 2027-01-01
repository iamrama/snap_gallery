import 'dart:math' as math;
import 'dart:ui' as ui;

/// Which corner of the crop rectangle is being dragged.
enum CropHandle {
  /// Top-left corner.
  topLeft,

  /// Top-right corner.
  topRight,

  /// Bottom-left corner.
  bottomLeft,

  /// Bottom-right corner.
  bottomRight,
}

/// Pure crop / rotate state, independent of any widget.
///
/// [crop] is a rectangle in normalised (0..1) coordinates of the image
/// *after* rotation by [quarterTurns].
class CropModel {
  /// Creates a model for a [imageWidth] x [imageHeight] source image.
  CropModel({required this.imageWidth, required this.imageHeight})
      : assert(imageWidth > 0 && imageHeight > 0);

  /// Smallest crop side as a fraction of the image side.
  static const double minFraction = 0.1;

  /// Source width in pixels (before rotation).
  final int imageWidth;

  /// Source height in pixels (before rotation).
  final int imageHeight;

  /// Clockwise quarter turns, 0..3.
  int quarterTurns = 0;

  /// Locked width / height ratio of the crop in pixels, or null when free.
  double? aspect;

  /// Crop rectangle, normalised to the rotated image.
  ui.Rect crop = const ui.Rect.fromLTWH(0, 0, 1, 1);

  /// Width of the rotated image in pixels.
  int get rotatedWidth => quarterTurns.isOdd ? imageHeight : imageWidth;

  /// Height of the rotated image in pixels.
  int get rotatedHeight => quarterTurns.isOdd ? imageWidth : imageHeight;

  /// Output width in pixels.
  int get outputWidth => math.max(1, (crop.width * rotatedWidth).round());

  /// Output height in pixels.
  int get outputHeight => math.max(1, (crop.height * rotatedHeight).round());

  /// Whether the model would change the image at all.
  bool get isIdentity =>
      quarterTurns == 0 &&
      crop.left <= 0.0001 &&
      crop.top <= 0.0001 &&
      crop.right >= 0.9999 &&
      crop.bottom >= 0.9999;

  /// Rotates the picture 90 degrees clockwise, carrying the crop with it.
  void rotateClockwise() {
    quarterTurns = (quarterTurns + 1) % 4;
    crop = ui.Rect.fromLTRB(
        1 - crop.bottom, crop.left, 1 - crop.top, crop.right);
    final a = aspect;
    if (a != null) aspect = 1 / a;
  }

  /// Locks the crop to [ratio] (width / height) or frees it when null.
  /// The largest such rectangle is placed around the current crop centre.
  void setAspect(double? ratio) {
    aspect = ratio;
    if (ratio == null) return;
    final rw = rotatedWidth.toDouble();
    final rh = rotatedHeight.toDouble();
    double w;
    double h;
    if (rw / rh > ratio) {
      h = rh;
      w = h * ratio;
    } else {
      w = rw;
      h = w / ratio;
    }
    final nw = w / rw;
    final nh = h / rh;
    final c = crop.center;
    final left = (c.dx - nw / 2).clamp(0.0, 1 - nw);
    final top = (c.dy - nh / 2).clamp(0.0, 1 - nh);
    crop = ui.Rect.fromLTWH(left, top, nw, nh);
  }

  /// Resets rotation, aspect and crop.
  void reset() {
    quarterTurns = 0;
    aspect = null;
    crop = const ui.Rect.fromLTWH(0, 0, 1, 1);
  }

  /// Moves the crop by [delta] (normalised), keeping it inside the image.
  void moveBy(ui.Offset delta) {
    final left = (crop.left + delta.dx).clamp(0.0, 1 - crop.width);
    final top = (crop.top + delta.dy).clamp(0.0, 1 - crop.height);
    crop = ui.Rect.fromLTWH(left, top, crop.width, crop.height);
  }

  /// Drags [handle] by [delta] (normalised). The opposite corner stays put.
  void dragHandle(CropHandle handle, ui.Offset delta) {
    final anchor = switch (handle) {
      CropHandle.topLeft => crop.bottomRight,
      CropHandle.topRight => crop.bottomLeft,
      CropHandle.bottomLeft => crop.topRight,
      CropHandle.bottomRight => crop.topLeft,
    };
    final moving = switch (handle) {
      CropHandle.topLeft => crop.topLeft,
      CropHandle.topRight => crop.topRight,
      CropHandle.bottomLeft => crop.bottomLeft,
      CropHandle.bottomRight => crop.bottomRight,
    };
    final p = ui.Offset(
      (moving.dx + delta.dx).clamp(0.0, 1.0),
      (moving.dy + delta.dy).clamp(0.0, 1.0),
    );
    // A handle never crosses its opposite corner, so the direction is fixed.
    final dirX = (handle == CropHandle.topLeft || handle == CropHandle.bottomLeft)
        ? -1.0
        : 1.0;
    final dirY = (handle == CropHandle.topLeft || handle == CropHandle.topRight)
        ? -1.0
        : 1.0;
    var w = math.max(0.0, (p.dx - anchor.dx) * dirX);
    var h = math.max(0.0, (p.dy - anchor.dy) * dirY);
    final ratio = aspect;
    if (ratio != null) {
      final rw = rotatedWidth.toDouble();
      final rh = rotatedHeight.toDouble();
      // Work in pixels so the ratio is exact.
      var wp = w * rw;
      var hp = h * rh;
      wp = math.max(wp, hp * ratio);
      hp = wp / ratio;
      final maxW = (dirX > 0 ? 1 - anchor.dx : anchor.dx) * rw;
      final maxH = (dirY > 0 ? 1 - anchor.dy : anchor.dy) * rh;
      if (wp > maxW) {
        wp = maxW;
        hp = wp / ratio;
      }
      if (hp > maxH) {
        hp = maxH;
        wp = hp * ratio;
      }
      final minW = minFraction * rw;
      final minH = minFraction * rh;
      if (wp < minW) {
        wp = minW;
        hp = wp / ratio;
      }
      if (hp < minH) {
        hp = minH;
        wp = hp * ratio;
      }
      w = wp / rw;
      h = hp / rh;
    } else {
      w = math.max(w, minFraction);
      h = math.max(h, minFraction);
      w = math.min(w, dirX > 0 ? 1 - anchor.dx : anchor.dx);
      h = math.min(h, dirY > 0 ? 1 - anchor.dy : anchor.dy);
    }
    final x2 = anchor.dx + dirX * w;
    final y2 = anchor.dy + dirY * h;
    crop = ui.Rect.fromLTRB(
      math.min(anchor.dx, x2),
      math.min(anchor.dy, y2),
      math.max(anchor.dx, x2),
      math.max(anchor.dy, y2),
    );
  }

  /// Renders the rotated and cropped picture from [source].
  Future<ui.Image> render(ui.Image source) {
    final rw = rotatedWidth.toDouble();
    final rh = rotatedHeight.toDouble();
    final cropPx = ui.Rect.fromLTWH(
        crop.left * rw, crop.top * rh, crop.width * rw, crop.height * rh);
    final outW = outputWidth;
    final outH = outputHeight;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.translate(-cropPx.left, -cropPx.top);
    switch (quarterTurns) {
      case 1:
        canvas.translate(rw, 0);
        canvas.rotate(math.pi / 2);
      case 2:
        canvas.translate(rw, rh);
        canvas.rotate(math.pi);
      case 3:
        canvas.translate(0, rh);
        canvas.rotate(-math.pi / 2);
      default:
        break;
    }
    canvas.drawImage(
        source, ui.Offset.zero, ui.Paint()..filterQuality = ui.FilterQuality.high);
    return recorder.endRecording().toImage(outW, outH);
  }
}
