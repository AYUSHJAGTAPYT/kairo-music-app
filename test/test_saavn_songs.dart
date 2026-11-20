import 'dart:convert';
import 'dart:io';
import 'package:dart_des/dart_des.dart';

Future<void> testSong(String title, String artist) async {
  print("\n================== Testing: '$title' by '$artist' ==================");
  final client = HttpClient();
  
  // Test 1: exact query
  // Test 2: cleaned title only
  // Test 3: cleaned title + first word of artist
  final variations = [
    "$title $artist",
    "${title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '').trim()} ${artist.split(RegExp(r'[,&]')).first.trim()}",
    title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '').trim(),
  ];

  bool found = false;
  for (final q in variations) {
    final encoded = Uri.encodeComponent(q);
    final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=$encoded';
    try {
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      final results = json['results'] as List<dynamic>?;
      if (results != null && results.isNotEmpty) {
        final song = results.first as Map<String, dynamic>;
        final enc = song['encrypted_media_url'] as String? ?? (song['more_info'] != null ? song['more_info']['encrypted_media_url'] as String? : null);
        if (enc != null && enc.isNotEmpty) {
          final key = utf8.encode('38346591');
          final bytes = base64.decode(enc.trim());
          final desECB = DES(key: key, mode: DESMode.ECB, paddingType: DESPaddingType.PKCS5);
          final decryptedBytes = desECB.decrypt(bytes);
          final rawDecryptedUrl = utf8.decode(decryptedBytes).trim();
          final url320 = rawDecryptedUrl.replaceAll('_96.mp4', '_320.mp4');
          final dur = song['duration'] ?? 0;
          print("SUCCESS with query '$q'! Song: ${song['song'] ?? song['title']}, Duration: ${dur}s, URL: $url320");
          found = true;
          break;
        }
      } else {
        print("No results on Saavn for query: '$q'");
      }
    } catch (e) {
      print("Error with query '$q': $e");
    }
  }

  if (!found) {
    print("FAILED on Saavn for '$title' - '$artist'");
  }
}

void main() async {
  final songs = [
    {"title": "Illuminati", "artist": "Sushin Shyam, Dabzee"},
    {"title": "Majboor", "artist": "Sheheryar Rehan & Zoha Waseem"},
    {"title": "Taambdi Chaamdi", "artist": "Kratex & Shreyas"},
    {"title": "Gata Only", "artist": "FloyyMenor, Cris MJ"},
    {"title": "KALYANI 🍁 [ Hindi Version ]", "artist": "Dhanda Nyoliwala"},
    {"title": "GYM POWER #ALPHA MALE", "artist": "Phonknight"},
    {"title": "Chaleya (Bollywood Hits)", "artist": "Anirudh, Arijit Singh, Shilpa"},
    {"title": "Tum Hi Ho - I-Pop", "artist": "Mithoon, Arijit Singh"},
    {"title": "BAILA LENTO", "artist": "sma\$her, MC DA\$ILVA"},
    {"title": "Kohram", "artist": "Dhanda Nyoliwala"},
    {"title": "FE!N - Baddie Hits", "artist": "Travis Scott, Playboi Carti"},
  ];

  for (final s in songs) {
    await testSong(s["title"]!, s["artist"]!);
  }
  exit(0);
}
