import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() async {
  final yt = YoutubeExplode();
  print("Searching for Majboor on YT...");
  final search = await yt.search.search("Majboor Sheheryar Rehan");
  final video = search.first;
  print("Video: ${video.title} (${video.id})");

  final manifest = await yt.videos.streamsClient.getManifest(video.id, ytClients: [YoutubeApiClient.android]);
  final audioStream = manifest.audioOnly.withHighestBitrate();
  final targetUrl = audioStream.url;
  print("Stream URL: $targetUrl");

  final client = HttpClient();

  // Test 1: Range bytes=0- with Android UA
  try {
    final req = await client.getUrl(targetUrl);
    req.headers.set(HttpHeaders.rangeHeader, "bytes=0-");
    req.headers.set(HttpHeaders.userAgentHeader, "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip");
    final res = await req.close();
    print("Test 1 (bytes=0- with Android UA): status = ${res.statusCode}");
  } catch (e) {
    print("Test 1 error: $e");
  }

  // Test 2: Range bytes=0- with Web Browser UA
  try {
    final req = await client.getUrl(targetUrl);
    req.headers.set(HttpHeaders.rangeHeader, "bytes=0-");
    req.headers.set(HttpHeaders.userAgentHeader, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
    final res = await req.close();
    print("Test 2 (bytes=0- with Web UA): status = ${res.statusCode}");
  } catch (e) {
    print("Test 2 error: $e");
  }

  // Test 3: Range bytes=0- with NO User-Agent
  try {
    final req = await client.getUrl(targetUrl);
    req.headers.set(HttpHeaders.rangeHeader, "bytes=0-");
    final res = await req.close();
    print("Test 3 (bytes=0- with NO UA): status = ${res.statusCode}");
  } catch (e) {
    print("Test 3 error: $e");
  }

  // Test 4: Range bytes=0-524287 with Android UA
  try {
    final req = await client.getUrl(targetUrl);
    req.headers.set(HttpHeaders.rangeHeader, "bytes=0-524287");
    req.headers.set(HttpHeaders.userAgentHeader, "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip");
    final res = await req.close();
    print("Test 4 (bytes=0-524287 with Android UA): status = ${res.statusCode}");
  } catch (e) {
    print("Test 4 error: $e");
  }

  yt.close();
  exit(0);
}
