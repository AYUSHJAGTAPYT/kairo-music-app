import 'dart:convert';
import 'package:http/http.dart' as http;

class SongComment {
  final String id;
  final String author;
  final String text;
  final String commentedTime;
  final int likeCount;
  final int replyCount;
  final List<CommentTimestamp> timestamps;

  SongComment({
    required this.id,
    required this.author,
    required this.text,
    required this.commentedTime,
    required this.likeCount,
    required this.replyCount,
    required this.timestamps,
  });

  String get formattedLikes {
    if (likeCount >= 1000000) {
      return "${(likeCount / 1000000).toStringAsFixed(1)}M";
    }
    if (likeCount >= 1000) {
      return "${(likeCount / 1000).toStringAsFixed(1)}K";
    }
    return likeCount.toString();
  }
}

class CommentTimestamp {
  final String display;
  final Duration position;

  CommentTimestamp({required this.display, required this.position});
}

class CommentsService {
  static final CommentsService _instance = CommentsService._internal();
  factory CommentsService() => _instance;
  CommentsService._internal();

  static const List<String> _instances = [
    'https://api.piped.private.coffee',
    'https://pipedapi.kavin.rocks',
    'https://piped-api.lunar.icu',
    'https://pipedapi.tokhmi.xyz',
  ];

  final Map<String, List<SongComment>> _cache = {};

  Future<List<SongComment>> getComments(String videoId) async {
    if (_cache.containsKey(videoId)) {
      return _cache[videoId]!;
    }

    for (final base in _instances) {
      try {
        final url = Uri.parse('$base/comments/${Uri.encodeComponent(videoId)}');
        final resp = await http.get(url).timeout(const Duration(seconds: 3));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          final commentsRaw = data['comments'] as List<dynamic>?;
          if (commentsRaw != null) {
            final List<SongComment> list = [];
            for (final item in commentsRaw) {
              if (item is! Map) continue;
              final rawText = item['commentText'] as String? ?? '';
              final cleanText = _cleanHtml(rawText);
              final timestamps = _extractTimestamps(cleanText);

              list.add(SongComment(
                id: item['commentId'] as String? ?? '',
                author: item['author'] as String? ?? 'User',
                text: cleanText,
                commentedTime: item['commentedTime'] as String? ?? '',
                likeCount: (item['likeCount'] as num?)?.toInt() ?? 0,
                replyCount: (item['replyCount'] as num?)?.toInt() ?? 0,
                timestamps: timestamps,
              ));
            }
            if (_cache.length > 40) _cache.remove(_cache.keys.first);
            _cache[videoId] = list;
            return list;
          }
        }
      } catch (_) {
        // Fallback to next instance
      }
    }

    return [];
  }

  static String _cleanHtml(String html) {
    var text = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&apos;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#39;', "'");
    return text.trim();
  }

  static List<CommentTimestamp> _extractTimestamps(String text) {
    final List<CommentTimestamp> list = [];
    final regExp = RegExp(r'\b(?:(\d{1,2}):)?(\d{1,2}):(\d{2})\b');
    final matches = regExp.allMatches(text);

    for (final m in matches) {
      final hoursStr = m.group(1);
      final minsStr = m.group(2);
      final secsStr = m.group(3);

      if (minsStr != null && secsStr != null) {
        final hours = hoursStr != null ? int.tryParse(hoursStr) ?? 0 : 0;
        final mins = int.tryParse(minsStr) ?? 0;
        final secs = int.tryParse(secsStr) ?? 0;
        final dur = Duration(hours: hours, minutes: mins, seconds: secs);
        list.add(CommentTimestamp(
          display: m.group(0) ?? '',
          position: dur,
        ));
      }
    }
    return list;
  }
}
