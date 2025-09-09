import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tflite_flutter/tflite_flutter.dart';

class FaceNetService {
  Interpreter? _interpreter;
  late final int inputWidth;
  late final int inputHeight;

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
  }

  void close() {
    _interpreter?.close();
    _interpreter = null;
  }

  // Preprocess: resize to model input and normalize to [-1,1]
  Uint8List _resizeRgb(Uint8List rgbBytes, int width, int height, int targetW, int targetH) {
    // rgbBytes length = width*height*3
    final Uint8List out = Uint8List(targetW * targetH * 3);
    for (int y = 0; y < targetH; y++) {
      final srcY = (y * height) ~/ targetH;
      for (int x = 0; x < targetW; x++) {
        final srcX = (x * width) ~/ targetW;
        final srcIdx = (srcY * width + srcX) * 3;
        final dstIdx = (y * targetW + x) * 3;
        out[dstIdx] = rgbBytes[srcIdx];
        out[dstIdx + 1] = rgbBytes[srcIdx + 1];
        out[dstIdx + 2] = rgbBytes[srcIdx + 2];
      }
    }
    return out;
  }

  // FaceNet common normalization: (x - 127.5)/128.0 -> [-1,1]
  List<List<List<List<double>>>> _toFloatInput(Uint8List rgb, int w, int h) {
    final List<List<List<List<double>>>> input =
        List.generate(1, (_) => List.generate(h, (_) => List.generate(w, (_) => List<double>.filled(3, 0.0))));
    int i = 0;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final r = rgb[i++].toDouble();
        final g = rgb[i++].toDouble();
        final b = rgb[i++].toDouble();
        input[0][y][x][0] = (r - 127.5) / 128.0;
        input[0][y][x][1] = (g - 127.5) / 128.0;
        input[0][y][x][2] = (b - 127.5) / 128.0;
      }
    }
    return input;
  }

  // Compute embedding for cropped face RGB bytes
  List<double> embedFromRgb(Uint8List rgbBytes, int width, int height) {
    final interpreter = _interpreter;
    if (interpreter == null) {
      throw StateError('FaceNet interpreter not loaded');
    }
    final resized = _resizeRgb(rgbBytes, width, height, inputWidth, inputHeight);
    final input = _toFloatInput(resized, inputWidth, inputHeight);
    final outputTensor = interpreter.getOutputTensor(0);
    final outShape = outputTensor.shape; // [1, emb]
    final embSize = outShape.last;
    final output = List<List<double>>.generate(1, (_) => List<double>.filled(embSize, 0.0));
    interpreter.run(input, output);
    // L2 normalize
    final List<double> e = output[0];
    double norm = 0.0;
    for (final v in e) norm += v * v;
    norm = math.sqrt(norm) + 1e-10;
    for (int i = 0; i < e.length; i++) e[i] /= norm;
    return e;
  }
}
