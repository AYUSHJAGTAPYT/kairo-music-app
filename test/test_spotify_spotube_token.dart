import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  try {
    print("Testing Spotify Web anonymous token endpoint (used by Spotube)...");
    final req = await client.getUrl(Uri.parse("https://open.spotify.com/get_access_token?reason=transport&productType=web_player"));
    req.headers.set(HttpHeaders.userAgentHeader, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36");
    final res = await req.close();
    print("Status code: ${res.statusCode}");
    final body = await res.transform(utf8.decoder).join();
    print("Body length: ${body.length}");
    final json = jsonDecode(body);
    print("Access token present: ${json.containsKey('accessToken')}");
    if (json.containsKey('accessToken')) {
      final token = json['accessToken'];
      print("Token preview: ${token.substring(0, 20)}...");
      print("Token clientId: ${json['clientId']}");

      // Now test Spotify official search API with this token!
      print("\nTesting Spotify API search for 'Arijit Singh'...");
      final searchReq = await client.getUrl(Uri.parse("https://api.spotify.com/v1/search?q=Arijit%20Singh&type=track,artist,album&limit=5"));
      searchReq.headers.set(HttpHeaders.authorizationHeader, "Bearer $token");
      final searchRes = await searchReq.close();
      print("Spotify Search status: ${searchRes.statusCode}");
      final searchBody = await searchRes.transform(utf8.decoder).join();
      final searchJson = jsonDecode(searchBody);
      final tracks = searchJson['tracks']?['items'] as List? ?? [];
      print("Found ${tracks.length} Spotify tracks:");
      for (final t in tracks) {
        print("  - ${t['name']} by ${t['artists']?[0]?['name']} (duration: ${t['duration_ms'] ~/ 1000}s, album: ${t['album']?['name']})");
      }
    }
  } catch (e) {
    print("Error: $e");
  }
  exit(0);
}
