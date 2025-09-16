import 'package:flutter/material.dart';
import 'vision_detector_views/face_detector_view.dart';
import 'vision_detector_views/face_recognition_view.dart';
import 'vision_detector_views/face_registration_view.dart';
import 'vision_detector_views/face_mixed_view.dart';
import 'vision_detector_views/face_liveness_view.dart';
import 'vision_detector_views/face_fullscreen_liveness_view.dart';
import 'services/face_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive database
  try {
    await FaceStorageService.init();
    print('Hive initialized successfully');
  } catch (e) {
    print('Failed to initialize Hive: $e');
  }

  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Home(),
    );
  }
}

class Home extends StatefulWidget {
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _selectedIndex = 0;
  String _currentTitle = 'Face Recognition App';

  final List<Widget> _pages = [
    HomeContent(),
    FaceDetectorView(),
    FaceRecognitionView(),
    FaceRegistrationView(),
    FaceMixedView(),
    FaceLivenessView(),
    FaceFullscreenLivenessView(),
  ];

  final List<String> _titles = [
    'Face Recognition App',
    'Face Detection',
    'Face Recognition',
    'Face Registration',
    'Mixed: Detect + Recognize',
    'Liveness Detection',
    'Fullscreen Liveness',
  ];

  void _onMenuSelected(int index) {
    setState(() {
      _selectedIndex = index;
      _currentTitle = _titles[index];
    });
    Navigator.pop(context); // Close drawer
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentTitle),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.blue, Colors.blueAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    Icons.face,
                    size: 48,
                    color: Colors.white,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Face Recognition',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Face Recog',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(Icons.home, color: _selectedIndex == 0 ? Colors.blue : null),
              title: Text(
                'Home',
                style: TextStyle(
                  fontWeight: _selectedIndex == 0 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 0 ? Colors.blue : null,
                ),
              ),
              selected: _selectedIndex == 0,
              onTap: () => _onMenuSelected(0),
            ),
            Divider(),
            ListTile(
              leading: Icon(Icons.face_retouching_natural, color: _selectedIndex == 1 ? Colors.blue : null),
              title: Text(
                'Face Detection',
                style: TextStyle(
                  fontWeight: _selectedIndex == 1 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 1 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Detect faces in images'),
              selected: _selectedIndex == 1,
              onTap: () => _onMenuSelected(1),
            ),
            ListTile(
              leading: Icon(Icons.face, color: _selectedIndex == 2 ? Colors.blue : null),
              title: Text(
                'Face Recognition',
                style: TextStyle(
                  fontWeight: _selectedIndex == 2 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 2 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Recognize registered faces'),
              selected: _selectedIndex == 2,
              onTap: () => _onMenuSelected(2),
            ),
            ListTile(
              leading: Icon(Icons.person_add, color: _selectedIndex == 3 ? Colors.blue : null),
              title: Text(
                'Face Registration',
                style: TextStyle(
                  fontWeight: _selectedIndex == 3 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 3 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Register new faces'),
              selected: _selectedIndex == 3,
              onTap: () => _onMenuSelected(3),
            ),
            ListTile(
              leading: Icon(Icons.layers, color: _selectedIndex == 4 ? Colors.blue : null),
              title: Text(
                'Mixed: Detect + Recognize',
                style: TextStyle(
                  fontWeight: _selectedIndex == 4 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 4 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Detect, recognize + overlay liveness'),
              selected: _selectedIndex == 4,
              onTap: () => _onMenuSelected(4),
            ),
            ListTile(
              leading: Icon(Icons.visibility, color: _selectedIndex == 5 ? Colors.blue : null),
              title: Text(
                'Liveness Detection',
                style: TextStyle(
                  fontWeight: _selectedIndex == 5 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 5 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Step-by-step liveness verification'),
              selected: _selectedIndex == 5,
              onTap: () => _onMenuSelected(5),
            ),
            ListTile(
              leading: Icon(Icons.fullscreen, color: _selectedIndex == 6 ? Colors.blue : null),
              title: Text(
                'Fullscreen Liveness',
                style: TextStyle(
                  fontWeight: _selectedIndex == 6 ? FontWeight.bold : FontWeight.normal,
                  color: _selectedIndex == 6 ? Colors.blue : null,
                ),
              ),
              subtitle: Text('Fullscreen camera with circle overlay'),
              selected: _selectedIndex == 6,
              onTap: () => _onMenuSelected(6),
            ),
            Divider(),
            ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('About'),
              onTap: () {
                Navigator.pop(context);
                _showAboutDialog();
              },
            ),
          ],
        ),
      ),
      body: _pages[_selectedIndex],
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('About Face Recognition App'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('This app demonstrates face detection and recognition using Google ML Kit and FaceNet.'),
              SizedBox(height: 16),
              Text('Features:'),
              Text('• Face Detection'),
              Text('• Face Recognition'),
              Text('• Face Registration'),
              Text('• Camera and Gallery Support'),
            ],
          ),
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
}

class HomeContent extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                SizedBox(height: 20),
                Icon(
                  Icons.face,
                  size: 80,
                  color: Colors.blue,
                ),
                SizedBox(height: 16),
                Text(
                  'Face Recognition App',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8),
                Text(
                  'Powered by Google ML Kit & FaceNet',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey[600],
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 32),
                CustomCard('Face Detection', FaceDetectorView()),
                CustomCard('Face Recognition', FaceRecognitionView()),
                CustomCard('Face Registration', FaceRegistrationView()),
                CustomCard('Mixed: Detect + Recognize', FaceMixedView()),
                CustomCard('Liveness Detection', FaceLivenessView()),
                CustomCard('FullScreen Live Detection', FaceFullscreenLivenessView()),
                SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CustomCard extends StatelessWidget {
  final String _label;
  final Widget _viewPage;
  final bool featureCompleted;

  const CustomCard(this._label, this._viewPage, {this.featureCompleted = true});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 5,
      margin: EdgeInsets.only(bottom: 10),
      child: ListTile(
        tileColor: Theme.of(context).primaryColor,
        title: Text(
          _label,
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        onTap: () {
          if (!featureCompleted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content:
                    const Text('This feature has not been implemented yet')));
          } else {
            Navigator.push(
                context, MaterialPageRoute(builder: (context) => _viewPage));
          }
        },
      ),
    );
  }
}
