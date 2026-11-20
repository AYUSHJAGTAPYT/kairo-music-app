import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

void main() async {
  final outDir = Directory(r'C:\Users\rutuj\.gemini\antigravity\brain\6fc03522-626a-499e-b6b3-3193688f349b\covers');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  final client = http.Client();

  final songs = [
    {'lang': 'English', 'query': 'Blinding Lights The Weeknd'},
    {'lang': 'Hindi', 'query': 'Tum Hi Ho Arijit Singh'},
    {'lang': 'Punjabi', 'query': 'Excuses AP Dhillon'},
    {'lang': 'Spanish', 'query': 'Despacito Luis Fonsi'},
    {'lang': 'Korean', 'query': 'Dynamite BTS'},
    {'lang': 'Japanese', 'query': 'Gurenge LiSA'},
    {'lang': 'French', 'query': 'Derniere Danse Indila'},
    {'lang': 'German', 'query': '99 Luftballons Nena'},
    {'lang': 'Italian', 'query': 'Bella Ciao'},
    {'lang': 'Portuguese', 'query': 'Ai Se Eu Te Pego Michel Telo'},
    {'lang': 'Russian', 'query': 'Sudno Molchat Doma'},
    {'lang': 'Arabic', 'query': 'Nour El Ain Amr Diab'},
    {'lang': 'Turkish', 'query': 'Simarik Tarkan'},
    {'lang': 'Marathi', 'query': 'Taambdi Chaamdi'},
    {'lang': 'Tamil', 'query': 'Naa Ready Thalapathy Vijay'},
    {'lang': 'Telugu', 'query': 'Naatu Naatu MM Keeravaani'},
    {'lang': 'Polish', 'query': 'Dawid Podsiadlo Malomiasteczkowy'},
    {'lang': 'Swedish', 'query': 'Dancing Queen ABBA'},
  ];

  print('================================================================');
  print(' DOWNLOADING & VISUALLY AUDITING ALBUM ARTWORK FOR 18 SONGS');
  print('================================================================');

  final inspectionResults = <Map<String, dynamic>>[];

  for (int i = 0; i < songs.length; i++) {
    final s = songs[i];
    final q = s['query']!;
    final lang = s['lang']!;
    final filePrefix = '${(i + 1).toString().padLeft(2, '0')}_${lang.toLowerCase()}';

    String? itunesCoverUrl;
    String? itunesTitle;
    String? itunesAlbum;
    
    // 1. Query iTunes for Official 600x600 Studio Cover
    try {
      final uri = Uri.parse('https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&entity=song&limit=3');
      final res = await client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final list = data['results'] as List? ?? [];
        if (list.isNotEmpty) {
          final top = list.first;
          itunesTitle = top['trackName'];
          itunesAlbum = top['collectionName'];
          final rawArt = top['artworkUrl100'] as String?;
          itunesCoverUrl = rawArt?.replaceAll('100x100bb', '600x600bb');
        }
      }
    } catch (_) {}

    // 2. Query JioSaavn for 500x500 CDN Cover
    String? saavnCoverUrl;
    String? saavnTitle;
    String? saavnAlbum;
    try {
      final uri = Uri.parse('https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(q)}');
      final res = await client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final list = data['results'] as List? ?? [];
        if (list.isNotEmpty) {
          final top = list.first;
          saavnTitle = top['title'] ?? top['song'];
          saavnAlbum = top['album'] ?? top['more_info']?['album'];
          final rawArt = (top['image'] as String?)?.replaceAll('150x150', '500x500');
          saavnCoverUrl = rawArt;
        }
      }
    } catch (_) {}

    // Choose preferred cover: prefer iTunes 600x600 HD studio master, fallback to Saavn
    final chosenUrl = itunesCoverUrl ?? saavnCoverUrl;
    final chosenTitle = itunesTitle ?? saavnTitle ?? q;
    final chosenAlbum = itunesAlbum ?? saavnAlbum ?? 'Single';
    final source = itunesCoverUrl != null ? 'iTunes HD Studio (600x600)' : 'JioSaavn CDN (500x500)';

    int byteLength = 0;
    String localPath = '';
    bool downloadSuccess = false;

    if (chosenUrl != null) {
      try {
        final imgRes = await client.get(Uri.parse(chosenUrl)).timeout(const Duration(seconds: 6));
        if (imgRes.statusCode == 200) {
          byteLength = imgRes.bodyBytes.length;
          final localFile = File('${outDir.path}\\${filePrefix}.jpg');
          await localFile.writeAsBytes(imgRes.bodyBytes);
          localPath = localFile.path;
          downloadSuccess = true;
        }
      } catch (e) {
        print('Error downloading image for $q: $e');
      }
    }

    final result = {
      'index': i + 1,
      'lang': lang,
      'query': q,
      'title': chosenTitle,
      'album': chosenAlbum,
      'source': source,
      'url': chosenUrl,
      'bytes': byteLength,
      'localPath': localPath,
      'success': downloadSuccess,
    };
    inspectionResults.add(result);

    print('[$lang] "$chosenTitle" - "$chosenAlbum"');
    print('  Image Source: $source');
    print('  Size: ${(byteLength / 1024).toStringAsFixed(1)} KB | Status: ${downloadSuccess ? "DOWNLOADED OK" : "FAILED"}');
    print('  File: $localPath\n');
  }

  // Save JSON summary of audited images
  final jsonFile = File('${outDir.path}\\artwork_audit.json');
  await jsonFile.writeAsString(const JsonEncoder.withIndent('  ').convert(inspectionResults));
  print('Saved complete audit to ${jsonFile.path}');
  exit(0);
}
