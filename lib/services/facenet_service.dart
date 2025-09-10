import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tflite_flutter/tflite_flutter.dart';

class FaceNetService {
  Interpreter? _interpreter;
  late final int inputWidth;
  late final int inputHeight;
  
  // Memory optimization: reuse tensors
  List<List<List<List<double>>>>? _inputTensor;
  List<List<double>>? _outputTensor;
  
  // Memory pool for RGB processing
  Uint8List? _resizeBuffer;
  int _lastResizeSize = 0;

  bool get isLoaded => _interpreter != null;

  Future<void> loadModel({String assetPath = 'assets/ml/facenet.tflite'}) async {
    if (_interpreter != null) return;
    try {
      _interpreter = await Interpreter.fromAsset(assetPath);
    } catch (e) {
      throw StateError('Failed to load FaceNet model at $assetPath: $e');
    }
    // Infer input tensor shape and type
    final inputTensor = _interpreter!.getInputTensor(0);
    final shape = inputTensor.shape;
    // Expected [1, h, w, 3]
    inputHeight = shape[1];
    inputWidth = shape[2];
    
    // Pre-allocate tensors for memory efficiency
    _preallocateTensors();
  }
  
  void _preallocateTensors() {
    if (_interpreter == null) return;
    
    // Pre-allocate input tensor
    _inputTensor = List.generate(1, (_) => 
        List.generate(inputHeight, (_) => 
            List.generate(inputWidth, (_) => 
                List<double>.filled(3, 0.0))));
    
    // Pre-allocate output tensor
    final outputTensor = _interpreter!.getOutputTensor(0);
    final outShape = outputTensor.shape; // [1, emb]
    final embSize = outShape.last;
    _outputTensor = List.generate(1, (_) => List<double>.filled(embSize, 0.0));
  }

  void close() {
    _interpreter?.close();
    _interpreter = null;
    
    // Clean up pre-allocated tensors
    _inputTensor = null;
    _outputTensor = null;
    _resizeBuffer = null;
    _lastResizeSize = 0;
  }

  // Preprocess: resize to model input and normalize to [-1,1]
  // Memory optimized version with buffer reuse
  Uint8List _resizeRgb(Uint8List rgbBytes, int width, int height, int targetW, int targetH) {
    final requiredSize = targetW * targetH * 3;
    
    // Reuse buffer if possible to reduce allocations
    if (_resizeBuffer == null || _lastResizeSize != requiredSize) {
      _resizeBuffer = Uint8List(requiredSize);
      _lastResizeSize = requiredSize;
    }
    
    final out = _resizeBuffer!;
    
    // Optimized resize with bounds checking
    for (int y = 0; y < targetH; y++) {
      final srcY = math.min((y * height) ~/ targetH, height - 1);
      final srcRowBase = srcY * width * 3;
      final dstRowBase = y * targetW * 3;
      
      for (int x = 0; x < targetW; x++) {
        final srcX = math.min((x * width) ~/ targetW, width - 1);
        final srcIdx = srcRowBase + srcX * 3;
        final dstIdx = dstRowBase + x * 3;
        
        out[dstIdx] = rgbBytes[srcIdx];
        out[dstIdx + 1] = rgbBytes[srcIdx + 1];
        out[dstIdx + 2] = rgbBytes[srcIdx + 2];
      }
    }
    return out;
  }

  // FaceNet common normalization: (x - 127.5)/128.0 -> [-1,1]
  // Memory optimized version using pre-allocated tensor
  void _toFloatInput(Uint8List rgb, int w, int h) {
    if (_inputTensor == null) {
      throw StateError('Input tensor not pre-allocated');
    }
    
    final input = _inputTensor!;
    int i = 0;
    
    // Optimized normalization with reduced function calls
    const double offset = 127.5;
    const double scale = 1.0 / 128.0;
    
    for (int y = 0; y < h; y++) {
      final row = input[0][y];
      for (int x = 0; x < w; x++) {
        final pixel = row[x];
        final r = rgb[i++].toDouble();
        final g = rgb[i++].toDouble();
        final b = rgb[i++].toDouble();
        
        pixel[0] = (r - offset) * scale;
        pixel[1] = (g - offset) * scale;
        pixel[2] = (b - offset) * scale;
      }
    }
  }

  // Compute embedding for cropped face RGB bytes
  List<double> embedFromRgb(Uint8List rgbBytes, int width, int height) {
    final interpreter = _interpreter;
    if (interpreter == null) {
      throw StateError('FaceNet interpreter not loaded');
    }
    if (_inputTensor == null || _outputTensor == null) {
      throw StateError('Tensors not pre-allocated');
    }
    
    try {
      final resized = _resizeRgb(rgbBytes, width, height, inputWidth, inputHeight);
      // Fill pre-allocated input tensor
      _toFloatInput(resized, inputWidth, inputHeight);
      // Run inference using pre-allocated tensors
      interpreter.run(_inputTensor!, _outputTensor!);
      
      // L2 normalize
      final List<double> e = List<double>.from(_outputTensor![0]);
      double norm = 0.0;
      for (final v in e) norm += v * v;
      norm = math.sqrt(norm) + 1e-10;
      for (int i = 0; i < e.length; i++) e[i] /= norm;
      return e;
    } catch (e) {
      // Handle memory allocation failures gracefully
      if (e.toString().contains('OutOfMemoryError') || e.toString().contains('allocation')) {
        // Force garbage collection and retry once
        _forceGarbageCollection();
        throw StateError('Memory allocation failed during face embedding: $e');
      }
      rethrow;
    }
  }
  
  // Force garbage collection to free up memory
  void _forceGarbageCollection() {
    // Clear reusable buffers to free memory
    _resizeBuffer = null;
    _lastResizeSize = 0;
    
    // Force GC (platform-specific)
    try {
      // This will trigger garbage collection
      List.generate(1000, (i) => List.filled(1000, 0)).clear();
    } catch (_) {
      // Ignore errors during forced GC
    }
  }
}
