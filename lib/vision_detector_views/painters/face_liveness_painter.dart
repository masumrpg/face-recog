import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'coordinates_translator.dart';

class FaceLivenessPainter extends CustomPainter {
  final Face face;
  final String label;
  final Size imageSize;
  final InputImageRotation rotation;
  final CameraLensDirection cameraLensDirection;
  final int currentStep;
  final bool faceRecognized;
  final bool blinkDetected;
  final bool mouthOpenDetected;

  FaceLivenessPainter(
    this.face,
    this.label,
    this.imageSize,
    this.rotation,
    this.cameraLensDirection, {
    required this.currentStep,
    required this.faceRecognized,
    required this.blinkDetected,
    required this.mouthOpenDetected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bool isRecognized = label != 'Unknown' && label.isNotEmpty;

    // Face rectangle
    final left = translateX(face.boundingBox.left, size, imageSize, rotation, cameraLensDirection);
    final top = translateY(face.boundingBox.top, size, imageSize, rotation, cameraLensDirection);
    final right = translateX(face.boundingBox.right, size, imageSize, rotation, cameraLensDirection);
    final bottom = translateY(face.boundingBox.bottom, size, imageSize, rotation, cameraLensDirection);
    final Rect faceRect = Rect.fromLTRB(left, top, right, bottom);

    // Draw bounding box with different colors based on recognition status
    Color boxColor;
    if (isRecognized) {
      if (currentStep == 1 && !blinkDetected) {
        boxColor = Colors.orange; // Waiting for blink
      } else if (currentStep == 2 && !mouthOpenDetected) {
        boxColor = Colors.blue; // Waiting for mouth open
      } else {
        boxColor = Colors.green; // All steps completed
      }
    } else {
      boxColor = Colors.red; // Not recognized
    }

    final Paint boxPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = boxColor;
    canvas.drawRect(faceRect, boxPaint);

    // Label background + text
    final String labelText = isRecognized ? label : 'Unknown';
    final TextPainter labelPainter = TextPainter(
      text: TextSpan(
        text: labelText,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final double labelX = faceRect.left + (faceRect.width - labelPainter.width) / 2;
    final double labelY = faceRect.top - labelPainter.height - 12;
    final double adjLabelY = labelY < 0 ? faceRect.bottom + 8 : labelY;
    double adjLabelX = labelX;
    if (labelX < 0) {
      adjLabelX = 8;
    } else if (labelX + labelPainter.width > size.width) {
      adjLabelX = size.width - labelPainter.width - 8;
    }

    final Rect labelRect = Rect.fromLTWH(
      adjLabelX - 8,
      adjLabelY - 6,
      labelPainter.width + 16,
      labelPainter.height + 12,
    );
    final RRect labelRRect = RRect.fromRectAndRadius(labelRect, const Radius.circular(6));
    final Paint labelBg = Paint()..color = boxColor.withOpacity(0.9);
    final Paint labelBorder = Paint()
      ..color = boxColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawRRect(labelRRect, labelBg);
    canvas.drawRRect(labelRRect, labelBorder);
    labelPainter.paint(canvas, Offset(adjLabelX, adjLabelY));

    // Step indicators
    if (isRecognized) {
      _drawStepIndicators(canvas, faceRect, size);
    }

    // Eye and mouth status indicators
    if (isRecognized) {
      _drawLivenessIndicators(canvas, faceRect, size);
    }

    // Draw face landmarks for better visual feedback
    if (isRecognized) {
      _drawFaceLandmarks(canvas, size);
    }
  }

  void _drawStepIndicators(Canvas canvas, Rect faceRect, Size size) {
    final double indicatorY = faceRect.bottom + 30;
    final double step1X = faceRect.left + 20;
    final double step2X = faceRect.right - 40;

    // Step 1: Blink indicator
    final Paint step1Paint = Paint()
      ..color = blinkDetected ? Colors.green : (currentStep == 1 ? Colors.orange : Colors.grey)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(step1X, indicatorY), 12, step1Paint);
    
    final TextPainter step1Text = TextPainter(
      text: TextSpan(
        text: '1',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    step1Text.paint(canvas, Offset(step1X - step1Text.width / 2, indicatorY - step1Text.height / 2));

    // Step 2: Mouth open indicator
    final Paint step2Paint = Paint()
      ..color = mouthOpenDetected ? Colors.green : (currentStep == 2 ? Colors.blue : Colors.grey)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(step2X, indicatorY), 12, step2Paint);
    
    final TextPainter step2Text = TextPainter(
      text: TextSpan(
        text: '2',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    step2Text.paint(canvas, Offset(step2X - step2Text.width / 2, indicatorY - step2Text.height / 2));

    // Connection line
    final Paint linePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0;
    canvas.drawLine(Offset(step1X + 12, indicatorY), Offset(step2X - 12, indicatorY), linePaint);
  }

  void _drawLivenessIndicators(Canvas canvas, Rect faceRect, Size size) {
    // Eye status
    if (currentStep == 1) {
      final eyesOpen = _areEyesOpen(face);
      final String eyeText = eyesOpen ? 'Mata Terbuka' : 'Mata Tertutup';
      final Color eyeColor = eyesOpen ? Colors.red : Colors.green;
      
      final TextPainter eyePainter = TextPainter(
        text: TextSpan(
          text: eyeText,
          style: TextStyle(
            color: eyeColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      
      final double eyeX = (faceRect.left + (faceRect.width - eyePainter.width) / 2)
          .clamp(6.0, size.width - eyePainter.width - 6.0);
      final double eyeY = (faceRect.bottom + 60)
          .clamp(6.0, size.height - eyePainter.height - 6.0);
      
      eyePainter.paint(canvas, Offset(eyeX, eyeY));
    }

    // Mouth status
    if (currentStep == 2) {
      final mouthOpen = _isMouthOpen(face);
      final String mouthText = mouthOpen ? 'Mulut Terbuka' : 'Mulut Tertutup';
      final Color mouthColor = mouthOpen ? Colors.green : Colors.red;
      
      final TextPainter mouthPainter = TextPainter(
        text: TextSpan(
          text: mouthText,
          style: TextStyle(
            color: mouthColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      
      final double mouthX = (faceRect.left + (faceRect.width - mouthPainter.width) / 2)
          .clamp(6.0, size.width - mouthPainter.width - 6.0);
      final double mouthY = (faceRect.bottom + 60)
          .clamp(6.0, size.height - mouthPainter.height - 6.0);
      
      mouthPainter.paint(canvas, Offset(mouthX, mouthY));
    }
  }

  void _drawFaceLandmarks(Canvas canvas, Size size) {
    final Paint landmarkPaint = Paint()
      ..style = PaintingStyle.fill
      ..strokeWidth = 1.0
      ..color = Colors.yellow;

    // Draw eye landmarks
    final leftEye = face.landmarks[FaceLandmarkType.leftEye];
    final rightEye = face.landmarks[FaceLandmarkType.rightEye];
    
    if (leftEye?.position != null) {
      canvas.drawCircle(
        Offset(
          translateX(leftEye!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
          translateY(leftEye.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
        ),
        3.0,
        landmarkPaint,
      );
    }
    
    if (rightEye?.position != null) {
      canvas.drawCircle(
        Offset(
          translateX(rightEye!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
          translateY(rightEye.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
        ),
        3.0,
        landmarkPaint,
      );
    }

    // Draw mouth landmarks
    final bottomMouth = face.landmarks[FaceLandmarkType.bottomMouth];
    final leftMouth = face.landmarks[FaceLandmarkType.leftMouth];
    final rightMouth = face.landmarks[FaceLandmarkType.rightMouth];
    
    if (bottomMouth?.position != null) {
      canvas.drawCircle(
        Offset(
          translateX(bottomMouth!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
          translateY(bottomMouth.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
        ),
        3.0,
        landmarkPaint,
      );
    }
    
    if (leftMouth?.position != null) {
      canvas.drawCircle(
        Offset(
          translateX(leftMouth!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
          translateY(leftMouth.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
        ),
        3.0,
        landmarkPaint,
      );
    }
    
    if (rightMouth?.position != null) {
      canvas.drawCircle(
        Offset(
          translateX(rightMouth!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
          translateY(rightMouth.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
        ),
        3.0,
        landmarkPaint,
      );
    }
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

  @override
  bool shouldRepaint(covariant FaceLivenessPainter oldDelegate) {
    return oldDelegate.face != face ||
        oldDelegate.label != label ||
        oldDelegate.currentStep != currentStep ||
        oldDelegate.faceRecognized != faceRecognized ||
        oldDelegate.blinkDetected != blinkDetected ||
        oldDelegate.mouthOpenDetected != mouthOpenDetected;
  }
}

extension on double {
  double max(double other) => this > other ? this : other;
}