import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';


// How the camera preview fits inside the circular viewport
enum CameraPreviewMode {
  // Fill circle, preserve aspect ratio, uniform crop (professional look)
  fillCircle,
  // Cover area, may crop edges slightly
  cover,
  // Contain fully, no crop, may show letterbox
  contain,
}

class CircularCameraView extends StatefulWidget {
  CircularCameraView({
    Key? key,
    required this.customPaint,
    required this.onImage,
    this.infoText,
    this.onCameraFeedReady,
    this.onDetectorViewModeChanged,
    this.onCameraLensDirectionChanged,
    this.initialCameraLensDirection = CameraLensDirection.back,
    this.onImageWithCameraImage,
    this.overlayWidgets,
    this.progress = 0.0,
    this.instructionText = 'Kedip Mata',
    this.previewMode = CameraPreviewMode.cover,
    this.diameter = 320.0,
  }) : super(key: key);

  final CustomPaint? customPaint;
  final Function(InputImage inputImage) onImage;
  final String? infoText;
  final Function(InputImage inputImage, CameraImage cameraImage)? onImageWithCameraImage;
  final VoidCallback? onCameraFeedReady;
  final VoidCallback? onDetectorViewModeChanged;
  final Function(CameraLensDirection direction)? onCameraLensDirectionChanged;
  final CameraLensDirection initialCameraLensDirection;
  final List<Widget>? overlayWidgets;
  final double progress;
  final String instructionText;
  // Customization
  final CameraPreviewMode previewMode;
  final double diameter;

  @override
  State<CircularCameraView> createState() => _CircularCameraViewState();
}

class _CircularCameraViewState extends State<CircularCameraView> {
  static List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = -1;
  bool _changingCameraLens = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  void _initialize() async {
    if (_cameras.isEmpty) {
      _cameras = await availableCameras();
    }
    for (var i = 0; i < _cameras.length; i++) {
      if (_cameras[i].lensDirection == widget.initialCameraLensDirection) {
        _cameraIndex = i;
        break;
      }
    }
    if (_cameraIndex != -1) {
      _startLiveFeed();
    }
  }

  @override
  void dispose() {
    // Do not use async here. Call super.dispose() synchronously.
    _stopLiveFeed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _liveFeedBody(),
    );
  }

  Widget _liveFeedBody() {
    if (_cameras.isEmpty) {
      return Container(
        color: Colors.white,
        child: Center(
          child: Text('No cameras available', style: TextStyle(color: Colors.black)),
        ),
      );
    }
    if (_controller == null) {
      return Container(
        color: Colors.white,
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (_controller?.value.isInitialized != true) {
      return Container(
        color: Colors.white,
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // White background
        Container(
          color: Colors.white,
        ),
        // Main content
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Instruction text
            Text(
              widget.instructionText,
              style: TextStyle(
                color: Colors.black,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 30),
            // Circular camera with progress
            Container(
              width: widget.diameter,
              height: widget.diameter,
              child: Stack(
                children: [
                  // Progress circle background
                  Container(
                    width: widget.diameter,
                    height: widget.diameter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.grey[300],
                    ),
                  ),
                  // Progress circle
                  CustomPaint(
                    size: Size(widget.diameter, widget.diameter),
                    painter: CircularProgressPainter(
                      progress: widget.progress,
                      color: Colors.green,
                      strokeWidth: 8.0,
                    ),
                  ),
                  // Camera preview
                  Padding(
                    padding: EdgeInsets.all(8.0),
                    child: ClipOval(
                      child: SizedBox(
                        width: widget.diameter - 16,
                        height: widget.diameter - 16,
                        child: _changingCameraLens
                            ? Center(
                                child: Text(
                                  'Changing camera lens',
                                  style: TextStyle(color: Colors.black),
                                ),
                              )
                            : Builder(builder: (context) {
                                final ar = _controller?.value.aspectRatio ?? 1.0; // width/height
                                switch (widget.previewMode) {
                                  case CameraPreviewMode.cover:
                                    return FittedBox(
                                      fit: BoxFit.cover,
                                      alignment: Alignment.center,
                                      child: SizedBox(
                                        width: (widget.diameter - 16) * ar,
                                        height: (widget.diameter - 16),
                                        child: CameraPreview(
                                          _controller!,
                                          child: widget.customPaint,
                                        ),
                                      ),
                                    );
                                  case CameraPreviewMode.contain:
                                    return FittedBox(
                                      fit: BoxFit.contain,
                                      alignment: Alignment.center,
                                      child: SizedBox(
                                        width: (widget.diameter - 16) * ar,
                                        height: (widget.diameter - 16),
                                        child: CameraPreview(
                                          _controller!,
                                          child: widget.customPaint,
                                        ),
                                      ),
                                    );
                                  case CameraPreviewMode.fillCircle:
                                  default:
                                    // Fill circle cleanly: preserve AR, uniform crop, no letterbox
                                    final scale = ar < 1 ? 1 / ar : ar;
                                    return AspectRatio(
                                      aspectRatio: 1,
                                      child: Transform.scale(
                                        scale: scale,
                                        child: Center(
                                          child: AspectRatio(
                                            aspectRatio: ar,
                                            child: CameraPreview(
                                              _controller!,
                                              child: widget.customPaint,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                }
                              }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            // Progress percentage
            Text(
              '${(widget.progress * 100).toInt()}%',
              style: TextStyle(
                color: Colors.black,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        // Back button
        Positioned(
          top: 40,
          left: 8,
          child: SizedBox(
            height: 50.0,
            width: 50.0,
            child: FloatingActionButton(
              heroTag: Object(),
              onPressed: () => Navigator.of(context).pop(),
              backgroundColor: Colors.black54,
              child: Icon(
                Icons.arrow_back_ios_outlined,
                size: 20,
              ),
            ),
          ),
        ),
        // Switch camera button
        Positioned(
          bottom: 8,
          right: 8,
          child: SizedBox(
            height: 50.0,
            width: 50.0,
            child: FloatingActionButton(
              heroTag: Object(),
              onPressed: _switchLiveCamera,
              backgroundColor: Colors.black54,
              child: Icon(
                Icons.flip_camera_android_outlined,
                size: 25,
              ),
            ),
          ),
        ),
        // Custom overlay widgets
        if (widget.overlayWidgets != null) ...widget.overlayWidgets!,
        // Info text
        if ((widget.infoText ?? '').isNotEmpty)
          Positioned(
            bottom: 72,
            left: 8,
            right: 120,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                widget.infoText ?? '',
                style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.2),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  Future _startLiveFeed() async {
    try {
      final camera = _cameras[_cameraIndex];
      _controller = CameraController(
        camera,
        // Keep a balanced resolution for stability and speed
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup:
            Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await _controller?.initialize();
      if (!mounted) {
        return;
      }
      await _controller?.startImageStream(_processCameraImage);
      // Notify listeners
      if (widget.onCameraFeedReady != null) {
        widget.onCameraFeedReady!();
      }
      if (widget.onCameraLensDirectionChanged != null) {
        widget.onCameraLensDirectionChanged!(camera.lensDirection);
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      print('Error starting camera: $e');
      if (mounted) {
        setState(() {
          _controller = null;
        });
      }
    }
  }

  Future _stopLiveFeed() async {
    try {
      if (_controller != null) {
        if (_controller!.value.isStreamingImages) {
          await _controller?.stopImageStream();
        }
        await _controller?.dispose();
        _controller = null;
      }
    } catch (e) {
      print('Error stopping live feed: $e');
      _controller = null;
    }
  }

  Future _switchLiveCamera() async {
    setState(() => _changingCameraLens = true);
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;

    await _stopLiveFeed();
    await _startLiveFeed();
    setState(() => _changingCameraLens = false);
  }

  Future<void> _processCameraImage(CameraImage image) async {
    try {
      if (!mounted || _controller == null || !_controller!.value.isInitialized) {
        return;
      }
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) return;
      widget.onImage(inputImage);
      if (widget.onImageWithCameraImage != null) {
        widget.onImageWithCameraImage!(inputImage, image);
      }
    } catch (e) {
      print('Error processing camera image: $e');
    }
  }

  final _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    if (_controller == null) return null;
    // Adopt the robust rotation/format handling used in CameraView
    final camera = _cameras[_cameraIndex];
    final sensorOrientation = camera.sensorOrientation;

    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      var rotationCompensation = _orientations[_controller!.value.deviceOrientation];
      if (rotationCompensation == null) return null;
      if (camera.lensDirection == CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation = (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }

    if (image.planes.length != 1) return null;
    final plane = image.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }
}

// Circular Progress Painter
class CircularProgressPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  CircularProgressPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background circle
    final backgroundPaint = Paint()
      ..color = Colors.grey.withOpacity(0.3)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, backgroundPaint);

    // Progress arc
    final progressPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2, // Start from top
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CircularProgressPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
