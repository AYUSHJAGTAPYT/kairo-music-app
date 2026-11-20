import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() async {
  final yt = YoutubeExplode();
  final songs = [
    "FE!N Travis Scott",
    "Taambdi Chaamdi Kratex",
    "Majboor Sheheryar Rehan",
    "Gata Only FloyyMenor",
  ];

  for (final q in songs) {
    print("\n--- Testing search for: $q ---");
    final searchList = await yt.search.search(q);
    if (searchList.isEmpty) {
      print("No YT results for $q");
      continue;
    }
    final video = searchList.first;
    print("Found video: ${video.title} (${video.duration?.inSeconds}s, id: ${video.id})");

    // Try fetching manifest with Web client vs Android client vs TV client
    for (final client in [YoutubeApiClient.android, YoutubeApiClient.ios, YoutubeApiClient.safari]) {
      try {
        final manifest = await yt.videos.streamsClient.getManifest(video.id, ytClients: [client]);
        final audioStream = manifest.audioOnly.withHighestBitrate();
        print("  Client $client: audio bitrate = ${audioStream.bitrate}, size = ${audioStream.size.totalBytes} bytes");

        // Now test HTTP GET with Range: bytes=0-1024
        final req = await HttpClient().getUrl(audioStream.url);
        req.headers.set(HttpHeaders.rangeHeader, "bytes=0-1024");
        req.headers.set(HttpHeaders.userAgentHeader, "Mozilla/5.0 (Windows NT 10.0; Win64; x64)");
        final res = await req.close();
        print("  Client $client: HTTP GET Range: 0-1024 => status ${res.statusCode}");
      } catch (e) {
        print("  Client $client error: $e");
      }
    }
  }
  yt.close();
  exit(0);
}
