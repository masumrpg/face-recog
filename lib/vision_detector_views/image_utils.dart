import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';

class RgbImage {
  final Uint8List rgb;
  final int width;
  final int height;
  RgbImage(this.rgb, this.width, this.height);
}

class ImageUtils {
  // Memory optimization: reuse buffers for image conversion
  static Uint8List? _conversionBuffer;
  static int _lastBufferSize = 0;
  
  // Clean up static buffers to prevent memory leaks
  static void dispose() {
    _conversionBuffer = null;
    _lastBufferSize = 0;
  }
  
  // Convert CameraImage to upright RGB bytes (no alpha), returning bytes and size.
  static RgbImage cameraImageToRgb(
    CameraImage image,
    InputImageRotation rotation,
  ) {
    late Uint8List rgb;
    int width = image.width;
    int height = image.height;

    if (Platform.isIOS && image.format.group == ImageFormatGroup.bgra8888) {
      // Single plane BGRA
      final plane = image.planes.first;
      final bgra = plane.bytes;
      // Convert to RGBA then drop alpha
      final Uint8List rgba = Uint8List(width * height * 4);
      rgba.setAll(0, bgra); // same layout
      rgb = _rgbaToRgb(rgba, width, height, bgraOrder: true);
    } else {
      // Assume NV21 (Android)
      rgb = _nv21ToRgb(image.planes.first.bytes, width, height);
    }

    // Apply rotation to make it upright
    final rotated = _rotateRgb(rgb, width, height, rotation);
    return rotated;
  }

  static Uint8List _nv21ToRgb(Uint8List nv21, int width, int height) {
    final int frameSize = width * height;
    final int requiredSize = frameSize * 3;
    
    // Reuse buffer to reduce memory allocations
    if (_conversionBuffer == null || _lastBufferSize != requiredSize) {
      _conversionBuffer = Uint8List(requiredSize);
      _lastBufferSize = requiredSize;
    }
    
    final Uint8List out = _conversionBuffer!;
    int o = 0;
    for (int j = 0; j < height; j++) {
      final uvp = frameSize + (j >> 1) * width;
      int u = 0, v = 0;
      for (int i = 0; i < width; i++) {
        final y = nv21[j * width + i] & 0xFF;
        if ((i & 1) == 0) {
          v = nv21[uvp + (i & ~1)] & 0xFF;
          u = nv21[uvp + (i & ~1) + 1] & 0xFF;
        }
        int r = (y + (1.370705 * (v - 128))).round();
        int g = (y - (0.337633 * (u - 128)) - (0.698001 * (v - 128))).round();
        int b = (y + (1.732446 * (u - 128))).round();
        r = r.clamp(0, 255);
        g = g.clamp(0, 255);
        b = b.clamp(0, 255);
        out[o++] = r;
        out[o++] = g;
        out[o++] = b;
      }
    }
    return Uint8List.fromList(out);
  }

  static Uint8List _rgbaToRgb(Uint8List rgba, int width, int height, {bool bgraOrder = false}) {
    final out = Uint8List(width * height * 3);
    int o = 0;
    for (int i = 0; i < width * height; i++) {
      final int base = i * 4;
      int r, g, b;
      if (bgraOrder) {
        // BGRA -> RGB
        b = rgba[base];
        g = rgba[base + 1];
        r = rgba[base + 2];
      } else {
        // RGBA -> RGB
        r = rgba[base];
        g = rgba[base + 1];
        b = rgba[base + 2];
      }
      out[o++] = r;
      out[o++] = g;
      out[o++] = b;
    }
    return out;
  }

  static RgbImage _rotateRgb(
    Uint8List rgb,
    int width,
    int height,
    InputImageRotation rotation,
  ) {
    if (rotation == InputImageRotation.rotation0deg) {
      return RgbImage(rgb, width, height);
    }
    if (rotation == InputImageRotation.rotation180deg) {
      final out = Uint8List(rgb.length);
      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final src = (y * width + x) * 3;
          final dst = ((height - 1 - y) * width + (width - 1 - x)) * 3;
          out[dst] = rgb[src];
          out[dst + 1] = rgb[src + 1];
          out[dst + 2] = rgb[src + 2];
        }
      }
      return RgbImage(out, width, height);
    }
    // 90 or 270 degrees
    final out = Uint8List(rgb.length);
    final int newW = height;
    final int newH = width;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final src = (y * width + x) * 3;
        int rx, ry;
        if (rotation == InputImageRotation.rotation90deg) {
          rx = newW - 1 - y;
          ry = x;
        } else {
          // 270
          rx = y;
          ry = newH - 1 - x;
        }
        final dst = (ry * newW + rx) * 3;
        out[dst] = rgb[src];
        out[dst + 1] = rgb[src + 1];
        out[dst + 2] = rgb[src + 2];
      }
    }
    return RgbImage(out, newW, newH);
  }

  // Crop RGB rectangle (clamped) and return bytes
  static RgbImage cropRgb(
    Uint8List rgb,
    int width,
    int height,
    ui.Rect rect,
  ) {
    final int x0 = rect.left.floor().clamp(0, width - 1);
    final int y0 = rect.top.floor().clamp(0, height - 1);
    final int x1 = rect.right.ceil().clamp(1, width);
    final int y1 = rect.bottom.ceil().clamp(1, height);
    final int w = math.max(1, x1 - x0);
    final int h = math.max(1, y1 - y0);
    final out = Uint8List(w * h * 3);
    
    // Optimized cropping with bulk copy operations
    for (int y = 0; y < h; y++) {
      final int srcStart = ((y0 + y) * width + x0) * 3;
      final int dstStart = y * w * 3;
      final int copyLength = w * 3;
      
      // Use setRange for efficient bulk copying
      out.setRange(dstStart, dstStart + copyLength, rgb, srcStart);
    }
    return RgbImage(out, w, h);
  }

  // Map a rectangle from original image space (width x height)
  // to the space after applying rotation.
  static ui.Rect mapRectToRotation(
    ui.Rect r,
    int width,
    int height,
    InputImageRotation rotation,
  ) {
    switch (rotation) {
      case InputImageRotation.rotation0deg:
        return r;
      case InputImageRotation.rotation180deg:
        return ui.Rect.fromLTRB(
          width - r.right,
          height - r.bottom,
          width - r.left,
          height - r.top,
        );
      case InputImageRotation.rotation90deg:
        // newW = height, newH = width
        return ui.Rect.fromLTRB(
          height - r.bottom,
          r.left,
          height - r.top,
          r.right,
        );
      case InputImageRotation.rotation270deg:
        // newW = height, newH = width
        return ui.Rect.fromLTRB(
          r.top,
          width - r.right,
          r.bottom,
          width - r.left,
        );
    }
  }
}
