import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../services/facenet_service.dart';
import '../services/face_storage_service.dart';
import 'detector_view.dart';
import 'image_utils.dart';
import 'painters/face_recognition_painter.dart';

class FaceRecognitionView extends StatefulWidget {
  @override
  State<FaceRecognitionView> createState() => _FaceRecognitionViewState();
}

// ===== KONFIGURASI FACE RECOGNITION =====
// Kelas ini berisi semua pengaturan yang bisa disesuaikan untuk face recognition
class FaceRecognitionConfig {
  // PENGATURAN UTAMA - MUDAH DISESUAIKAN

  // 1. THRESHOLD PENGENALAN WAJAH (untuk cosine distance 0-2 range)
  // Semakin KECIL = semakin KETAT (lebih sulit mengenali)
  // Semakin BESAR = semakin LONGGAR (lebih mudah mengenali)
  // Nilai yang disarankan untuk cosine: 0.4 - 0.6
  static const double RECOGNITION_THRESHOLD = 0.6; // Cocok untuk cosine distance

  // 2. JARAK DETEKSI WAJAH
  // Semakin KECIL = bisa deteksi dari jarak LEBIH JAUH
  // Semakin BESAR = hanya deteksi dari jarak DEKAT
  // Nilai yang disarankan: 2000 (jauh) - 8000 (dekat)
  static const double MIN_FACE_AREA = 1000; // Untuk jarak lebih jauh

  // 3. TINGKAT CONFIDENCE (untuk cosine distance)
  // High confidence: wajah sangat mirip
  static const double HIGH_CONFIDENCE = 0.3; // Sangat mirip
  // Medium confidence: wajah cukup mirip
  static const double MEDIUM_CONFIDENCE = 0.45; // Cukup mirip

  // 4. SAFETY THRESHOLD
  // Batas aman untuk mencegah false positive
  static const double SAFETY_THRESHOLD = 0.55;

  // 5. EXPAND PERCENTAGE (untuk area deteksi yang lebih luas)
  static const double EXPAND_PERCENTAGE = 0.3; // 30% expansion

  // 6. ANGLE GATING (derajat)
  // Maksimum kemiringan kepala yang diizinkan agar kualitas tetap baik
  static const double MAX_YAW = 25.0;   // Kiri/kanan (Y)
  static const double MAX_ROLL = 20.0;  // Miring samping (Z)
  static const double MAX_PITCH = 25.0; // Atas/bawah (X)

  // PANDUAN PENGATURAN:
  // - Untuk jarak lebih jauh: kurangi MIN_FACE_AREA ke 2000-2500
  // - Untuk pengenalan lebih sensitif: naikkan RECOGNITION_THRESHOLD ke 1.5-1.6
  // - Untuk pengenalan lebih ketat: turunkan RECOGNITION_THRESHOLD ke 1.2-1.3

  // PRESET KONFIGURASI SIAP PAKAI:

  // Preset untuk jarak jauh (deteksi dari jauh)
  static void setLongDistanceMode() {
    // MIN_FACE_AREA = 2000; // Tidak bisa diubah karena const
    // Gunakan: FaceRecognitionConfig.MIN_FACE_AREA = 2000 di kode
  }

  // Preset untuk akurasi tinggi (lebih ketat)
  static void setHighAccuracyMode() {
    // RECOGNITION_THRESHOLD = 1.2;
    // Gunakan: FaceRecognitionConfig.RECOGNITION_THRESHOLD = 1.2 di kode
  }

  // Preset untuk deteksi mudah (lebih longgar)
  static void setEasyDetectionMode() {
    // RECOGNITION_THRESHOLD = 1.6;
    // Gunakan: FaceRecognitionConfig.RECOGNITION_THRESHOLD = 1.6 di kode
  }

  // Fungsi untuk mendapatkan info konfigurasi saat ini
  static String getCurrentConfig() {
    return '''
=== KONFIGURASI SAAT INI ===
Threshold: $RECOGNITION_THRESHOLD
Min Face Area: $MIN_FACE_AREA
High Confidence: < $HIGH_CONFIDENCE
Medium Confidence: $HIGH_CONFIDENCE - $MEDIUM_CONFIDENCE
Safety Threshold: $SAFETY_THRESHOLD
Max Yaw: $MAX_YAW, Max Roll: $MAX_ROLL, Max Pitch: $MAX_PITCH
========================''';
  }
}
// ==========================================

class _FaceRecognitionViewState extends State<FaceRecognitionView> {
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions());
  final FaceNetService _faceNet = FaceNetService();

  bool _canProcess = true;
  bool _isBusy = false;
  bool _ready = false;
  CustomPaint? _customPaint;
  String? _text;
  var _cameraLensDirection = CameraLensDirection.front;

  // Gallery: label -> embedding (support for multiple samples per person)
  final Map<String, List<double>> _gallery = {};

  // Memory optimization: frame skipping and caching
  int _frameCount = 0;
  static const int _frameSkipInterval = 3; // Process every 3rd frame
  DateTime _lastProcessTime = DateTime.now();
  static const int _minProcessInterval = 200; // Minimum 200ms between processing

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _loadRegisteredFacesFromStorage() async {
    try {
      final loadedFaces = FaceStorageService.getAllFaceEmbeddings();

      _gallery.clear(); // Clear any existing data
      _gallery.addAll(loadedFaces);

      print('Loaded ${loadedFaces.length} registered faces from Hive storage');
      print('Registered faces: ${loadedFaces.keys.toList()}');
    } catch (e) {
      print('Error loading registered faces: $e');
      _gallery.clear();
    }
  }

  Future<void> _init() async {
    try {
      print('Loading FaceNet model...');
      await _faceNet.loadModel();
      print('FaceNet model loaded successfully');

      // Only load registered faces from storage, no assets
      await _loadRegisteredFacesFromStorage();
      print('Gallery loaded with ${_gallery.length} registered faces: ${_gallery.keys.toList()}');
      print(FaceRecognitionConfig.getCurrentConfig());

      _ready = true;
      _text = _gallery.isEmpty
          ? 'Ready - No registered faces. Please register faces first.'
          : 'Ready - Gallery: ${_gallery.length} registered faces loaded. Deteksi jarak jauh: ON (min area: ${FaceRecognitionConfig.MIN_FACE_AREA})';
    } catch (e) {
      print('Init error: $e');
      _text = 'Model load error: $e';
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _canProcess = false;
    _faceDetector.close();
    _faceNet.close();

    // Clean up image processing buffers
    ImageUtils.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        appBar: AppBar(title: Text('Face Recognition')),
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

    return DetectorView(
      title: 'Face Recognition',
      customPaint: _customPaint,
      text: _text,
      onImage: (_) {}, // we use onImageWithCameraImage
      onImageWithCameraImage: _processImageWithCamera,
      initialCameraLensDirection: _cameraLensDirection,
      onCameraLensDirectionChanged: (value) => _cameraLensDirection = value,
    );
  }





  Future<void> _processImageWithCamera(InputImage inputImage, CameraImage cameraImage) async {
    if (!_canProcess || !_ready || !_faceNet.isLoaded) return;
    if (_isBusy) return;

    // Memory optimization: skip frames to reduce processing load
    _frameCount++;
    final now = DateTime.now();
    final timeSinceLastProcess = now.difference(_lastProcessTime).inMilliseconds;

    if (_frameCount % _frameSkipInterval != 0 || timeSinceLastProcess < _minProcessInterval) {
      return; // Skip this frame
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

      final List<RecognitionResult> results = [];
      // Only keep a single face (largest) if multiple detected
      List<Face> oneFace = faces;
      if (faces.length > 1) {
        oneFace = [
          faces.reduce((a, b) =>
              (a.boundingBox.width * a.boundingBox.height) >= (b.boundingBox.width * b.boundingBox.height) ? a : b)
        ];
      }
      for (final f in oneFace) {
        // Angle gating menggunakan Euler angles dari ML Kit
        final yaw = f.headEulerAngleY ?? 0.0;   // kiri/kanan
        final roll = f.headEulerAngleZ ?? 0.0;  // miring samping
        final pitch = f.headEulerAngleX ?? 0.0; // atas/bawah
        if (yaw.abs() > FaceRecognitionConfig.MAX_YAW ||
            roll.abs() > FaceRecognitionConfig.MAX_ROLL ||
            pitch.abs() > FaceRecognitionConfig.MAX_PITCH) {
          // Skip wajah dengan kemiringan berlebihan
          print('Face skipped due to angle (yaw=$yaw, roll=$roll, pitch=$pitch)');
          continue;
        }

        final baseRect = f.boundingBox;
        final inflateBy = math.min(baseRect.width, baseRect.height) * 0.1;
        final rect = baseRect.inflate(inflateBy);
        // Map rect to rotated RGB coordinate space
        final mapped = ImageUtils.mapRectToRotation(rect, meta.size.width.toInt(), meta.size.height.toInt(), rotation);

        // Ensure square crop to prevent stretching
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
        final emb = await _faceNet.embedFromRgb(
            cropped.rgb, cropped.width, cropped.height);
        // Validasi kualitas wajah berdasarkan ukuran
        final faceArea = f.boundingBox.width * f.boundingBox.height;
        if (faceArea < FaceRecognitionConfig.MIN_FACE_AREA) {
          // Skip wajah yang terlalu kecil
          print(
              'Face too small (area: $faceArea, min: ${FaceRecognitionConfig.MIN_FACE_AREA}), skipping...');
          continue;
        }

        final label = _gallery.nearestLabel(
          emb,
          threshold: FaceRecognitionConfig.RECOGNITION_THRESHOLD,
        );
        // Use cosine distance consistently for label, distance and confidence
        final cosDist = _gallery.containsKey(label)
            ? _cosineDistance(emb, _gallery[label]!)
            : double.infinity;
        final confidence = cosDist.isFinite &&
                cosDist <= FaceRecognitionConfig.RECOGNITION_THRESHOLD
            ? (((FaceRecognitionConfig.RECOGNITION_THRESHOLD - cosDist) /
                        FaceRecognitionConfig.RECOGNITION_THRESHOLD) *
                    100)
                .clamp(0, 100)
                .round()
            : 0;

        print(
            'Face detected - Label: $label, Distance: $cosDist, Confidence: $confidence%, Face area: $faceArea');
        results
            .add(RecognitionResult(face: f, label: label, distance: cosDist));
      }

      if (oneFace.isNotEmpty) {
        final newPainter = FaceRecognitionPainter(
          results,
          meta.size,
          rotation,
          _cameraLensDirection,
        );
        // Build text
        final recognizedFaces = results.where((r) => r.label != 'Unknown').length;
        final totalFaces = results.length;
        final backend = _faceNet.accelerationMode.toString().split('.').last.toUpperCase();
        String newText = 'Faces: $totalFaces, Recognized: $recognizedFaces, Backend: $backend';
        if (recognizedFaces > 0) {
          final names = results
              .where((r) => r.label != 'Unknown')
              .map((r) => '${r.label} (${(100 - r.distance * 50).round()}%)')
              .join(', ');
          newText = '$newText\n$names';
        }
        if (mounted) {
          setState(() {
            _customPaint = CustomPaint(painter: newPainter);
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
      // Handle memory errors gracefully
      if (e.toString().contains('OutOfMemoryError') || e.toString().contains('allocation')) {
        _text = 'Memory error: Reducing processing load...';
        // Skip a few frames to reduce memory pressure
        await Future.delayed(const Duration(milliseconds: 500));
      } else {
        _text = 'Processing error: $e';
      }
      if (mounted) {
        setState(() {
          _customPaint = null;
        });
      }
    }

    _isBusy = false;
  }


}







extension on Map<String, List<double>> {
  String nearestLabel(List<double> emb,
      {double threshold = FaceRecognitionConfig.RECOGNITION_THRESHOLD}) {
    if (isEmpty) {
      print('Gallery is empty, returning Unknown');
      return 'Unknown';
    }

    String bestLabel = 'Unknown';
    double bestDist = double.infinity;
    print('Matching against ${length} gallery entries:');
    forEach((label, ref) {
      final d = _cosineDistance(emb, ref);
      print('  $label: cosine distance = $d');
      if (d < bestDist) {
        bestDist = d;
        bestLabel = label;
      }
    });

    // Multiple threshold system untuk precision yang lebih baik
    String confidenceLevel;
    if (bestDist <= FaceRecognitionConfig.HIGH_CONFIDENCE) {
      confidenceLevel = 'High';
    } else if (bestDist <= FaceRecognitionConfig.MEDIUM_CONFIDENCE) {
      confidenceLevel = 'Medium';
    } else if (bestDist <= threshold) {
      confidenceLevel = 'Low';
    } else {
      confidenceLevel = 'None';
      bestLabel = 'Unknown';
    }

    print(
        'Best match: $bestLabel (distance: $bestDist, confidence: $confidenceLevel, threshold: $threshold)');

    if (bestDist > threshold) {
      print('Distance exceeds threshold, returning Unknown');
      return 'Unknown';
    }

    // Tambahan validasi: jika confidence rendah, return Unknown
    if (bestDist > FaceRecognitionConfig.SAFETY_THRESHOLD) {
      print('Low confidence match, returning Unknown for safety');
      return 'Unknown';
    }

    return bestLabel;
  }
}

// Normalize embedding vector to unit length
List<double> _normalizeEmbedding(List<double> embedding) {
  double norm = 0.0;
  for (double val in embedding) {
    norm += val * val;
  }
  norm = math.sqrt(norm);

  if (norm == 0.0) return embedding;

  return embedding.map((val) => val / norm).toList();
}

// Calculate cosine distance (better for face recognition)
double _cosineDistance(List<double> a, List<double> b) {
  // Normalize both embeddings
  final normA = _normalizeEmbedding(a);
  final normB = _normalizeEmbedding(b);

  double dotProduct = 0.0;
  for (int i = 0; i < math.min(normA.length, normB.length); i++) {
    dotProduct += normA[i] * normB[i];
  }

  // Cosine distance = 1 - cosine similarity
  // Range: 0 (identical) to 2 (opposite)
  return 1.0 - dotProduct;
}

// Fallback L2 distance for compatibility
// double _l2(List<double> a, List<double> b) {
//   double s = 0.0;
//   for (int i = 0; i < math.min(a.length, b.length); i++) {
//     final d = a[i] - b[i];
//     s += d * d;
//   }
//   return math.sqrt(s);
// }
