import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../services/facenet_service.dart';
import '../services/face_storage_service.dart';
import 'detector_view.dart';
import 'image_utils.dart';
import 'painters/face_liveness_painter.dart';

class FaceFullscreenLivenessView extends StatefulWidget {
  @override
  State<FaceFullscreenLivenessView> createState() => _FaceFullscreenLivenessViewState();
}

class _FaceFullscreenLivenessViewState extends State<FaceFullscreenLivenessView> {
  late FaceDetector _faceDetector;
  final FaceNetService _faceNet = FaceNetService();

  bool _canProcess = true;
  bool _isBusy = false;
  bool _ready = false;
  CustomPaint? _customPaint;
  String? _text;
  var _cameraLensDirection = CameraLensDirection.front;

  // Liveness detection steps
  int _currentStep = 1; // 1: Blink detection, 2: Mouth open detection
  bool _faceRecognized = false;
  bool _blinkDetected = false;
  bool _mouthOpenDetected = false;
  String _recognizedName = '';
  double _progress = 0.0;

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
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: true,
        enableLandmarks: true,
        performanceMode: FaceDetectorMode.accurate,
        enableClassification: true,
      ),
    );
  }

  @override
  void dispose() {
    _canProcess = false;
    _faceDetector.close();
    _faceNet.close();
    ImageUtils.dispose();
    super.dispose();
  }

  void _resetLivenessTest() {
    setState(() {
      _currentStep = 1;
      _faceRecognized = false;
      _blinkDetected = false;
      _mouthOpenDetected = false;
      _recognizedName = '';
      _progress = 0.0;
      _text = 'Mulai tes liveness - Langkah 1: Kedipkan mata';
    });
  }

  String _getInstructionText() {
    if (!_faceRecognized) {
      return 'Posisikan Wajah';
    } else if (_currentStep == 1 && !_blinkDetected) {
      return 'Kedip Mata';
    } else if (_currentStep == 2 && !_mouthOpenDetected) {
      return 'Buka Mulut';
    } else {
      return 'Selesai!';
    }
  }

  void _navigateToResult() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LivenessResultScreen(
          recognizedName: _recognizedName,
          blinkDetected: _blinkDetected,
          mouthOpenDetected: _mouthOpenDetected,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(title: Text('Fullscreen Liveness Detection')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(_text ?? 'Loading...'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          // Full screen camera view
          DetectorView(
            title: 'Fullscreen Liveness Detection',
            customPaint: _customPaint,
            onImage: (_) {}, // use onImageWithCameraImage
            onImageWithCameraImage: _processImageWithCamera,
            initialCameraLensDirection: _cameraLensDirection,
            onCameraLensDirectionChanged: (v) => _cameraLensDirection = v,
          ),

          // Circle overlay with transparent background
          Container(
            width: double.infinity,
            height: double.infinity,
            child: CustomPaint(
              painter: CircleOverlayPainter(
                progress: _progress,
              ),
            ),
          ),

          // Top instruction text
          Positioned(
            top: MediaQuery.of(context).padding.top + 20,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              margin: EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha:  0.7),
                borderRadius: BorderRadius.circular(25),
              ),
              child: Text(
                _getInstructionText(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),

          // Bottom info text
          if (_text != null)
            Positioned(
              bottom: 120,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                margin: EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha:  0.7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _text!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
              ),
            ),

          // Reset button
          Positioned(
            bottom: 40,
            left: 20,
            child: FloatingActionButton.extended(
              heroTag: Object(),
              backgroundColor: Colors.black.withValues(alpha: 0.7),
              onPressed: _resetLivenessTest,
              icon: Icon(Icons.refresh, color: Colors.white),
              label: Text('Reset', style: TextStyle(color: Colors.white)),
            ),
          ),

          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 10,
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(
                Icons.arrow_back,
                color: Colors.white,
                size: 28,
              ),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha:  0.5),
              ),
            ),
          ),
        ],
      ),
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

      if (faces.isNotEmpty) {
        // Pilih wajah terbesar
        final face = faces.reduce((a, b) =>
            (a.boundingBox.width * a.boundingBox.height) >= (b.boundingBox.width * b.boundingBox.height) ? a : b);

        // Skip too small faces
        final faceArea = face.boundingBox.width * face.boundingBox.height;
        if (faceArea < 1000) {
          _isBusy = false;
          return;
        }

        // Face recognition
        final baseRect = face.boundingBox;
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
        final isRecognized = label != 'Unknown';

        if (isRecognized && !_faceRecognized) {
          _faceRecognized = true;
          _recognizedName = label;
          _progress = 0.25; // 25% when face is recognized
        }

        // Liveness detection logic
        if (_faceRecognized) {
          if (_currentStep == 1) {
            // Step 1: Blink detection
            final eyesOpen = _areEyesOpen(face);
            if (!eyesOpen && !_blinkDetected) {
              _blinkDetected = true;
              _progress = 0.5; // 50% when blink detected
              _currentStep = 2;
              _text = 'Bagus! Sekarang buka mulut Anda';
            } else if (!_blinkDetected) {
              _text = 'Wajah dikenali: $_recognizedName\nKedipkan mata Anda';
            }
          } else if (_currentStep == 2) {
            // Step 2: Mouth open detection
            final mouthOpen = _isMouthOpen(face);
            if (mouthOpen && !_mouthOpenDetected) {
              _mouthOpenDetected = true;
              _progress = 1.0; // 100% when mouth open detected
              _text = 'Liveness test berhasil! Absensi berhasil.';

              // Navigate to result after 2 seconds
              Future.delayed(Duration(seconds: 2), () {
                if (mounted) {
                  _navigateToResult();
                }
              });
            } else if (!_mouthOpenDetected) {
              _text = 'Wajah dikenali: $_recognizedName\nBuka mulut Anda';
            }
          }
        } else {
          _text = 'Wajah tidak dikenali. Silakan daftar terlebih dahulu.';
          _progress = 0.0;
        }

        final painter = FaceLivenessPainter(
          face,
          label,
          meta.size,
          rotation,
          _cameraLensDirection,
          currentStep: _currentStep,
          faceRecognized: _faceRecognized,
          blinkDetected: _blinkDetected,
          mouthOpenDetected: _mouthOpenDetected,
        );
        final newPaint = CustomPaint(painter: painter);

        if (mounted) {
          setState(() {
            _customPaint = newPaint;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _customPaint = null;
            _text = 'Tidak ada wajah terdeteksi';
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

  bool _areEyesOpen(Face face) {
    final l = face.leftEyeOpenProbability;
    final r = face.rightEyeOpenProbability;
    if (l == null || r == null) return true;
    const double th = 0.3;
    return (l > th) && (r > th);
  }

  bool _isMouthOpen(Face face) {
    final upper = face.contours[FaceContourType.upperLipBottom]?.points;
    final lower = face.contours[FaceContourType.lowerLipTop]?.points;
    if (upper != null && upper.isNotEmpty && lower != null && lower.isNotEmpty) {
      final double upperAvgY = upper.map((e) => e.y.toDouble()).reduce((a, b) => a + b) / upper.length;
      final double lowerAvgY = lower.map((e) => e.y.toDouble()).reduce((a, b) => a + b) / lower.length;
      final double gapPx = (lowerAvgY - upperAvgY).abs();
      final double ratio = gapPx / face.boundingBox.height.max(1.0);
      return ratio > 0.03;
    }

    final bottom = face.landmarks[FaceLandmarkType.bottomMouth]?.position;
    final left = face.landmarks[FaceLandmarkType.leftMouth]?.position;
    final right = face.landmarks[FaceLandmarkType.rightMouth]?.position;
    if (bottom != null && left != null && right != null) {
      final double topAvgY = (left.y + right.y) / 2.0;
      final double gapPx = (bottom.y - topAvgY).abs();
      final double ratio = gapPx / face.boundingBox.height.max(1.0);
      return ratio > 0.04;
    }
    return false;
  }
}

// Circle Overlay Painter
class CircleOverlayPainter extends CustomPainter {
  final double progress;

  CircleOverlayPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.45;

    // Create a path for the overlay with a hole in the center
    final overlayPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;

    // Draw semi-transparent overlay
    final overlayPaint = Paint()
      ..color = Colors.black.withValues(alpha:  0.5);

    canvas.drawPath(overlayPath, overlayPaint);

    // Draw progress circle
    final progressPaint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round;

    final progressRect = Rect.fromCircle(center: center, radius: radius + 10);
    final sweepAngle = 2 * math.pi * progress;

    canvas.drawArc(
      progressRect,
      -math.pi / 2, // Start from top
      sweepAngle,
      false,
      progressPaint,
    );

    // Draw circle border
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    canvas.drawCircle(center, radius, borderPaint);
  }

  @override
  bool shouldRepaint(CircleOverlayPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

// Result Screen (reuse from original)
class LivenessResultScreen extends StatelessWidget {
  final String recognizedName;
  final bool blinkDetected;
  final bool mouthOpenDetected;

  const LivenessResultScreen({
    Key? key,
    required this.recognizedName,
    required this.blinkDetected,
    required this.mouthOpenDetected,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bool success = blinkDetected && mouthOpenDetected;

    return Scaffold(
      appBar: AppBar(
        title: Text('Hasil Liveness Test'),
        backgroundColor: success ? Colors.green : Colors.red,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                success ? Icons.check_circle : Icons.error,
                size: 100,
                color: success ? Colors.green : Colors.red,
              ),
              SizedBox(height: 24),
              Text(
                success ? 'Absensi Berhasil!' : 'Absensi Gagal',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: success ? Colors.green : Colors.red,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Nama: $recognizedName',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 24),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      'Status Liveness Test:',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          blinkDetected ? Icons.check : Icons.close,
                          color: blinkDetected ? Colors.green : Colors.red,
                        ),
                        SizedBox(width: 8),
                        Text('Kedipan Mata: ${blinkDetected ? "Berhasil" : "Gagal"}'),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          mouthOpenDetected ? Icons.check : Icons.close,
                          color: mouthOpenDetected ? Colors.green : Colors.red,
                        ),
                        SizedBox(width: 8),
                        Text('Buka Mulut: ${mouthOpenDetected ? "Berhasil" : "Gagal"}'),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                ),
                child: Text('Kembali ke Menu Utama'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on double {
  double max(double other) => this > other ? this : other;
}