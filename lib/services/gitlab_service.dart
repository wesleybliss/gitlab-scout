import 'package:myapp/models/pipeline.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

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