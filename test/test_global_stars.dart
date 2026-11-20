import 'dart:convert';
import 'dart:io';

void main() async {
  final stars = [
    "Cruel Summer Taylor Swift",
    "Blinding Lights The Weeknd",
    "God's Plan Drake",
    "Starboy The Weeknd",
    "Softly Karan Aujla",
    "295 Sidhu Moose Wala",
    "Lover Diljit Dosanjh",
    "Shape of You Ed Sheeran",
    "Birds of a Feather Billie Eilish",
    "Not Like Us Kendrick Lamar",
  ];

  final client = HttpClient();

  for (final q in stars) {
    final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(q)}';
    final req = await client.getUrl(Uri.parse(url));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    final results = json['results'] as List<dynamic>? ?? [];
    if (results.isNotEmpty) {
      final r = results.first;
      final dur = r['duration'] ?? 0;
      print("SUCCESS: '$q' => ${r['title'] ?? r['song']} (${dur}s / ${(int.parse(dur.toString())/60).toStringAsFixed(1)} min)");
    } else {
      print("NOT FOUND: '$q'");
    }
  }
  exit(0);
}
