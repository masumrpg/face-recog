import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../services/facenet_service.dart';
import '../services/face_storage_service.dart';
import 'detector_view.dart';
import 'image_utils.dart';
import 'painters/face_mixed_painter.dart';

class FaceMixedView extends StatefulWidget {
  @override
  State<FaceMixedView> createState() => _FaceMixedViewState();
}

class _FaceMixedViewState extends State<FaceMixedView> {
  late FaceDetector _faceDetector;
  final FaceNetService _faceNet = FaceNetService();

  bool _canProcess = true;
  bool _isBusy = false;
  bool _ready = false;
  CustomPaint? _customPaint;
  String? _text;
  var _cameraLensDirection = CameraLensDirection.front;
  bool _livenessOn = false;
  bool _detectorInitialized = false;
  bool _blinkOn = false;

  // Recognition gallery
  final Map<String, List<double>> _gallery = {};

  // Throttling
  int _frameCount = 0;
  static const int _frameSkipInterval = 3;
  DateTime _lastProcessTime = DateTime.now();
  static const int _minProcessInterval = 200; // ms

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _faceNet.loadModel();
      _gallery.clear();
      _gallery.addAll(FaceStorageService.getAllFaceEmbeddings());
      _text = _gallery.isEmpty
          ? 'Ready - No registered faces. Please register first.'
          : 'Ready - ${_gallery.length} registered faces loaded';
      _createDetector();
      _ready = true;
    } catch (e) {
      _text = 'Init error: $e';
    }
    if (mounted) setState(() {});
  }

  void _createDetector() {
    // Create detector based on liveness toggle
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: _livenessOn,
        enableLandmarks: _livenessOn,
        performanceMode: _livenessOn
            ? FaceDetectorMode.accurate
            : FaceDetectorMode.fast,
        enableClassification: _blinkOn,
      ),
    );
    _detectorInitialized = true;
  }

  Future<void> _recreateDetectorForLiveness(bool newState) async {
    try {
      // Close old detector first to free resources
      if (_detectorInitialized) {
        await _faceDetector.close();
      }
    } catch (_) {}
    _livenessOn = newState;
    _createDetector();
    // Clear previous paint to avoid stale overlay; allow next frame to rebuild
    _isBusy = false;
    if (mounted) {
      setState(() {
        _customPaint = null;
        _text = _livenessOn ? 'Liveness: ON' : 'Liveness: OFF';
      });
    }
  }

  Future<void> _recreateDetectorForBlink(bool newState) async {
    try {
      if (_detectorInitialized) {
        await _faceDetector.close();
      }
    } catch (_) {}
    _blinkOn = newState;
    _createDetector();
    _isBusy = false;
    if (mounted) {
      setState(() {
        _customPaint = null;
        _text = _blinkOn ? 'Blink: ON' : 'Blink: OFF';
      });
    }
  }

  @override
  void dispose() {
    _canProcess = false;
    if (_detectorInitialized) {
      _faceDetector.close();
    }
    _faceNet.close();
    ImageUtils.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(title: Text('Mixed: Detect + Recognize')),
        body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(_text ?? 'Loading...'),
        ])),
      );
    }

    return DetectorView(
      title: 'Mixed: Detect + Recognize',
      customPaint: _customPaint,
      text: _text,
      onImage: (_) {}, // use onImageWithCameraImage
      onImageWithCameraImage: _processImageWithCamera,
      initialCameraLensDirection: _cameraLensDirection,
      onCameraLensDirectionChanged: (v) => _cameraLensDirection = v,
      overlayWidgets: [
        Positioned(
          bottom: 80,
          left: 12,
          child: FloatingActionButton.extended(
            heroTag: Object(),
            backgroundColor: Colors.black54,
            onPressed: () async {
              final newState = !_livenessOn;
              await _recreateDetectorForLiveness(newState);
            },
            icon: Icon(_livenessOn ? Icons.motion_photos_paused : Icons.motion_photos_on),
            label: Text(_livenessOn ? 'Liveness ON' : 'Liveness OFF'),
          ),
        ),
        Positioned(
          bottom: 140,
          left: 12,
          child: FloatingActionButton.extended(
            heroTag: Object(),
            backgroundColor: Colors.black54,
            onPressed: () async {
              final newState = !_blinkOn;
              await _recreateDetectorForBlink(newState);
            },
            icon: Icon(_blinkOn ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            label: Text(_blinkOn ? 'Blink ON' : 'Blink OFF'),
          ),
        ),
      ],
    );
  }

  Future<void> _processImageWithCamera(InputImage inputImage, CameraImage cameraImage) async {
    if (!_canProcess || !_ready || !_faceNet.isLoaded) return;
    if (_isBusy) return;

    _frameCount++;
    final now = DateTime.now();
    final dt = now.difference(_lastProcessTime).inMilliseconds;
    if (_frameCount % _frameSkipInterval != 0 || dt < _minProcessInterval) {
      return;
    }
    _lastProcessTime = now;

    _isBusy = true;

    try {
      final faces = await _faceDetector.processImage(inputImage);
      final meta = inputImage.metadata;
      if (meta?.size == null || meta?.rotation == null) {
        _isBusy = false;
        return;
      }
      final rotation = meta!.rotation;
      final rgbInfo = ImageUtils.cameraImageToRgb(cameraImage, rotation);

      final List<MixedRecognitionResult> results = [];

      // Pilih hanya 1 wajah (terbesar) bila ada lebih dari satu
      List<Face> oneFace = faces;
      if (faces.length > 1) {
        oneFace = [
          faces.reduce((a, b) =>
              (a.boundingBox.width * a.boundingBox.height) >= (b.boundingBox.width * b.boundingBox.height) ? a : b)
        ];
      }

      for (final f in oneFace) {
        // Skip too small faces
        final faceArea = f.boundingBox.width * f.boundingBox.height;
        if (faceArea < 1000) continue;

        final baseRect = f.boundingBox;
        final inflateBy = math.min(baseRect.width, baseRect.height) * 0.1;
        final rect = baseRect.inflate(inflateBy);
        final mapped = ImageUtils.mapRectToRotation(rect, meta.size.width.toInt(), meta.size.height.toInt(), rotation);

        final size = math.min(mapped.width, mapped.height);
        final centerX = mapped.left + mapped.width / 2;
        final centerY = mapped.top + mapped.height / 2;
        final crop = Rect.fromLTWH(
          (centerX - size / 2).clamp(0.0, rgbInfo.width.toDouble() - size),
          (centerY - size / 2).clamp(0.0, rgbInfo.height.toDouble() - size),
          size.clamp(1.0, rgbInfo.width.toDouble()),
          size.clamp(1.0, rgbInfo.height.toDouble()),
        );
        final cropped = ImageUtils.cropRgb(rgbInfo.rgb, rgbInfo.width, rgbInfo.height, crop);
        final emb = await _faceNet.embedFromRgb(cropped.rgb, cropped.width, cropped.height);

        final label = _nearestLabel(_gallery, emb, threshold: 0.6);
        final cosDist = _gallery.containsKey(label) ? _cosineDistance(emb, _gallery[label]!) : double.infinity;
        results.add(MixedRecognitionResult(face: f, label: label, distance: cosDist));
      }

      if (faces.isNotEmpty) {
        final painter = FaceMixedPainter(
          results,
          meta.size,
          rotation,
          _cameraLensDirection,
          showLiveness: _livenessOn,
          showBlink: _blinkOn,
        );
        final newPaint = CustomPaint(painter: painter);
        final recognized = results.where((r) => r.label != 'Unknown').length;
        final backend = _faceNet.accelerationMode.toString().split('.').last.toUpperCase();
        final newText = 'Faces: ${results.length}, Recognized: $recognized, Backend: $backend';
        if (mounted) {
          setState(() {
            _customPaint = newPaint;
            _text = newText;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _customPaint = null;
            _text = 'No faces detected';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _customPaint = null;
          _text = 'Error: $e';
        });
      }
    }

    _isBusy = false;
  }

  String _nearestLabel(Map<String, List<double>> gallery, List<double> emb, {double threshold = 0.6}) {
    if (gallery.isEmpty) return 'Unknown';
    String best = 'Unknown';
    double bestDist = double.infinity;
    gallery.forEach((label, ref) {
      final d = _cosineDistance(emb, ref);
      if (d < bestDist) {
        bestDist = d;
        best = label;
      }
    });
    if (bestDist > threshold) return 'Unknown';
    return best;
  }

  double _cosineDistance(List<double> a, List<double> b) {
    List<double> _norm(List<double> v) {
      double s = 0.0; for (final x in v) s += x * x; final n = math.sqrt(s); if (n == 0) return v; return v.map((x) => x / n).toList();
    }
    final na = _norm(a); final nb = _norm(b);
    double dot = 0.0; for (int i = 0; i < math.min(na.length, nb.length); i++) { dot += na[i] * nb[i]; }
    return 1.0 - dot;
  }
}
