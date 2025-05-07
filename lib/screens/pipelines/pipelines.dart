import 'dart:async';
import 'package:flutter/material.dart';
import 'package:myapp/models/pipeline.dart';
import 'package:myapp/services/gitlab_service.dart';
import 'package:myapp/services/notification_service.dart';
import 'package:myapp/services/storage_service.dart';

class PipelinesScreen extends StatefulWidget {
  const PipelinesScreen({super.key});

  @override
  State<PipelinesScreen> createState() => _PipelinesScreenState();
}

class _PipelinesScreenState extends State<PipelinesScreen> {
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
    _token = await secureStorage.read(key: 'gitlab_token');
    if (_token != null) {
      // If token exists, try to load project IDs and fetch data
      final storedProjectIds = await secureStorage.read(key: 'project_ids');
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
    await secureStorage.write(
      key: 'gitlab_token',
      value: _tokenController.text,
    );
    await secureStorage.write(
      key: 'project_ids',
      value: _projectIdsController.text,
    );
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
        final pipeline = await gitLabService.getLatestPipeline(
          projectId.trim(),
        );
        fetchedPipelines.add(pipeline);
        _checkNotification(pipeline);
      } catch (e) {
        currentErrorMessage =
            'Error fetching pipeline for project $projectId: ${e.toString()}';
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
        NotificationService.showNotification(
          'Pipeline Succeeded',
          'Pipeline ${pipeline.id} for project ${pipeline.ref} succeeded.',
        );
      } else if (pipeline.status == 'failed') {
        NotificationService.showNotification(
          'Pipeline Failed',
          'Pipeline ${pipeline.id} for project ${pipeline.ref} failed.',
        );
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
        appBar: AppBar(title: const Text('GitLab Scout Setup')),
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
        appBar: AppBar(title: const Text('GitLab Pipeline Status')),
        body:
            _errorMessage != null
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
                ? const Center(
                  child: CircularProgressIndicator(),
                ) // Show loading indicator while fetching
                : ListView.builder(
                  itemCount: _pipelines.length,
                  itemBuilder: (context, index) {
                    final pipeline = _pipelines[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 4.0,
                      ),
                      child: ListTile(
                        title: Text('Project ID: ${pipeline.ref}'),
                        subtitle: Text(
                          'Status: ${pipeline.status}\nID: ${pipeline.id}',
                        ),
                        trailing: Icon(
                          pipeline.status == 'success'
                              ? Icons.check_circle
                              : pipeline.status == 'failed'
                              ? Icons.error
                              : Icons.hourglass_empty,
                          color:
                              pipeline.status == 'success'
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
