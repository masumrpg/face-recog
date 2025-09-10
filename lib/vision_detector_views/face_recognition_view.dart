import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../services/facenet_service.dart';
import 'detector_view.dart';
import 'image_utils.dart';
import 'painters/face_recognition_painter.dart';

class FaceRecognitionView extends StatefulWidget {
  @override
  State<FaceRecognitionView> createState() => _FaceRecognitionViewState();
}

class _FaceRecognitionViewState extends State<FaceRecognitionView> {
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions());
  final FaceNetService _faceNet = FaceNetService();

  bool _canProcess = true;
  bool _isBusy = false;
  bool _ready = false;
  CustomPaint? _customPaint;
  String? _text;
  var _cameraLensDirection = CameraLensDirection.front;

  // Gallery: label -> embedding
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

  Future<void> _init() async {
    try {
      print('Loading FaceNet model...');
      await _faceNet.loadModel();
      print('FaceNet model loaded successfully');
      
      print('Building gallery from assets...');
      await _buildGalleryFromAssets('assets/images/');
      print('Gallery built with ${_gallery.length} entries: ${_gallery.keys.toList()}');
      
      _ready = true;
      _text = 'Ready - Gallery: ${_gallery.length} faces loaded';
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
    return DetectorView(
      title: 'Face Recognition',
      customPaint: _ready ? _customPaint : null,
      text: _text,
      onImage: (_) {}, // we use onImageWithCameraImage
      onImageWithCameraImage: _processImageWithCamera,
      initialCameraLensDirection: _cameraLensDirection,
      onCameraLensDirectionChanged: (value) => _cameraLensDirection = value,
    );
  }

  Future<void> _buildGalleryFromAssets(String prefix) async {
    if (!_faceNet.isLoaded) return;
    final assets = await _assetImagesUnder(prefix);
    print('Loading gallery from assets: ${assets.length} images found');
    
    for (final path in assets) {
      try {
        print('Processing: $path');
        final bytes = await rootBundle.load(path);
        final file = await bytes.buffer.asUint8List().writeToTemp(p.basename(path));
        final input = InputImage.fromFilePath(file.path);
        final faces = await _faceDetector.processImage(input);
        
        if (faces.isEmpty) {
          print('No faces found in: $path');
          continue;
        }
        
        print('Found ${faces.length} faces in: $path');
        faces.sort((a, b) =>
            (b.boundingBox.width * b.boundingBox.height).compareTo(a.boundingBox.width * a.boundingBox.height));
        final face = faces.first;
        final imgBytes = await File(file.path).readAsBytes();
        final decoded = await _decodeUiImage(imgBytes);
        final baseRect = face.boundingBox;
        final inflateBy = math.min(baseRect.width, baseRect.height) * 0.1;
        final rect = baseRect.inflate(inflateBy);
        final cropRect = Rect.fromLTWH(
          rect.left.clamp(0.0, decoded.width.toDouble()),
          rect.top.clamp(0.0, decoded.height.toDouble()),
          (rect.width).clamp(1.0, decoded.width.toDouble()),
          (rect.height).clamp(1.0, decoded.height.toDouble()),
        );
        final rgb = await _cropUiImageToRgb(decoded, cropRect);
        List<double> emb;
        try {
          emb = _faceNet.embedFromRgb(rgb.rgb, rgb.width, rgb.height);
        } catch (e) {
          print('FaceNet error for $path: $e');
          _text = 'FaceNet not ready: $e';
          break;
        }
        final label = path.fileStem();
        _gallery[label] = emb;
        print('Successfully added to gallery: $label');
      } catch (e) {
        print('Error processing $path: $e');
      }
    }
  }

  Future<RgbImage> _cropUiImageToRgb(ui.Image image, Rect crop) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final src = ui.Rect.fromLTWH(crop.left, crop.top, crop.width, crop.height);
    final dst = ui.Rect.fromLTWH(0, 0, crop.width, crop.height);
    final paint = Paint();
    canvas.drawImageRect(image, src, dst, paint);
    final picture = recorder.endRecording();
    final img = await picture.toImage(dst.width.toInt(), dst.height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = byteData!.buffer.asUint8List();
    final rgb = Uint8List(img.width * img.height * 3);
    int o = 0;
    for (int i = 0; i < rgba.length; i += 4) {
      rgb[o++] = rgba[i];
      rgb[o++] = rgba[i + 1];
      rgb[o++] = rgba[i + 2];
    }
    return RgbImage(rgb, img.width, img.height);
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
    setState(() => _text = '');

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
      for (final f in faces) {
        final baseRect = f.boundingBox;
        final inflateBy = math.min(baseRect.width, baseRect.height) * 0.1;
        final rect = baseRect.inflate(inflateBy);
        // Map rect to rotated RGB coordinate space
        final mapped = ImageUtils.mapRectToRotation(rect, meta.size.width.toInt(), meta.size.height.toInt(), rotation);
        final crop = Rect.fromLTWH(
          mapped.left.clamp(0.0, rgbInfo.width.toDouble()),
          mapped.top.clamp(0.0, rgbInfo.height.toDouble()),
          mapped.width.clamp(1.0, rgbInfo.width.toDouble()),
          mapped.height.clamp(1.0, rgbInfo.height.toDouble()),
        );
        final cropped = ImageUtils.cropRgb(rgbInfo.rgb, rgbInfo.width, rgbInfo.height, crop);
        final emb = _faceNet.embedFromRgb(cropped.rgb, cropped.width, cropped.height);
        final label = _gallery.nearestLabel(emb, threshold: 1.5);
        final dist = _gallery.containsKey(label) ? _l2(emb, _gallery[label]!) : double.infinity;
        print('Face detected - Label: $label, Distance: $dist, Gallery size: ${_gallery.length}');
        results.add(RecognitionResult(face: f, label: label, distance: dist));
      }

      if (faces.isNotEmpty) {
        _customPaint = CustomPaint(
          painter: FaceRecognitionPainter(
            results,
            meta.size,
            rotation,
            _cameraLensDirection,
          ),
        );
      } else {
        _customPaint = null;
        _text = 'No faces';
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
      _customPaint = null;
    }

    _isBusy = false;
    if (mounted) setState(() {});
  }

  Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }
}

Future<List<String>> _assetImagesUnder(String prefix) async {
  final manifestContent = await rootBundle.loadString('AssetManifest.json');
  final Map<String, dynamic> manifestMap = json.decode(manifestContent);
  final keys = manifestMap.keys
      .where((k) => k.startsWith(prefix))
      .where((k) => k.endsWith('.jpg') || k.endsWith('.jpeg') || k.endsWith('.png') || k.endsWith('.webp'))
      // Filter hanya gambar wajah yang relevan
      .where((k) => k.contains('face') || k.contains('masum') || k.contains('friends'))
      .toList();
  keys.sort();
  print('Filtered face images: $keys');
  return keys;
}

extension on String {
  String fileStem() {
    final base = p.basename(this);
    final i = base.lastIndexOf('.');
    return i == -1 ? base : base.substring(0, i);
  }
}

extension on Uint8List {
  Future<File> writeToTemp(String filename) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, filename));
    await file.writeAsBytes(this, flush: true);
    return file;
  }
}


 


extension on Map<String, List<double>> {
  String nearestLabel(List<double> emb, {double threshold = 1.5}) {
    if (isEmpty) {
      print('Gallery is empty, returning Unknown');
      return 'Unknown';
    }
    
    String bestLabel = 'Unknown';
    double bestDist = double.infinity;
    print('Matching against ${length} gallery entries:');
    forEach((label, ref) {
      final d = _l2(emb, ref);
      print('  $label: distance = $d');
      if (d < bestDist) {
        bestDist = d;
        bestLabel = label;
      }
    });
    print('Best match: $bestLabel (distance: $bestDist, threshold: $threshold)');
    if (bestDist > threshold) {
      print('Distance exceeds threshold, returning Unknown');
      return 'Unknown';
    }
    return bestLabel;
  }
}

double _l2(List<double> a, List<double> b) {
  double s = 0.0;
  for (int i = 0; i < math.min(a.length, b.length); i++) {
    final d = a[i] - b[i];
    s += d * d;
  }
  return math.sqrt(s);
}
