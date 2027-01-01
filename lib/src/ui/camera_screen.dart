import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../camera/camera_service.dart';
import 'asset_tile.dart' show formatDuration;
import 'gallery_style.dart';

/// SnapGallery's own camera: live preview, flash, zoom, front / rear switch,
/// photo and video. Pops with a [CameraCapture], or null when closed.
///
/// Opt in with `SnapGalleryConfig(cameraMode: CameraMode.custom)`. The app
/// must declare the camera (and, for video, microphone) usage descriptions;
/// see the README.
class CameraScreen extends StatefulWidget {
  /// Creates the camera screen.
  const CameraScreen({
    super.key,
    required this.allowPhoto,
    required this.allowVideo,
    required this.style,
    this.onOpenSettings,
  }) : assert(allowPhoto || allowVideo);

  /// Whether photo capture is offered.
  final bool allowPhoto;

  /// Whether video capture is offered.
  final bool allowVideo;

  /// Resolved style.
  final GalleryStyle style;

  /// Called by the "Open Settings" button of the permission message.
  final Future<void> Function()? onOpenSettings;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraController? _controller;
  int _cameraIndex = 0;
  late bool _videoMode;
  FlashMode _flash = FlashMode.off;
  bool _busy = false;
  bool _recording = false;
  bool _permissionProblem = false;
  String? _error;
  double _minZoom = 1;
  double _maxZoom = 1;
  double _zoom = 1;
  double _baseZoom = 1;
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  XFile? _review;
  int _reviewWidth = 0;
  int _reviewHeight = 0;

  @override
  void initState() {
    super.initState();
    _videoMode = !widget.allowPhoto;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    final c = _controller;
    _controller = null;
    unawaited(c?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      if (c != null && c.value.isInitialized && !_recording) {
        _controller = null;
        if (mounted) setState(() {});
        unawaited(c.dispose());
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && _review == null && _error == null) {
        unawaited(_startController());
      }
    }
  }

  Future<void> _init() async {
    try {
      _cameras = await availableCameras();
    } on CameraException catch (e) {
      _fail(e);
      return;
    }
    if (_cameras.isEmpty) {
      if (mounted) setState(() => _error = 'No camera found on this device.');
      return;
    }
    final back = _cameras
        .indexWhere((c) => c.lensDirection == CameraLensDirection.back);
    _cameraIndex = back < 0 ? 0 : back;
    await _startController();
  }

  void _fail(CameraException e) {
    if (!mounted) return;
    final denied = e.code.contains('AccessDenied') ||
        e.code.contains('AccessDeniedWithoutPrompt') ||
        e.code.contains('AccessRestricted');
    setState(() {
      _permissionProblem = denied;
      _error = denied
          ? 'Camera access is turned off for this app.'
          : (e.description ?? e.code);
    });
  }

  Future<void> _startController() async {
    final old = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await old?.dispose();
    if (_cameras.isEmpty || !mounted) return;
    final controller = CameraController(
      _cameras[_cameraIndex],
      ResolutionPreset.high,
      enableAudio: _videoMode,
    );
    try {
      await controller.initialize();
      _minZoom = await controller.getMinZoomLevel();
      _maxZoom = await controller.getMaxZoomLevel();
      _zoom = _minZoom;
      try {
        await controller.setFlashMode(_flash);
      } on CameraException {
        _flash = FlashMode.off;
      }
    } on CameraException catch (e) {
      await controller.dispose();
      _fail(e);
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _error = null;
      _permissionProblem = false;
    });
  }

  // ------------------------------------------------------------ actions

  Future<void> _switchCamera() async {
    if (_recording || _cameras.length < 2) return;
    final current = _cameras[_cameraIndex].lensDirection;
    final next = _cameras.indexWhere((c) => c.lensDirection != current);
    if (next < 0) return;
    _cameraIndex = next;
    await _startController();
  }

  Future<void> _cycleFlash() async {
    final c = _controller;
    if (c == null) return;
    final order = _videoMode
        ? <FlashMode>[FlashMode.off, FlashMode.torch]
        : <FlashMode>[FlashMode.off, FlashMode.auto, FlashMode.always];
    final next = order[(order.indexOf(_flash) + 1) % order.length];
    try {
      await c.setFlashMode(next);
      setState(() => _flash = next);
    } on CameraException {
      // The selected camera has no flash.
    }
  }

  Future<void> _setMode(bool video) async {
    if (_recording || video == _videoMode) return;
    _videoMode = video;
    if (_flash == FlashMode.torch || (video && _flash != FlashMode.off)) {
      _flash = FlashMode.off;
    }
    await _startController();
  }

  Future<void> _onShutter() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _busy) return;
    if (_videoMode) {
      await (_recording ? _stopRecording() : _startRecording());
    } else {
      await _takePhoto();
    }
  }

  Future<void> _takePhoto() async {
    final c = _controller!;
    setState(() => _busy = true);
    try {
      final file = await c.takePicture();
      var w = 0;
      var h = 0;
      try {
        final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        w = descriptor.width;
        h = descriptor.height;
        descriptor.dispose();
        buffer.dispose();
      } on Object {
        // Dimensions are optional.
      }
      if (!mounted) return;
      setState(() {
        _review = file;
        _reviewWidth = w;
        _reviewHeight = h;
      });
    } on CameraException catch (e) {
      _showError(e.description ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRecording() async {
    final c = _controller!;
    try {
      await c.startVideoRecording();
      _stopwatch
        ..reset()
        ..start();
      _ticker = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => mounted ? setState(() {}) : null,
      );
      setState(() => _recording = true);
    } on CameraException catch (e) {
      _showError(e.description ?? e.code);
    }
  }

  Future<void> _stopRecording() async {
    final c = _controller!;
    setState(() => _busy = true);
    try {
      final file = await c.stopVideoRecording();
      _stopwatch.stop();
      _ticker?.cancel();
      final duration = _stopwatch.elapsed;
      if (!mounted) return;
      Navigator.of(context).pop(CameraCapture(
        path: file.path,
        isVideo: true,
        duration: duration,
      ));
    } on CameraException catch (e) {
      _showError(e.description ?? e.code);
      if (mounted) setState(() => _busy = false);
    }
  }

  void _usePhoto() {
    final file = _review;
    if (file == null) return;
    Navigator.of(context).pop(CameraCapture(
      path: file.path,
      isVideo: false,
      width: _reviewWidth,
      height: _reviewHeight,
    ));
  }

  void _retake() {
    final file = _review;
    setState(() => _review = null);
    if (file != null) {
      unawaited(File(file.path).delete().catchError((Object _) => File(file.path)));
    }
  }

  Future<void> _close() async {
    final c = _controller;
    if (_recording && c != null) {
      try {
        await c.stopVideoRecording();
      } on CameraException {
        // Discarded anyway.
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _focusAt(TapUpDetails d, BoxConstraints box) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final point = Offset(
      d.localPosition.dx / box.maxWidth,
      d.localPosition.dy / box.maxHeight,
    );
    try {
      await c.setFocusPoint(point);
      await c.setExposurePoint(point);
    } on CameraException {
      // Not supported on this camera.
    }
  }

  // -------------------------------------------------------------- build

  IconData get _flashIcon {
    switch (_flash) {
      case FlashMode.auto:
        return Icons.flash_auto;
      case FlashMode.always:
        return Icons.flash_on;
      case FlashMode.torch:
        return Icons.highlight;
      case FlashMode.off:
        return Icons.flash_off;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _review != null
            ? _buildReview(style)
            : _error != null
                ? _buildError(style)
                : _buildCamera(style),
      ),
    );
  }

  Widget _buildError(GalleryStyle style) {
    return Stack(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.no_photography_outlined,
                    size: 56, color: Colors.white70),
                const SizedBox(height: 16),
                Text(_error!,
                    textAlign: TextAlign.center,
                    style: style.body.copyWith(color: Colors.white)),
                const SizedBox(height: 20),
                if (_permissionProblem && widget.onOpenSettings != null)
                  FilledButton(
                    onPressed: widget.onOpenSettings,
                    child: const Text('Open Settings'),
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 4,
          left: 4,
          child: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: _close,
          ),
        ),
      ],
    );
  }

  Widget _buildReview(GalleryStyle style) {
    return Column(
      children: [
        Expanded(
          child: Image.file(File(_review!.path), fit: BoxFit.contain),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _retake,
                  child: const Text('Retake'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: style.buttonColor,
                      foregroundColor: style.buttonTextColor,
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _usePhoto,
                  child: const Text('Use photo'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCamera(GalleryStyle style) {
    final c = _controller;
    final ready = c != null && c.value.isInitialized;
    return Stack(
      children: [
        Positioned.fill(
          child: ready
              ? LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    onTapUp: (d) => _focusAt(d, box),
                    onScaleStart: (_) => _baseZoom = _zoom,
                    onScaleUpdate: (d) {
                      if (d.pointerCount < 2) return;
                      final z = (_baseZoom * d.scale).clamp(_minZoom, _maxZoom);
                      _zoom = z;
                      unawaited(c.setZoomLevel(z).catchError((Object _) {}));
                    },
                    child: Center(child: CameraPreview(c)),
                  ),
                )
              : Center(
                  child: CircularProgressIndicator(color: style.colors.primary),
                ),
        ),
        Positioned(
          top: 4,
          left: 4,
          right: 4,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: _close,
              ),
              const Spacer(),
              if (_recording)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Text(formatDuration(_stopwatch.elapsed),
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Flash',
                icon: Icon(_flashIcon, color: Colors.white),
                onPressed: ready ? _cycleFlash : null,
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.allowPhoto && widget.allowVideo && !_recording)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ModeChip(
                        label: 'Photo',
                        selected: !_videoMode,
                        onTap: () => _setMode(false),
                      ),
                      const SizedBox(width: 8),
                      _ModeChip(
                        label: 'Video',
                        selected: _videoMode,
                        onTap: () => _setMode(true),
                      ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  const SizedBox(width: 56),
                  Semantics(
                    button: true,
                    label: _videoMode
                        ? (_recording ? 'Stop recording' : 'Start recording')
                        : 'Take photo',
                    child: GestureDetector(
                      onTap: ready ? _onShutter : null,
                      child: Container(
                        width: 76,
                        height: 76,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          decoration: BoxDecoration(
                            shape: _recording
                                ? BoxShape.rectangle
                                : BoxShape.circle,
                            borderRadius:
                                _recording ? BorderRadius.circular(10) : null,
                            color: _videoMode ? Colors.red : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: _cameras.length > 1 && !_recording
                        ? IconButton(
                            tooltip: 'Switch camera',
                            iconSize: 30,
                            icon: const Icon(Icons.flip_camera_android,
                                color: Colors.white),
                            onPressed: _switchCamera,
                          )
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white24 : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white60,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
