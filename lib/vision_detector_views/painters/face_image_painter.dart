import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Painter for faces on a static image displayed with BoxFit.contain.
/// It maps image-space face bounding boxes into the actual displayed
/// image rect within the canvas (accounting for scale and letterboxing).
class FaceImagePainter extends CustomPainter {
  final List<Face> faces;
  final Size imageSize; // original image pixel size
  final Rect displayRect; // where the image is actually drawn on canvas

  FaceImagePainter(this.faces, this.imageSize, this.displayRect);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = Colors.red;

    for (final face in faces) {
      final rect = face.boundingBox;

      // Map image-space rect to displayRect (accounting for scale + offset)
      final left = displayRect.left + rect.left * displayRect.width / imageSize.width;
      final top = displayRect.top + rect.top * displayRect.height / imageSize.height;
      final right = displayRect.left + rect.right * displayRect.width / imageSize.width;
      final bottom = displayRect.top + rect.bottom * displayRect.height / imageSize.height;

      canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), paint);
    }
  }

  @override
  bool shouldRepaint(FaceImagePainter oldDelegate) {
    return oldDelegate.imageSize != imageSize ||
        oldDelegate.displayRect != displayRect ||
        oldDelegate.faces != faces;
  }
}

