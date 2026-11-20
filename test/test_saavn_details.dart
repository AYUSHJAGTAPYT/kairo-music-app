import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final queries = [
    "Taambdi Chaamdi",
    "Taambdi Chaamdi Kratex",
    "FE!N Travis Scott",
    "Chaleya",
    "Gata Only",
    "Kohram Dhanda",
  ];

  for (final q in queries) {
    print("\n--- Search: '$q' ---");
    final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(q)}';
    final req = await client.getUrl(Uri.parse(url));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    final results = json['results'] as List<dynamic>? ?? [];
    print("Found ${results.length} results:");
    for (int i = 0; i < results.length && i < 3; i++) {
      final r = results[i];
      print("  [$i] ${r['title'] ?? r['song']} | Artist: ${r['primary_artists'] ?? r['singers']} | Dur: ${r['duration']}s");
    }
  }
  exit(0);
}
