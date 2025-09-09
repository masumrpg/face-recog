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
    final Paint rectPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = Colors.lightGreenAccent;

    final textStyle = TextStyle(color: Colors.white, fontSize: 14, backgroundColor: Colors.black54);

    for (final r in results) {
      final face = r.face;
      final left = translateX(face.boundingBox.left, size, imageSize, rotation, cameraLensDirection);
      final top = translateY(face.boundingBox.top, size, imageSize, rotation, cameraLensDirection);
      final right = translateX(face.boundingBox.right, size, imageSize, rotation, cameraLensDirection);
      final bottom = translateY(face.boundingBox.bottom, size, imageSize, rotation, cameraLensDirection);

      final rect = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRect(rect, rectPaint);

      final label = r.label;
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      final labelRect = Rect.fromLTWH(rect.left, rect.top - tp.height - 4, tp.width + 8, tp.height + 4);
      final rPaint = Paint()..color = Colors.black54;
      canvas.drawRect(labelRect, rPaint);
      tp.paint(canvas, Offset(labelRect.left + 4, labelRect.top + 2));
    }
  }

  @override
  bool shouldRepaint(covariant FaceRecognitionPainter oldDelegate) {
    return oldDelegate.imageSize != imageSize || oldDelegate.results != results;
  }
}
