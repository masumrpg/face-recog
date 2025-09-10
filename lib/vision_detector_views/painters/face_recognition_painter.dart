import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'coordinates_translator.dart';

class RecognitionResult {
  final Face face;
  final String label;
  final double distance;
  RecognitionResult({required this.face, required this.label, required this.distance});
}

class FaceRecognitionPainter extends CustomPainter {
  FaceRecognitionPainter(
    this.results,
    this.imageSize,
    this.rotation,
    this.cameraLensDirection,
  );

  final List<RecognitionResult> results;
  final Size imageSize;
  final InputImageRotation rotation;
  final CameraLensDirection cameraLensDirection;

  @override
  void paint(Canvas canvas, Size size) {
    for (final result in results) {
      final bool isRecognized = result.label != 'Unknown' && result.label.isNotEmpty;
      
      // Calculate face rectangle
      final left = translateX(
        result.face.boundingBox.left,
        size,
        imageSize,
        rotation,
        cameraLensDirection,
      );
      final top = translateY(
        result.face.boundingBox.top,
        size,
        imageSize,
        rotation,
        cameraLensDirection,
      );
      final right = translateX(
        result.face.boundingBox.right,
        size,
        imageSize,
        rotation,
        cameraLensDirection,
      );
      final bottom = translateY(
        result.face.boundingBox.bottom,
        size,
        imageSize,
        rotation,
        cameraLensDirection,
      );

      final Rect faceRect = Rect.fromLTRB(left, top, right, bottom);
      
      // Draw bounding box with enhanced styling
      _drawBoundingBox(canvas, faceRect, isRecognized);
      
      // Draw label with background
      _drawLabel(canvas, faceRect, result.label, isRecognized);
      
      // Draw confidence indicator for recognized faces
      if (isRecognized) {
        _drawConfidenceIndicator(canvas, faceRect);
      }
    }
  }

  void _drawBoundingBox(Canvas canvas, Rect rect, bool isRecognized) {
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = isRecognized ? Colors.green : Colors.red;

    canvas.drawRect(rect, paint);
  }

  void _drawLabel(Canvas canvas, Rect rect, String label, bool isRecognized) {
    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          shadows: [
            Shadow(
              offset: Offset(1, 1),
              blurRadius: 2,
              color: Colors.black,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();

    // Calculate label position (centered above the face rectangle)
    final double labelX = rect.left + (rect.width - textPainter.width) / 2;
    final double labelY = rect.top - textPainter.height - 12;
    
    // Ensure label stays within screen bounds with minimal adjustment
    final double adjustedLabelY = labelY < 0 ? rect.bottom + 8 : labelY;
    
    // Only adjust X position if label would go completely off screen
    double adjustedLabelX = labelX;
    if (labelX < 0) {
      adjustedLabelX = 8;
    } else if (labelX + textPainter.width > imageSize.width) {
      adjustedLabelX = imageSize.width - textPainter.width - 8;
    }
    
    final Rect labelRect = Rect.fromLTWH(
      adjustedLabelX - 8,
      adjustedLabelY - 6,
      textPainter.width + 16,
      textPainter.height + 12,
    );

    // Draw label background
    final Paint labelBackgroundPaint = Paint()
      ..color = (isRecognized ? Colors.green : Colors.red).withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;

    final RRect labelRRect = RRect.fromRectAndRadius(
      labelRect,
      const Radius.circular(6),
    );
    canvas.drawRRect(labelRRect, labelBackgroundPaint);

    // Draw border around label
    final Paint labelBorderPaint = Paint()
      ..color = isRecognized ? Colors.green : Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(labelRRect, labelBorderPaint);

    // Draw label text
    textPainter.paint(canvas, Offset(adjustedLabelX, adjustedLabelY));
  }

  void _drawConfidenceIndicator(Canvas canvas, Rect rect) {
    final Paint indicatorPaint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.fill;

    // Draw confidence circle
    final Offset circleCenter = Offset(rect.right - 15, rect.top + 15);
    canvas.drawCircle(circleCenter, 8, indicatorPaint);

    // Draw white border
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(circleCenter, 8, borderPaint);

    // Draw checkmark
    final Paint checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    final Path checkPath = Path();
    checkPath.moveTo(rect.right - 19, rect.top + 15);
    checkPath.lineTo(rect.right - 15, rect.top + 19);
    checkPath.lineTo(rect.right - 11, rect.top + 11);
    
    canvas.drawPath(checkPath, checkPaint);
  }

  @override
  bool shouldRepaint(covariant FaceRecognitionPainter oldDelegate) {
    return oldDelegate.imageSize != imageSize || oldDelegate.results != results;
  }
}
