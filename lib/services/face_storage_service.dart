import 'package:hive_flutter/hive_flutter.dart';
import '../models/face_data.dart';

class FaceStorageService {
  static const String _boxName = 'face_data';
  static Box<FaceData>? _box;

  // Initialize Hive and open box
  static Future<void> init() async {
    try {
      // Initialize Hive
      await Hive.initFlutter();
      
      // Register adapter
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(FaceDataAdapter());
      }
      
      // Open box
      _box = await Hive.openBox<FaceData>(_boxName);
      print('Hive initialized successfully');
    } catch (e) {
      print('Error initializing Hive: $e');
      rethrow;
    }
  }

  // Get box instance
  static Box<FaceData> get box {
    if (_box == null || !_box!.isOpen) {
      throw Exception('Hive box is not initialized. Call init() first.');
    }
    return _box!;
  }

  // Save face data
  static Future<void> saveFaceData(String name, List<double> embedding, {String? imagePath}) async {
    try {
      final faceData = FaceData(
        name: name,
        embedding: embedding,
        createdAt: DateTime.now(),
        imagePath: imagePath,
      );
      
      await box.put(name, faceData);
      print('Face data saved for: $name');
    } catch (e) {
      print('Error saving face data: $e');
      rethrow;
    }
  }

  // Get all face data
  static Map<String, List<double>> getAllFaceEmbeddings() {
    try {
      final Map<String, List<double>> result = {};
      
      for (final faceData in box.values) {
        result[faceData.name] = faceData.embedding;
      }
      
      print('Loaded ${result.length} face embeddings from Hive');
      return result;
    } catch (e) {
      print('Error loading face embeddings: $e');
      return {};
    }
  }

  // Get all face data with full info
  static List<FaceData> getAllFaceData() {
    try {
      final List<FaceData> result = box.values.toList();
      print('Loaded ${result.length} face data entries from Hive');
      return result;
    } catch (e) {
      print('Error loading face data: $e');
      return [];
    }
  }

  // Delete face data by name
  static Future<void> deleteFaceData(String name) async {
    try {
      await box.delete(name);
      print('Face data deleted for: $name');
    } catch (e) {
      print('Error deleting face data: $e');
      rethrow;
    }
  }

  // Check if face exists
  static bool faceExists(String name) {
    return box.containsKey(name);
  }

  // Get face data by name
  static FaceData? getFaceData(String name) {
    return box.get(name);
  }

  // Clear all face data
  static Future<void> clearAllFaceData() async {
    try {
      await box.clear();
      print('All face data cleared from Hive');
    } catch (e) {
      print('Error clearing face data: $e');
      rethrow;
    }
  }

  // Get total count
  static int getTotalCount() {
    return box.length;
  }

  // Close box (call when app is closing)
  static Future<void> close() async {
    try {
      await _box?.close();
      print('Hive box closed');
    } catch (e) {
      print('Error closing Hive box: $e');
    }
  }

  // Migration helper: Import from SharedPreferences format
  static Future<void> importFromSharedPreferences(Map<String, List<double>> oldData) async {
    try {
      for (final entry in oldData.entries) {
        await saveFaceData(entry.key, entry.value);
      }
      print('Successfully migrated ${oldData.length} entries from SharedPreferences to Hive');
    } catch (e) {
      print('Error migrating from SharedPreferences: $e');
      rethrow;
    }
  }
}