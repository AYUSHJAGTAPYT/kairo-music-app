import 'dart:convert';
import 'dart:io';
import 'package:dart_des/dart_des.dart';

String cleanString(String input) {
  // Remove emojis and special symbols
  var s = input.replaceAll(RegExp(r'[\u{1F600}-\u{1F64F}\u{1F300}-\u{1F5FF}\u{1F680}-\u{1F6FF}\u{1F1E0}-\u{1F1FF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]', unicode: true), '');
  // Remove brackets, parens, hashtags, dollar signs
  s = s.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '');
  s = s.replaceAll(RegExp(r'[#\$!@%^&*_\-–—+=/\\|<>]'), ' ');
  return s.trim().replaceAll(RegExp(r'\s+'), ' ');
}

Future<void> testFullResolution(String rawTitle, String rawArtist) async {
  final cleanTitle = cleanString(rawTitle);
  final cleanArtist = cleanString(rawArtist).split(RegExp(r'[,&x]')).first.trim();

  print("\n=======================================================");
  print("Raw: '$rawTitle' by '$rawArtist'");
  print("Cleaned: '$cleanTitle' by '$cleanArtist'");

  final client = HttpClient();
  final queries = [
    "$cleanTitle $cleanArtist",
    cleanTitle,
  ];

  bool resolved = false;

  for (final q in queries) {
    if (q.trim().isEmpty) continue;
    final encoded = Uri.encodeComponent(q);
    final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=$encoded';
    try {
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      final results = json['results'] as List<dynamic>?;
      if (results == null || results.isEmpty) continue;

      // Find best match in results
      Map<String, dynamic>? bestMatch;
      for (final r in results) {
        final item = r as Map<String, dynamic>;
        final itemTitle = (item['title'] ?? item['song'] ?? '').toString().toLowerCase();
        final searchWord = cleanTitle.split(' ').first.toLowerCase();
        if (itemTitle.contains(searchWord)) {
          bestMatch = item;
          break;
        }
      }
      bestMatch ??= results.first as Map<String, dynamic>;

      final enc = bestMatch['encrypted_media_url'] as String? ??
          (bestMatch['more_info'] != null ? bestMatch['more_info']['encrypted_media_url'] as String? : null);

      if (enc != null && enc.isNotEmpty) {
        final key = utf8.encode('38346591');
        final bytes = base64.decode(enc.trim());
        final desECB = DES(key: key, mode: DESMode.ECB, paddingType: DESPaddingType.PKCS5);
        final decryptedBytes = desECB.decrypt(bytes);
        final rawDecryptedUrl = utf8.decode(decryptedBytes).trim();
        final url320 = rawDecryptedUrl.replaceAll('_96.mp4', '_320.mp4');
        final duration = int.tryParse(bestMatch['duration']?.toString() ?? '180') ?? 180;
        final matchedTitle = bestMatch['title'] ?? bestMatch['song'];
        final matchedArtist = bestMatch['primary_artists'] ?? bestMatch['singers'];

        print(">>> RESOLVED FULL SONG (${duration}s / ${(duration/60).toStringAsFixed(1)} min)!");
        print("    Track: '$matchedTitle' by '$matchedArtist'");
        print("    320kbps URL: $url320");
        resolved = true;
        break;
      }
    } catch (e) {
      // ignore and try next query
    }
  }

  if (!resolved) {
    print(">>> FAILED ON SAAVN");
  }
}

void main() async {
  final allSongs = [
    {"title": "Majboor", "artist": "Sheheryar Rehan & Zoha Waseem"},
    {"title": "Gata Only", "artist": "FloyyMenor, Cris MJ"},
    {"title": "Illuminati", "artist": "Sushin Shyam, Dabzee"},
    {"title": "Taambdi Chaamdi", "artist": "Kratex & Shreyas"},
    {"title": "KALYANI 🍁 [ Hindi Version ]", "artist": "Dhanda Nyoliwala"},
    {"title": "Chaleya (Bollywood Hits)", "artist": "Anirudh, Arijit Singh, Shilpa"},
    {"title": "GYM POWER #ALPHA MALE", "artist": "SPINALL, DJ Snake & Äyanna"},
    {"title": "BAILA LENTO", "artist": "sma\$her & MC DA\$ILVA"},
    {"title": "Kohram", "artist": "Dhanda Nyoliwala"},
    {"title": "BRAZILIAN PHONK 🔥", "artist": "Phonk Montagem"},
    {"title": "Tum Hi Ho - I-Pop", "artist": "Mithoon, Arijit Singh"},
    {"title": "FE!N - Baddie Hits", "artist": "Travis Scott, Playboi Carti"},
  ];

  for (final s in allSongs) {
    await testFullResolution(s["title"]!, s["artist"]!);
  }
  exit(0);
}
