import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();

  // Test 1: Album results
  print("\n--- Testing Saavn Album Results for 'Aashiqui 2' ---");
  final albumUrl = 'https://www.jiosaavn.com/api.php?__call=search.getAlbumResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=Aashiqui%202';
  final albumReq = await client.getUrl(Uri.parse(albumUrl));
  final albumResp = await albumReq.close();
  final albumBody = await albumResp.transform(utf8.decoder).join();
  final albumJson = jsonDecode(albumBody);
  final albums = albumJson['results'] as List? ?? [];
  print("Found ${albums.length} albums:");
  for (final a in albums.take(2)) {
    print("  Album: ${a['title'] ?? a['name']} | Artist: ${a['artist'] ?? a['music']} | Year: ${a['year']} | Image: ${a['image']}");
  }

  // Test 2: Artist results
  print("\n--- Testing Saavn Artist Results for 'Arijit Singh' ---");
  final artistUrl = 'https://www.jiosaavn.com/api.php?__call=search.getArtistResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=Arijit%20Singh';
  final artistReq = await client.getUrl(Uri.parse(artistUrl));
  final artistResp = await artistReq.close();
  final artistBody = await artistResp.transform(utf8.decoder).join();
  final artistJson = jsonDecode(artistBody);
  final artists = artistJson['results'] as List? ?? [];
  print("Found ${artists.length} artists:");
  for (final ar in artists.take(2)) {
    print("  Artist: ${ar['name']} | Role: ${ar['role']} | Image: ${ar['image']}");
  }

  exit(0);
}
