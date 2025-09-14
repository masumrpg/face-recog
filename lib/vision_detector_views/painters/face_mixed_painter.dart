// No direct math import needed here

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'coordinates_translator.dart';

class MixedRecognitionResult {
  final Face face;
  final String label;
  final double distance;
  MixedRecognitionResult({required this.face, required this.label, required this.distance});
}

class FaceMixedPainter extends CustomPainter {
  FaceMixedPainter(
    this.results,
    this.imageSize,
    this.rotation,
    this.cameraLensDirection,
      {required this.showLiveness, required this.showBlink}
  );

  final List<MixedRecognitionResult> results;
  final Size imageSize;
  final InputImageRotation rotation;
  final CameraLensDirection cameraLensDirection;
  final bool showLiveness;
  final bool showBlink;

  @override
  void paint(Canvas canvas, Size size) {
    for (final result in results) {
      final face = result.face;
      final bool isRecognized = result.label != 'Unknown' && result.label.isNotEmpty;

      // Face rectangle
      final left = translateX(face.boundingBox.left, size, imageSize, rotation, cameraLensDirection);
      final top = translateY(face.boundingBox.top, size, imageSize, rotation, cameraLensDirection);
      final right = translateX(face.boundingBox.right, size, imageSize, rotation, cameraLensDirection);
      final bottom = translateY(face.boundingBox.bottom, size, imageSize, rotation, cameraLensDirection);
      final Rect faceRect = Rect.fromLTRB(left, top, right, bottom);

      // Draw bounding box
      final Paint boxPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = isRecognized ? Colors.green : Colors.red;
      canvas.drawRect(faceRect, boxPaint);

      // Label background + text
      final String labelText = isRecognized ? result.label : 'Unknown';
      final TextPainter labelPainter = TextPainter(
        text: TextSpan(
          text: labelText,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final double labelX = faceRect.left + (faceRect.width - labelPainter.width) / 2;
      final double labelY = faceRect.top - labelPainter.height - 12;
      final double adjLabelY = labelY < 0 ? faceRect.bottom + 8 : labelY;
      double adjLabelX = labelX;
      if (labelX < 0) adjLabelX = 8; else if (labelX + labelPainter.width > size.width) adjLabelX = size.width - labelPainter.width - 8;
      final Rect labelRect = Rect.fromLTWH(adjLabelX - 8, adjLabelY - 6, labelPainter.width + 16, labelPainter.height + 12);
      final RRect labelRRect = RRect.fromRectAndRadius(labelRect, const Radius.circular(6));
      final Paint labelBg = Paint()..color = (isRecognized ? Colors.green : Colors.red).withValues(alpha: 0.9);
      final Paint labelBorder = Paint()
        ..color = isRecognized ? Colors.green : Colors.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawRRect(labelRRect, labelBg);
      canvas.drawRRect(labelRRect, labelBorder);
      labelPainter.paint(canvas, Offset(adjLabelX, adjLabelY));

      // Liveness: compute and draw mouth open/closed only when enabled
      if (showLiveness) {
        final bool mouthOpen = _isMouthOpen(face);
        final String mouthText = mouthOpen ? 'Mouth: Open' : 'Mouth: Closed';
        final Color mouthColor = mouthOpen ? Colors.green : Colors.red;
        final TextPainter mouthPainter = TextPainter(
          text: TextSpan(text: mouthText, style: TextStyle(color: mouthColor, fontWeight: FontWeight.w600, fontSize: 14)),
          textDirection: TextDirection.ltr,
        )..layout();
        // Center horizontally under the bounding box, clamp within canvas
        final double mouthX = (faceRect.left + (faceRect.width - mouthPainter.width) / 2)
            .clamp(6.0, size.width - mouthPainter.width - 6.0);
        final double mouthY = (faceRect.bottom + 6)
            .clamp(6.0, size.height - mouthPainter.height - 6.0);
        mouthPainter.paint(canvas, Offset(mouthX, mouthY));
      }

      // Blink: eye open/closed status (optional, independent of liveness)
      if (showBlink) {
        final eyesOpen = _areEyesOpen(face);
        final String eyeText = eyesOpen ? 'Eyes: Open' : 'Eyes: Closed';
        final Color eyeColor = eyesOpen ? Colors.green : Colors.red;
        final TextPainter eyePainter = TextPainter(
          text: TextSpan(
              text: eyeText,
              style: TextStyle(
                  color: eyeColor, fontWeight: FontWeight.w600, fontSize: 14)),
          textDirection: TextDirection.ltr,
        )..layout();
        final double eyeX =
            (faceRect.left + (faceRect.width - eyePainter.width) / 2)
                .clamp(6.0, size.width - eyePainter.width - 6.0);
        // Place above mouth (or slightly above bottom of box if mouth not drawn)
        final double baselineY = (faceRect.bottom + 6);
        final double eyeY =
            (baselineY + (showLiveness ? (4 + eyePainter.height) : 0))
                .clamp(6.0, size.height - eyePainter.height - 6.0);
        eyePainter.paint(canvas, Offset(eyeX, eyeY));
      }

      // Confidence indicator when recognized
      if (isRecognized) {
        final Offset circleCenter = Offset(faceRect.right - 15, faceRect.top + 15);
        final Paint indicator = Paint()..color = Colors.green;
        canvas.drawCircle(circleCenter, 8, indicator);
        final Paint whiteBorder = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0;
        canvas.drawCircle(circleCenter, 8, whiteBorder);
      }

      // Landmarks/contours overlay when liveness is ON
      if (showLiveness) {
        final Color pointsColor = isRecognized ? Colors.green : Colors.redAccent;
        final Paint contourPaint = Paint()
          ..style = PaintingStyle.fill
          ..strokeWidth = 1.0
          ..color = pointsColor;
        final Paint landmarkPaint = Paint()
          ..style = PaintingStyle.fill
          ..strokeWidth = 1.0
          ..color = pointsColor;

        // Draw contours points
        for (final type in FaceContourType.values) {
          final contour = face.contours[type];
          if (contour?.points != null) {
            for (final p in contour!.points) {
              canvas.drawCircle(
                Offset(
                  translateX(p.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
                  translateY(p.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
                ),
                1.5,
                contourPaint,
              );
            }
          }
        }

        // Draw landmarks points
        for (final type in FaceLandmarkType.values) {
          final landmark = face.landmarks[type];
          if (landmark?.position != null) {
            canvas.drawCircle(
              Offset(
                translateX(landmark!.position.x.toDouble(), size, imageSize, rotation, cameraLensDirection),
                translateY(landmark.position.y.toDouble(), size, imageSize, rotation, cameraLensDirection),
              ),
              2.0,
              landmarkPaint,
            );
          }
        }
      }
    }
  }

  // Heuristic: compute mouth opening using lip contours if available,
  // otherwise fallback to mouth landmarks.
  bool _isMouthOpen(Face face) {
    final upper = face.contours[FaceContourType.upperLipBottom]?.points;
    final lower = face.contours[FaceContourType.lowerLipTop]?.points;
    if (upper != null && upper.isNotEmpty && lower != null && lower.isNotEmpty) {
      final double upperAvgY = upper.map((e) => e.y.toDouble()).reduce((a, b) => a + b) / upper.length;
      final double lowerAvgY = lower.map((e) => e.y.toDouble()).reduce((a, b) => a + b) / lower.length;
      final double gapPx = (lowerAvgY - upperAvgY).abs();
      final double ratio = gapPx / face.boundingBox.height.max(1.0);
      return ratio > 0.03; // ~3% of face height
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
  bool shouldRepaint(covariant FaceMixedPainter oldDelegate) {
    return oldDelegate.imageSize != imageSize ||
        oldDelegate.results != results ||
        oldDelegate.showLiveness != showLiveness ||
        oldDelegate.showBlink != showBlink;
  }

  // Determine open eyes via classification probabilities
  bool _areEyesOpen(Face face) {
    final l = face.leftEyeOpenProbability;
    final r = face.rightEyeOpenProbability;
    if (l == null || r == null) return true; // if unknown, assume open
    const double th = 0.3; // < 0.3 considered closed
    return (l > th) && (r > th);
  }
}

extension on double {
  double max(double other) => this > other ? this : other;
}
