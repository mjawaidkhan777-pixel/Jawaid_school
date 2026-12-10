import '../api/api_client.dart';

/// A help guide: a few short steps and, often, a short silent screen recording.
class HelpGuide {
  HelpGuide({
    required this.key,
    required this.audience,
    required this.topic,
    required this.topicKey,
    required this.title,
    required this.summary,
    required this.steps,
    required this.videoUrl,
    required this.myAnswer,
  });
  final String key;
  final String audience;
  final String topic;

  /// The topic in English, whatever the language: picks the icon.
  final String topicKey;
  final String title;
  final String? summary;
  final List<String> steps;
  final String? videoUrl;
  final bool? myAnswer;

  /// The server's own video files play inside the app; other links (YouTube…) open outside it.
  bool get playsHere => videoUrl != null && (videoUrl!.startsWith('/media/') || videoUrl!.toLowerCase().endsWith('.mp4'));

  factory HelpGuide.fromJson(Map<String, dynamic> j) => HelpGuide(
        key: j['key'] as String,
        audience: j['audience'] as String,
        topic: j['topic'] as String,
        topicKey: (j['topicKey'] ?? j['topic']) as String,
        title: j['title'] as String,
        summary: j['summary'] as String?,
        steps: [for (final s in (j['steps'] as List? ?? const [])) s as String],
        videoUrl: j['videoUrl'] as String?,
        myAnswer: j['myAnswer'] as bool?,
      );
}

/// Guides for the staff app: teachers, the gate and the canteen (the office's own live in the portal).
const staffAudiences = {'teacher', 'gate', 'canteen'};

class Help {
  Help(this.api);
  final ApiClient api;

  Future<List<HelpGuide>> guides() async {
    final res = await api.get('/help') as Map<String, dynamic>;
    return [
      for (final g in res['guides'] as List)
        if (staffAudiences.contains((g as Map<String, dynamic>)['audience'])) HelpGuide.fromJson(g),
    ];
  }

  Future<void> feedback(String key, {required bool helpful}) =>
      api.post('/help/${Uri.encodeComponent(key)}/feedback', {'helpful': helpful});

  /// A full address for a path the server gives (/media/help/take-register.mp4).
  String mediaUrl(String url) => url.startsWith('/') ? Uri.parse(api.baseUrl).resolve(url).toString() : url;
}
