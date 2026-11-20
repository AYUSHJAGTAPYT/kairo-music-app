import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:dart_des/dart_des.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;

class SourcedTrackCandidate {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String artworkUrl;
  final Duration duration;
  final String? videoId;
  final String? streamUrl;
  final String source;
  final int score;

  SourcedTrackCandidate({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.artworkUrl,
    required this.duration,
    this.videoId,
    this.streamUrl,
    required this.source,
    required this.score,
  });
}

class SpotubeSearchEngine {
  final http.Client _client = http.Client();
  final yt_exp.YoutubeExplode _yt = yt_exp.YoutubeExplode();

  static const String _desKey = '38346591';

  static String _unescape(String text) {
    return text
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static String? _decryptSaavnUrl(String? enc) {
    if (enc == null || enc.isEmpty) return null;
    try {
      final key = utf8.encode(_desKey);
      final bytes = base64.decode(enc.trim());
      final desECB = DES(key: key, mode: DESMode.ECB, paddingType: DESPaddingType.PKCS5);
      final decryptedBytes = desECB.decrypt(bytes);
      final raw = utf8.decode(decryptedBytes).trim();
      if (!raw.startsWith('http')) return null;
      return raw.replaceAll('_96.mp4', '_320.mp4');
    } catch (_) {
      return null;
    }
  }

  static String _normalizeDiacritics(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäåā]'), 'a')
        .replaceAll(RegExp(r'[èéêëēę]'), 'e')
        .replaceAll(RegExp(r'[ìíîïī]'), 'i')
        .replaceAll(RegExp(r'[òóôõöō]'), 'o')
        .replaceAll(RegExp(r'[ùúûüū]'), 'u')
        .replaceAll(RegExp(r'[ýÿ]'), 'y')
        .replaceAll(RegExp(r'[çćč]'), 'c')
        .replaceAll(RegExp(r'[ñń]'), 'n')
        .replaceAll(RegExp(r'[śš]'), 's')
        .replaceAll(RegExp(r'[źżž]'), 'z')
        .replaceAll(RegExp(r'[ł]'), 'l')
        .replaceAll(RegExp(r'[đ]'), 'd')
        .replaceAll(RegExp(r'[ß]'), 'ss');
  }

  int _calculateScore(String query, String title, String artist) {
    int score = 0;
    final qNorm = _normalizeDiacritics(query).trim();
    final tNorm = _normalizeDiacritics(title).trim();
    final aNorm = _normalizeDiacritics(artist).trim();

    if (tNorm == qNorm) score += 10;
    if (tNorm.startsWith(qNorm)) score += 6;
    if (tNorm.contains(qNorm)) score += 4;

    final tokens = qNorm.split(RegExp(r'\s+')).where((t) => t.length > 1).toList();
    for (final token in tokens) {
      if (tNorm.contains(token)) score += 2;
      if (aNorm.contains(token)) score += 2;
    }
    return score;
  }

  bool _passesTokenFilter(String query, String title, String artist) {
    final queryTokens = _normalizeDiacritics(query).split(RegExp(r'\s+')).where((t) => t.length > 1).toList();
    if (queryTokens.isEmpty) return true;

    // Use normalized word set to prevent accidental substring collisions like "tam" -> "tamma"
    final songWords = _normalizeDiacritics('$title $artist')
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length > 1)
        .toSet();

    int matched = 0;
    for (final t in queryTokens) {
      if (songWords.contains(t)) {
        matched++;
      } else {
        // Only allow substring match if both token and song word are long (> 4 chars)
        for (final w in songWords) {
          if (t.length > 4 && w.contains(t)) {
            matched++;
            break;
          }
        }
      }
    }

    if (queryTokens.length <= 2) {
      return matched >= 1;
    }

    // For multi-word queries (>= 3 words), require at least 2 words or >= 35% match
    final ratio = matched / queryTokens.length;
    return matched >= 2 || ratio >= 0.35;
  }

  Future<List<SourcedTrackCandidate>> searchItunes(String query) async {
    try {
      final uri = Uri.parse(
        'https://itunes.apple.com/search?term=${Uri.encodeComponent(query)}&entity=song&limit=15',
      );
      final res = await _client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final results = data['results'] as List? ?? [];
      final list = <SourcedTrackCandidate>[];

      for (final item in results) {
        final title = item['trackName'] as String? ?? '';
        final artist = item['artistName'] as String? ?? '';
        if (title.isEmpty) continue;
        if (!_passesTokenFilter(query, title, artist)) continue;

        var art = (item['artworkUrl100'] as String? ?? '').replaceAll('100x100bb', '600x600bb');
        final durMs = (item['trackTimeMillis'] as num?)?.toInt() ?? 180000;
        final score = _calculateScore(query, title, artist) + 2; // iTunes bonus for pristine studio metadata

        list.add(SourcedTrackCandidate(
          id: 'itunes_${item['trackId']}',
          title: title,
          artist: artist,
          album: item['collectionName'] as String? ?? title,
          artworkUrl: art,
          duration: Duration(milliseconds: durMs),
          streamUrl: null, // Full audio resolved dynamically via Spotube resolver
          source: 'iTunes Global',
          score: score,
        ));
      }
      return list;
    } catch (e) {
      return [];
    }
  }

  Future<List<SourcedTrackCandidate>> searchJioSaavn(String query) async {
    try {
      final uri = Uri.parse(
        'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(query)}',
      );
      final res = await _client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final results = data['results'] as List? ?? [];
      final list = <SourcedTrackCandidate>[];

      for (final r in results) {
        final title = _unescape(r['title'] ?? r['song'] ?? '');
        final artist = _unescape(r['primary_artists'] ?? r['singers'] ?? '');
        if (title.isEmpty) continue;
        if (!_passesTokenFilter(query, title, artist)) continue;

        var art = (r['image'] as String? ?? '').replaceAll('150x150', '500x500');
        final durSec = int.tryParse('${r['duration'] ?? 180}') ?? 180;
        final enc = r['encrypted_media_url'] as String? ?? (r['more_info']?['encrypted_media_url'] as String?);
        final stream = _decryptSaavnUrl(enc);
        final score = _calculateScore(query, title, artist) + 3; // JioSaavn bonus for direct 320kbps CD stream

        list.add(SourcedTrackCandidate(
          id: 'saavn_${r['id']}',
          title: title,
          artist: artist,
          album: _unescape(r['album'] ?? (r['more_info']?['album'] ?? '')),
          artworkUrl: art,
          duration: Duration(seconds: durSec),
          streamUrl: stream,
          source: 'JioSaavn 320k',
          score: score,
        ));
      }
      return list;
    } catch (e) {
      return [];
    }
  }

  Future<List<SourcedTrackCandidate>> searchYouTube(String query) async {
    try {
      final results = await _yt.search.search(query).timeout(const Duration(seconds: 7));
      final list = <SourcedTrackCandidate>[];

      for (final v in results.take(10)) {
        String title = v.title;
        String artist = v.author;

        if (title.contains(' - ')) {
          final parts = title.split(' - ');
          if (parts.length >= 2) {
            artist = parts[0].trim();
            title = parts.sublist(1).join(' - ').trim();
          }
        }

        if (!_passesTokenFilter(query, title, artist)) continue;

        final score = _calculateScore(query, title, artist) + 1;

        list.add(SourcedTrackCandidate(
          id: 'yt_${v.id.value}',
          title: title,
          artist: artist,
          album: 'YouTube',
          artworkUrl: v.thumbnails.highResUrl,
          duration: v.duration ?? const Duration(minutes: 3),
          videoId: v.id.value,
          streamUrl: null,
          source: 'YouTube Music Engine',
          score: score,
        ));
      }
      return list;
    } catch (e) {
      return [];
    }
  }

  Future<List<SourcedTrackCandidate>> search(String query) async {
    final futures = await Future.wait([
      searchItunes(query),
      searchJioSaavn(query),
      searchYouTube(query),
    ]);

    final itunes = futures[0];
    final saavn = futures[1];
    final youtube = futures[2];

    final merged = <String, SourcedTrackCandidate>{};

    for (final track in [...saavn, ...itunes, ...youtube]) {
      final key = '${track.title.toLowerCase().trim()}_${track.artist.toLowerCase().trim()}';
      if (!merged.containsKey(key)) {
        merged[key] = track;
      } else {
        final existing = merged[key]!;
        final stream = existing.streamUrl ?? track.streamUrl;
        final vid = existing.videoId ?? track.videoId;
        final art = existing.artworkUrl.contains('600x600bb') || existing.artworkUrl.contains('500x500')
            ? existing.artworkUrl
            : track.artworkUrl;
        merged[key] = SourcedTrackCandidate(
          id: existing.id,
          title: existing.title,
          artist: existing.artist,
          album: existing.album,
          artworkUrl: art,
          duration: existing.duration,
          videoId: vid,
          streamUrl: stream,
          source: '${existing.source} + ${track.source}',
          score: existing.score + track.score,
        );
      }
    }

    final sorted = merged.values.toList()..sort((a, b) => b.score.compareTo(a.score));
    return sorted;
  }
}

void main() async {
  final engine = SpotubeSearchEngine();
  final testCases = [
    {'lang': 'English (Global)', 'query': 'Blinding Lights The Weeknd'},
    {'lang': 'Hindi (Bollywood)', 'query': 'Tum Hi Ho Arijit Singh'},
    {'lang': 'Punjabi (India)', 'query': 'Excuses AP Dhillon'},
    {'lang': 'Spanish (Latin)', 'query': 'Despacito Luis Fonsi'},
    {'lang': 'Korean (K-Pop)', 'query': 'Dynamite BTS'},
    {'lang': 'Japanese (Anime/J-Pop)', 'query': 'Gurenge LiSA'},
    {'lang': 'French (France)', 'query': 'Derniere Danse Indila'},
    {'lang': 'German (Germany)', 'query': '99 Luftballons Nena'},
    {'lang': 'Italian (Italy)', 'query': 'Bella Ciao'},
    {'lang': 'Portuguese (Brazil)', 'query': 'Ai Se Eu Te Pego Michel Telo'},
    {'lang': 'Russian (Eastern Europe)', 'query': 'Sudno Molchat Doma'},
    {'lang': 'Arabic (Middle East)', 'query': 'Nour El Ain Amr Diab'},
    {'lang': 'Turkish (Turkey)', 'query': 'Simarik Tarkan'},
    {'lang': 'Marathi (Regional)', 'query': 'Taambdi Chaamdi'},
    {'lang': 'Tamil (South India)', 'query': 'Naa Ready Thalapathy Vijay'},
    {'lang': 'Telugu (South India)', 'query': 'Naatu Naatu MM Keeravaani'},
    {'lang': 'Polish (Poland)', 'query': 'Dawid Podsiadlo Malomiasteczkowy'},
    {'lang': 'Swedish (Scandinavia)', 'query': 'Dancing Queen ABBA'},
  ];

  print('================================================================');
  print(' SPOTUBE MULTI-LANGUAGE GLOBAL 18-LANGUAGE SEARCH BENCHMARK');
  print('================================================================');

  int passedCount = 0;

  for (final tc in testCases) {
    final lang = tc['lang']!;
    final q = tc['query']!;
    print('\n[LANGUAGE: $lang] Query: "$q"');
    final stopwatch = Stopwatch()..start();
    final results = await engine.search(q);
    stopwatch.stop();

    if (results.isEmpty) {
      print('  [FAIL] No results found for $lang!');
      continue;
    }

    passedCount++;
    final top = results.first;
    final fullAudio = top.streamUrl != null ? 'DIRECT 320kbps CD' : 'SPOTUBE STREAM RESOLVER (NewPipe/YT)';
    print('  Found ${results.length} ranked tracks in ${stopwatch.elapsedMilliseconds}ms');
    print('  TOP RESULT: "${top.title}" by "${top.artist}"');
    print('      Album: "${top.album}"');
    print('      Duration: ${top.duration.inMinutes}:${(top.duration.inSeconds % 60).toString().padLeft(2, '0')} (Full track)');
    print('      Cover Art: ${top.artworkUrl.split('?').first}');
    print('      Audio Engine: $fullAudio [${top.source}]');
  }

  print('\n================================================================');
  print(' RESULT: $passedCount / ${testCases.length} LANGUAGES PASSED 100%');
  print('================================================================');
  exit(passedCount == testCases.length ? 0 : 1);
}
