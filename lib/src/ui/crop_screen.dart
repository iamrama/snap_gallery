import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/media_processing_options.dart';
import '../processing/crop_model.dart';
import '../processing/image_processor.dart';
import 'gallery_style.dart';

/// The outcome of the crop editor.
class CropResult {
  /// Creates a result.
  const CropResult({
    required this.path,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  /// Edited photo (a temporary file).
  final String path;

  /// Pixel width.
  final int width;

  /// Pixel height.
  final int height;

  /// File size in bytes.
  final int sizeBytes;
}

/// Crop and rotate editor for one photo. Pops with a [CropResult], or null
/// when the user cancels or changed nothing. The original file is never
/// modified.
class CropScreen extends StatefulWidget {
  /// Creates the editor for the photo at [path].
  const CropScreen({super.key, required this.path, required this.style});

  /// Local file of the photo.
  final String path;

  /// Resolved style.
  final GalleryStyle style;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _AspectPreset {
  const _AspectPreset(this.label, this.ratio);
  final String label;
  final double? ratio;
}

const List<_AspectPreset> _presets = <_AspectPreset>[
  _AspectPreset('Free', null),
  _AspectPreset('1:1', 1),
  _AspectPreset('4:3', 4 / 3),
  _AspectPreset('3:4', 3 / 4),
  _AspectPreset('16:9', 16 / 9),
  _AspectPreset('9:16', 9 / 16),
];

class _CropScreenState extends State<CropScreen> {
  static const int _maxEditSide = 4096;

  ui.Image? _image;
  CropModel? _model;
  String? _error;
  bool _saving = false;
  CropHandle? _handle;
  bool _moving = false;
  Rect _imageRect = Rect.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      var image = await decodeImageBytes(bytes);
      final longest = image.width > image.height ? image.width : image.height;
      if (longest > _maxEditSide) {
        final scale = _maxEditSide / longest;
        final scaled = await scaleImage(
          image,
          (image.width * scale).round(),
          (image.height * scale).round(),
        );
        image.dispose();
        image = scaled;
      }
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _model = CropModel(imageWidth: image.width, imageHeight: image.height);
      });
    } on Object {
      if (mounted) setState(() => _error = 'This photo cannot be edited.');
    }
  }

  Future<void> _done() async {
    final image = _image;
    final model = _model;
    if (image == null || model == null || _saving) return;
    if (model.isIdentity) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    ui.Image? rendered;
    try {
      rendered = await model.render(image);
      final png = widget.path.toLowerCase().endsWith('.png');
      final bytes = await encodeImage(
        rendered,
        png ? ImageOutputFormat.png : ImageOutputFormat.jpeg,
        95,
      );
      final file = await newProcessedFile('edited', png ? 'png' : 'jpg');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      Navigator.of(context).pop(CropResult(
        path: file.path,
        width: rendered.width,
        height: rendered.height,
        sizeBytes: bytes.length,
      ));
    } on Object {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the edited photo.')),
        );
      }
    } finally {
      rendered?.dispose();
    }
  }

  // ------------------------------------------------------------ gestures

  Rect _cropLocal(CropModel m) => Rect.fromLTRB(
        _imageRect.left + m.crop.left * _imageRect.width,
        _imageRect.top + m.crop.top * _imageRect.height,
        _imageRect.left + m.crop.right * _imageRect.width,
        _imageRect.top + m.crop.bottom * _imageRect.height,
      );

  void _onPanStart(DragStartDetails d) {
    final m = _model;
    if (m == null) return;
    final r = _cropLocal(m);
    final p = d.localPosition;
    const grab = 36.0;
    final corners = <CropHandle, Offset>{
      CropHandle.topLeft: r.topLeft,
      CropHandle.topRight: r.topRight,
      CropHandle.bottomLeft: r.bottomLeft,
      CropHandle.bottomRight: r.bottomRight,
    };
    CropHandle? best;
    var bestDistance = grab;
    corners.forEach((handle, corner) {
      final distance = (corner - p).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = handle;
      }
    });
    _handle = best;
    _moving = best == null && r.contains(p);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final m = _model;
    if (m == null || _imageRect.isEmpty) return;
    final delta = Offset(
      d.delta.dx / _imageRect.width,
      d.delta.dy / _imageRect.height,
    );
    final handle = _handle;
    if (handle != null) {
      setState(() => m.dragHandle(handle, delta));
    } else if (_moving) {
      setState(() => m.moveBy(delta));
    }
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final model = _model;
    final image = _image;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: style.theme.header.height,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text('Edit photo',
                        textAlign: TextAlign.center,
                        style: style.title.copyWith(color: Colors.white)),
                  ),
                  TextButton(
                    onPressed: model == null || _saving ? null : _done,
                    child: Text('Done',
                        style: TextStyle(
                            color: model == null
                                ? Colors.white38
                                : style.colors.primary,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Text(_error!,
                          style: style.body.copyWith(color: Colors.white)))
                  : model == null || image == null
                      ? Center(
                          child: CircularProgressIndicator(
                              color: style.colors.primary))
                      : _buildEditor(style, model, image),
            ),
            if (model != null) _buildControls(style, model),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor(GalleryStyle style, CropModel model, ui.Image image) {
    return LayoutBuilder(builder: (context, box) {
      const margin = 24.0;
      final availW = box.maxWidth - margin * 2;
      final availH = box.maxHeight - margin * 2;
      final rw = model.rotatedWidth.toDouble();
      final rh = model.rotatedHeight.toDouble();
      final scale = (availW / rw) < (availH / rh) ? availW / rw : availH / rh;
      final w = rw * scale;
      final h = rh * scale;
      _imageRect = Rect.fromLTWH(
          (box.maxWidth - w) / 2, (box.maxHeight - h) / 2, w, h);
      return Stack(
        children: [
          Positioned.fromRect(
            rect: _imageRect,
            child: RotatedBox(
              quarterTurns: model.quarterTurns,
              child: RawImage(image: image, fit: BoxFit.fill),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _onPanStart,
              onPanUpdate: _onPanUpdate,
              child: CustomPaint(
                painter: _CropPainter(
                  imageRect: _imageRect,
                  crop: model.crop,
                  color: style.colors.primary,
                ),
              ),
            ),
          ),
          if (_saving)
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildControls(GalleryStyle style, CropModel model) {
    final locked = model.aspect;
    bool isSelected(_AspectPreset p) {
      final r = p.ratio;
      if (r == null) return locked == null;
      return locked != null && (locked - r).abs() < 0.001;
    }

    return Container(
      color: style.colors.surface,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Rotate',
            icon: const Icon(Icons.rotate_90_degrees_cw, color: Colors.white),
            onPressed: _saving ? null : () => setState(model.rotateClockwise),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final p in _presets)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(p.label),
                        selected: isSelected(p),
                        onSelected: _saving
                            ? null
                            : (_) => setState(() => model.setAspect(p.ratio)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: _saving ? null : () => setState(model.reset),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter({
    required this.imageRect,
    required this.crop,
    required this.color,
  });

  final Rect imageRect;
  final Rect crop;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(
      imageRect.left + crop.left * imageRect.width,
      imageRect.top + crop.top * imageRect.height,
      imageRect.left + crop.right * imageRect.width,
      imageRect.top + crop.bottom * imageRect.height,
    );
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.6);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(imageRect)
        ..addRect(r),
      dim,
    );
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(r, line);
    final grid = Paint()
      ..color = Colors.white54
      ..strokeWidth = 0.8;
    for (var i = 1; i < 3; i++) {
      final x = r.left + r.width * i / 3;
      final y = r.top + r.height * i / 3;
      canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), grid);
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y), grid);
    }
    final handle = Paint()..color = color;
    for (final c in <Offset>[r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      canvas.drawCircle(c, 9, handle);
      canvas.drawCircle(
          c,
          9,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.imageRect != imageRect || old.crop != crop || old.color != color;
}
