import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';

import '../services/facenet_service.dart';
import '../services/face_storage_service.dart';
import 'painters/face_detector_painter.dart';
import 'painters/face_image_painter.dart';

class FaceRegistrationView extends StatefulWidget {
  @override
  State<FaceRegistrationView> createState() => _FaceRegistrationViewState();
}

class _FaceRegistrationViewState extends State<FaceRegistrationView> {
  final FaceDetector _faceDetector = FaceDetector(options: FaceDetectorOptions());
  final FaceNetService _faceNet = FaceNetService();
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _nameController = TextEditingController();

  bool _isLoading = false;
  String? _statusMessage;
  File? _selectedImage;
  List<Face>? _detectedFaces;
  List<Map<String, dynamic>> _registeredFaces = [];
  // Threshold untuk mendeteksi duplikasi berdasarkan cosine distance
  static const double _duplicateThreshold = 0.4;

  // Camera related variables
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _showCamera = false;
  Size? _imageSize;

  @override
  void initState() {
    super.initState();
    _initializeFaceNet();
    _loadRegisteredFaces();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras!.isNotEmpty) {
        _cameraController = CameraController(
          _cameras![1], // Front camera
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await _cameraController!.initialize();
        setState(() {
          _isCameraInitialized = true;
        });
      }
    } catch (e) {
      print('Error initializing camera: $e');
    }
  }

  Future<void> _initializeFaceNet() async {
    try {
      setState(() {
        _isLoading = true;
        _statusMessage = 'Loading FaceNet model...';
      });

      await _faceNet.loadModel();

      setState(() {
        _isLoading = false;
        _statusMessage = 'Ready to register faces';
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusMessage = 'Error loading model: $e';
      });
    }
  }

  Future<void> _loadRegisteredFaces() async {
    try {
      final faceDataList = FaceStorageService.getAllFaceData();
      setState(() {
        _registeredFaces = faceDataList.map((faceData) => {
          'name': faceData.name,
          'embedding': faceData.embedding,
          'createdAt': faceData.createdAt.toIso8601String(),
          'imagePath': faceData.imagePath,
        }).toList();
      });
      print('Loaded ${_registeredFaces.length} registered faces from Hive');
    } catch (e) {
      print('Error loading registered faces: $e');
    }
  }

  // Future<void> _saveRegisteredFaces() async {
  //   // This method is now handled by FaceStorageService.saveFaceData
  //   // Keep for compatibility but actual saving is done in _registerFace
  //   print('Face data is now saved directly via FaceStorageService');
  // }

  Future<void> _pickImageFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _showCamera = false;
        });
        await _processSelectedImage(File(image.path));
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Error picking image: $e';
      });
    }
  }

  Future<void> _pickImageFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _showCamera = false;
        });
        await _processSelectedImage(File(image.path));
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Error taking photo: $e';
      });
    }
  }

  Future<void> _captureFromEmbeddedCamera() async {
    if (_cameraController != null && _cameraController!.value.isInitialized) {
      try {
        final XFile image = await _cameraController!.takePicture();
        setState(() {
          _showCamera = false;
        });
        await _processSelectedImage(File(image.path));
      } catch (e) {
        setState(() {
          _statusMessage = 'Error capturing image: $e';
        });
      }
    }
  }

  Future<void> _detectFacesFromCamera() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;

    try {
      final XFile image = await _cameraController!.takePicture();
      final inputImage = InputImage.fromFilePath(image.path);
      final faces = await _faceDetector.processImage(inputImage);

      setState(() {
        _detectedFaces = faces;
        _imageSize = Size(
          _cameraController!.value.previewSize!.height,
          _cameraController!.value.previewSize!.width,
        );
      });
    } catch (e) {
      print('Error detecting faces from camera: $e');
    }
  }

  Future<void> _processSelectedImage(File imageFile) async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Processing image...';
      _selectedImage = imageFile;
      _detectedFaces = null;
    });

    try {
      final inputImage = InputImage.fromFilePath(imageFile.path);
      final faces = await _faceDetector.processImage(inputImage);

      // Get image dimensions
      final imageBytes = await imageFile.readAsBytes();
      final decodedImage = await decodeImageFromList(imageBytes);
      _imageSize = Size(decodedImage.width.toDouble(), decodedImage.height.toDouble());

      setState(() {
        _detectedFaces = faces;
        _isLoading = false;

        if (faces.isEmpty) {
          _statusMessage = 'No faces detected in the image. Please try another image.';
        } else if (faces.length > 1) {
          _statusMessage = 'Multiple faces detected (${faces.length}). Please use an image with only one face.';
        } else {
          _statusMessage = 'Face detected! Enter a name and tap Register to save.';
        }
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusMessage = 'Error processing image: $e';
      });
    }
  }

  Future<void> _registerFace() async {
    if (_selectedImage == null || _detectedFaces == null || _detectedFaces!.isEmpty) {
      setState(() {
        _statusMessage = 'Please select an image with a detected face first.';
      });
      return;
    }

    if (_nameController.text.trim().isEmpty) {
      setState(() {
        _statusMessage = 'Please enter a name for this face.';
      });
      return;
    }

    if (_detectedFaces!.length > 1) {
      setState(() {
        _statusMessage = 'Multiple faces detected. Please use an image with only one face.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = 'Registering face...';
    });

    try {
      final face = _detectedFaces!.first;
      final imgBytes = await _selectedImage!.readAsBytes();
      final decoded = await _decodeUiImage(imgBytes);

      // Crop face with some padding
      final baseRect = face.boundingBox;
      final inflateBy = math.min(baseRect.width, baseRect.height) * 0.1;
      final rect = baseRect.inflate(inflateBy);
      final cropRect = Rect.fromLTWH(
        rect.left.clamp(0.0, decoded.width.toDouble()),
        rect.top.clamp(0.0, decoded.height.toDouble()),
        (rect.width).clamp(1.0, decoded.width.toDouble()),
        (rect.height).clamp(1.0, decoded.height.toDouble()),
      );

      final rgb = await _cropUiImageToRgb(decoded, cropRect);
      final embedding = await _faceNet.embedFromRgb(rgb.rgb, rgb.width, rgb.height);

      // Cek kemungkinan duplikat berdasarkan embedding (cosine distance)
      final existing = FaceStorageService.getAllFaceEmbeddings();
      String? nearestLabel;
      double nearestDist = double.infinity;
      existing.forEach((label, emb) {
        final d = _cosineDistance(embedding, emb);
        if (d < nearestDist) {
          nearestDist = d;
          nearestLabel = label;
        }
      });

      if (nearestLabel != null && nearestDist <= _duplicateThreshold) {
        final replace = await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: Text('Possible Duplicate'),
              content: Text(
                  'Wajah ini mirip dengan "$nearestLabel" (jarak: ${nearestDist.toStringAsFixed(3)}).\n\nApakah Anda ingin mengganti data yang sudah ada?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text('Tidak'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text('Ganti'),
                ),
              ],
            );
          },
        );

        if (replace == true) {
          await FaceStorageService.saveFaceData(
            nearestLabel!,
            embedding,
            imagePath: _selectedImage!.path,
          );
          await _loadRegisteredFaces();
          setState(() {
            _isLoading = false;
            _statusMessage = 'Data wajah "$nearestLabel" berhasil diganti.';
            _selectedImage = null;
            _detectedFaces = null;
            _nameController.clear();
          });
          _showSuccessDialog();
          return;
        } else {
          setState(() {
            _isLoading = false;
            _statusMessage = 'Registrasi dibatalkan (duplikat terdeteksi).';
          });
          return;
        }
      }

      // Save face data using Hive
      final name = _nameController.text.trim();
      await FaceStorageService.saveFaceData(
        name,
        embedding,
        imagePath: _selectedImage!.path,
      );

      // Reload registered faces to update UI
      await _loadRegisteredFaces();

      setState(() {
        _isLoading = false;
        _statusMessage = 'Face registered successfully as "${_nameController.text.trim()}"!';
        _selectedImage = null;
        _detectedFaces = null;
        _nameController.clear();
      });

      // Show success dialog
      _showSuccessDialog();

    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusMessage = 'Error registering face: $e';
      });
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Success!'),
          content: Text('Face has been registered successfully. You can now use face recognition to identify this person.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteFace(int index) async {
    final faceName = _registeredFaces[index]['name'];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Delete Face'),
          content: Text('Are you sure you want to delete "$faceName"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text('Delete'),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await FaceStorageService.deleteFaceData(faceName);
        await _loadRegisteredFaces(); // Reload to update UI

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$faceName" deleted successfully')),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error deleting "$faceName": $e')),
        );
      }
    }
  }

  Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  Future<RgbImage> _cropUiImageToRgb(ui.Image image, Rect crop) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final src = ui.Rect.fromLTWH(crop.left, crop.top, crop.width, crop.height);
    final dst = ui.Rect.fromLTWH(0, 0, crop.width, crop.height);
    final paint = Paint();
    canvas.drawImageRect(image, src, dst, paint);
    final picture = recorder.endRecording();
    final img = await picture.toImage(dst.width.toInt(), dst.height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = byteData!.buffer.asUint8List();
    final rgb = Uint8List(img.width * img.height * 3);
    int o = 0;
    for (int i = 0; i < rgba.length; i += 4) {
      rgb[o++] = rgba[i];
      rgb[o++] = rgba[i + 1];
      rgb[o++] = rgba[i + 2];
    }
    return RgbImage(rgb, img.width, img.height);
  }

  @override
  void dispose() {
    _faceDetector.close();
    _faceNet.close();
    _nameController.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Face Registration'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Card
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(
                      _isLoading ? Icons.hourglass_empty : Icons.face,
                      size: 48,
                      color: _isLoading ? Colors.orange : Colors.blue,
                    ),
                    SizedBox(height: 8),
                    Text(
                      _statusMessage ?? 'Ready',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (_isLoading) ...[

                      SizedBox(height: 16),
                      CircularProgressIndicator(),
                    ],
                  ],
                ),
              ),
            ),

            SizedBox(height: 16),

            // Image Selection Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _pickImageFromGallery,
                    icon: Icon(Icons.photo_library),
                    label: Text('Gallery'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _pickImageFromCamera,
                    icon: Icon(Icons.camera_alt),
                    label: Text('Camera'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: 16),

            // Live Camera Preview
             if (_showCamera && _isCameraInitialized) ...[
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        'Live Camera',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Container(
                        height: 300,
                        width: double.infinity,
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AspectRatio(
                                aspectRatio: _cameraController!.value.aspectRatio,
                                child: CameraPreview(_cameraController!),
                              ),
                            ),
                            if (_detectedFaces != null && _detectedFaces!.isNotEmpty && _imageSize != null)
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: FaceDetectorPainter(
                                    _detectedFaces!,
                                    _imageSize!,
                                    InputImageRotation.rotation0deg,
                                    _cameraController!.description.lensDirection,
                                  ),
                                ),
                              ),
                            Positioned(
                              bottom: 20,
                              left: 0,
                              right: 0,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  FloatingActionButton(
                                    heroTag: "detect",
                                    onPressed: _detectFacesFromCamera,
                                    backgroundColor: Colors.blue,
                                    child: Icon(Icons.face_retouching_natural),
                                  ),
                                  FloatingActionButton(
                                    heroTag: "capture",
                                    onPressed: _captureFromEmbeddedCamera,
                                    backgroundColor: Colors.green,
                                    child: Icon(Icons.camera),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 16),
             ] else if (_selectedImage != null) ...[
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        'Selected Image',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final containerWidth = constraints.maxWidth;
                          const containerHeight = 200.0;

                          final imgW = _imageSize?.width ?? 0;
                          final imgH = _imageSize?.height ?? 0;

                          // Compute how the image is displayed inside the container with BoxFit.contain
                          double displayW = containerWidth;
                          double displayH = containerHeight;
                          double dx = 0;
                          double dy = 0;
                          if (imgW > 0 && imgH > 0) {
                            final imageAspect = imgW / imgH;
                            final containerAspect = containerWidth / containerHeight;
                            if (containerAspect > imageAspect) {
                              // Height fits, pillarboxing left/right
                              displayH = containerHeight;
                              displayW = displayH * imageAspect;
                              dx = (containerWidth - displayW) / 2;
                              dy = 0;
                            } else {
                              // Width fits, letterboxing top/bottom
                              displayW = containerWidth;
                              displayH = displayW / imageAspect;
                              dx = 0;
                              dy = (containerHeight - displayH) / 2;
                            }
                          }

                          final displayRect = Rect.fromLTWH(dx, dy, displayW, displayH);

                          return Container(
                            height: containerHeight,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Stack(
                                children: [
                                  Image.file(
                                    _selectedImage!,
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                    height: double.infinity,
                                  ),
                                  if (_detectedFaces != null && _detectedFaces!.isNotEmpty && _imageSize != null)
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: FaceImagePainter(
                                          _detectedFaces!,
                                          _imageSize!,
                                          displayRect,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (_detectedFaces != null && _detectedFaces!.isNotEmpty) ...[
                        SizedBox(height: 8),
                        Text(
                          '✓ Face detected',
                          style: TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              SizedBox(height: 16),

              // Name Input
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Enter person\'s name',
                  hintText: 'e.g., John Doe',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
                textCapitalization: TextCapitalization.words,
              ),

              SizedBox(height: 16),

              // Register Button
              ElevatedButton.icon(
                onPressed: (_isLoading || _detectedFaces == null || _detectedFaces!.isEmpty)
                    ? null
                    : _registerFace,
                icon: Icon(Icons.save),
                label: Text('Register Face'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 16),
                  textStyle: TextStyle(fontSize: 16),
                ),
              ),
            ],

            SizedBox(height: 24),

            // Registered Faces List
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Registered Faces (${_registeredFaces.length})',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    if (_registeredFaces.isEmpty)
                        Text(
                          'No faces registered yet.',
                          style: TextStyle(color: Colors.grey),
                        )
                      else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                        itemCount: _registeredFaces.length,
                        itemBuilder: (context, index) {
                          final face = _registeredFaces[index];
                          final timestamp = DateTime.fromMillisecondsSinceEpoch(
                            face['timestamp'] ?? 0
                          );

                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                face['name'][0].toUpperCase(),
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(face['name']),
                            subtitle: Text(
                              'Registered: ${timestamp.day}/${timestamp.month}/${timestamp.year}'
                            ),
                            trailing: IconButton(
                              icon: Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _deleteFace(index),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Util lokal untuk cosine distance (0 = identik, > lebih beda)
double _cosineDistance(List<double> a, List<double> b) {
  List<double> _norm(List<double> v) {
    double s = 0.0;
    for (final x in v) s += x * x;
    final n = math.sqrt(s);
    if (n == 0) return v;
    return v.map((x) => x / n).toList();
  }

  final na = _norm(a);
  final nb = _norm(b);
  double dot = 0.0;
  for (int i = 0; i < math.min(na.length, nb.length); i++) {
    dot += na[i] * nb[i];
  }
  return 1.0 - dot;
}

class RgbImage {
  final Uint8List rgb;
  final int width;
  final int height;

  RgbImage(this.rgb, this.width, this.height);
}
