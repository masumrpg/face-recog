import 'package:hive/hive.dart';

part 'face_data.g.dart';

@HiveType(typeId: 0)
class FaceData extends HiveObject {
  @HiveField(0)
  String name;

  @HiveField(1)
  List<double> embedding;

  @HiveField(2)
  DateTime createdAt;

  @HiveField(3)
  String? imagePath;

  FaceData({
    required this.name,
    required this.embedding,
    required this.createdAt,
    this.imagePath,
  });

  // Convert to JSON for compatibility
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'embedding': embedding,
      'createdAt': createdAt.toIso8601String(),
      'imagePath': imagePath,
    };
  }

  // Create from JSON for compatibility
  factory FaceData.fromJson(Map<String, dynamic> json) {
    return FaceData(
      name: json['name'] as String,
      embedding: List<double>.from(json['embedding'] as List),
      createdAt: DateTime.parse(json['createdAt'] as String),
      imagePath: json['imagePath'] as String?,
    );
  }

  @override
  String toString() {
    return 'FaceData(name: $name, embeddingLength: ${embedding.length}, createdAt: $createdAt)';
  }
}