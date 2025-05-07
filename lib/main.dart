import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:http/http.dart' as http;

void main() async {
  // Ensure that the Flutter binding is initialized before using platform channels.
  WidgetsFlutterBinding.ensureInitialized();

  // Run the application.
  runApp(const MyApp());
  await initNotifications();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GitLab Scout',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
 primaryColor: Colors.blueGrey,
        visualDensity: VisualDensity.adaptivePlatformDensity, colorScheme: ColorScheme.fromSwatch(primarySwatch: Colors.blueGrey).copyWith(secondary: Colors.tealAccent),
      ),
      home: const PipelineStatusPage(),
    );
  }
}

// Initialize local notifications
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  // Request notification permission
  final status = await Permission.notification.request();
  if (status.isDenied) {
    // Handle the case where the user denied permission
    debugPrint("Notification permission denied");
  }

  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const DarwinInitializationSettings initializationSettingsIOS =
      DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true);

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
    iOS: initializationSettingsIOS,
  );

  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse:
        (NotificationResponse notificationResponse) async {
      // Handle notification tap
    },
  );
}

// Show a local notification
Future<void> _showNotification(String title, String body) async {
  const AndroidNotificationDetails androidPlatformChannelSpecifics =
      AndroidNotificationDetails(
    'gitlab_pipeline_channel', // Channel ID
    'GitLab Pipelines', // Channel name
    channelDescription: 'Notifications for GitLab pipeline status', // Channel description
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    showWhen: false,
  );

  const DarwinNotificationDetails iOSPlatformChannelSpecifics =
      DarwinNotificationDetails();

  const NotificationDetails platformChannelSpecifics = NotificationDetails(
    android: androidPlatformChannelChannelSpecifics,
    iOS: iOSPlatformChannelSpecifics,
  );

  await flutterLocalNotificationsPlugin.show(
    0, // Notification ID
    title,
    body,
    platformChannelSpecifics,
    payload: 'item x',
  );
}

// Secure Storage for token
const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

// GitLab API Service
class GitLabService {
  final String token;
  final String baseUrl;

  GitLabService(this.token, {this.baseUrl = 'https://gitlab.com/api/v4'});

  Future<Pipeline> getLatestPipeline(String projectId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/projects/$projectId/pipelines?order_by=id&sort=desc&per_page=1'),
      headers: {'Private-Token': token},
    );

    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      if (data.isNotEmpty) {
        return Pipeline.fromJson(data.first);
      } else {
        throw Exception('No pipelines found for project $projectId');
      }
    } else {
      throw Exception(
          'Failed to load pipeline for project $projectId: ${response.statusCode}');
    }
  }
}

// Pipeline data model
class Pipeline {
  final int id;
  final String status;
  final String ref;
  final String webUrl;

  Pipeline({
    required this.id,
    required this.status,
    required this.ref,
    required this.webUrl,
  });

  factory Pipeline.fromJson(Map<String, dynamic> json) {
    return Pipeline(
      id: json['id'],
      status: json['status'],
      ref: json['ref'],
      webUrl: json['web_url'],
    );
  }
}

// Pipeline Status Page
class PipelineStatusPage extends StatefulWidget {
  const PipelineStatusPage({super.key});

  @override
  State<PipelineStatusPage> createState() => _PipelineStatusPageState();
}

class _PipelineStatusPageState extends State<PipelineStatusPage> {
  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _projectIdsController = TextEditingController();
  String? _token;
  List<String> _projectIds = [];
  List<Pipeline> _pipelines = [];
  Timer? _timer;
  String? _errorMessage;
  Map<String, String> _previousStatuses = {};

  @override
  void initState() {
    super.initState();
    _loadToken();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tokenController.dispose();
    _projectIdsController.dispose();
    super.dispose();
  }

  // Load token from secure storage
  Future<void> _loadToken() async {
    _token = await _secureStorage.read(key: 'gitlab_token');
    if (_token != null) {
      // If token exists, try to load project IDs and fetch data
      final storedProjectIds = await _secureStorage.read(key: 'project_ids');
      if (storedProjectIds != null) {
        _projectIds = storedProjectIds.split(',');
        _fetchPipelineStatuses();
        _startTimer();
      }
      setState(() {}); // Update UI to show loaded token or input fields
    } else {
      setState(() {}); // Update UI to show input fields
    }
  }

  // Save token and project IDs to secure storage
  Future<void> _saveCredentials() async {
    await _secureStorage.write(key: 'gitlab_token', value: _tokenController.text);
    await _secureStorage.write(
        key: 'project_ids', value: _projectIdsController.text);
    _token = _tokenController.text;
    _projectIds = _projectIdsController.text.split(',');
    _fetchPipelineStatuses();
    _startTimer();
    setState(() {});
  }

  // Fetch pipeline statuses for all project IDs
  Future<void> _fetchPipelineStatuses() async {
    if (_token == null || _projectIds.isEmpty) {
      return;
    }

    final gitLabService = GitLabService(_token!);
    List<Pipeline> fetchedPipelines = [];
    String? currentErrorMessage;

    for (final projectId in _projectIds) {
      try {
        final pipeline = await gitLabService.getLatestPipeline(projectId.trim());
        fetchedPipelines.add(pipeline);
        _checkNotification(pipeline);
      } catch (e) {
        currentErrorMessage = 'Error fetching pipeline for project $projectId: ${e.toString()}';
        debugPrint(currentErrorMessage);
        // Continue fetching for other projects even if one fails
      }
    }

    setState(() {
      _pipelines = fetchedPipelines;
      _errorMessage = currentErrorMessage; // Update error message
    });
  }

  // Check if a notification should be sent
  void _checkNotification(Pipeline pipeline) {
    if (_previousStatuses.containsKey(pipeline.id.toString()) &&
        _previousStatuses[pipeline.id.toString()] != pipeline.status) {
      if (pipeline.status == 'success') {
        _showNotification(
            'Pipeline Succeeded', 'Pipeline ${pipeline.id} for project ${pipeline.ref} succeeded.');
      } else if (pipeline.status == 'failed') {
        _showNotification(
            'Pipeline Failed', 'Pipeline ${pipeline.id} for project ${pipeline.ref} failed.');
      }
    }
    _previousStatuses[pipeline.id.toString()] = pipeline.status;
  }

  // Start the timer for periodic updates
  void _startTimer() {
    _timer?.cancel(); // Cancel any existing timer
    _timer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _fetchPipelineStatuses();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_token == null || _projectIds.isEmpty) {
      // Show input fields if token or project IDs are missing
      return Scaffold(
        appBar: AppBar(
          title: const Text('GitLab Scout Setup'),
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextField(
                controller: _tokenController,
                decoration: const InputDecoration(
                  labelText: 'GitLab Personal Access Token',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 16.0),
              TextField(
                controller: _projectIdsController,
                decoration: const InputDecoration(
                  labelText: 'Project IDs (comma-separated)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24.0),
              ElevatedButton(
                onPressed: _saveCredentials,
                child: const Text('Save and Fetch Status'),
              ),
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      );
    } else {
      // Show pipeline statuses if credentials are provided
      return Scaffold(
        appBar: AppBar(
          title: const Text('GitLab Pipeline Status'),
        ),
        body: _errorMessage != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 16.0),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _pipelines.isEmpty
                ? const Center(child: CircularProgressIndicator()) // Show loading indicator while fetching
                : ListView.builder(
                    itemCount: _pipelines.length,
                    itemBuilder: (context, index) {
                      final pipeline = _pipelines[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 8.0, vertical: 4.0),
                        child: ListTile(
                          title: Text('Project ID: ${pipeline.ref}'),
                          subtitle: Text('Status: ${pipeline.status}\nID: ${pipeline.id}'),
                          trailing: Icon(
                            pipeline.status == 'success'
                                ? Icons.check_circle
                                : pipeline.status == 'failed'
                                    ? Icons.error
                                    : Icons.hourglass_empty,
                            color: pipeline.status == 'success'
                                ? Colors.green
                                : pipeline.status == 'failed'
                                    ? Colors.red
                                    : Colors.orange,
                          ),
                          onTap: () {
                            // Optionally navigate to the pipeline's web URL
                            // launchUrl(Uri.parse(pipeline.webUrl)); // Requires url_launcher package
                          },
                        ),
                      );
                    },
                  ),
      );
    }
  }
}