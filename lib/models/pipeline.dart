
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