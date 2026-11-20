import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() async {
  final yt = YoutubeExplode();
  print("Getting stream for Majboor...");
  final search = await yt.search.search("Majboor Sheheryar Rehan");
  final video = search.first;
  final manifest = await yt.videos.streamsClient.getManifest(video.id, ytClients: [YoutubeApiClient.android]);
  final audioStream = manifest.audioOnly.withHighestBitrate();
  final targetUri = audioStream.url;
  print("Upstream target ready. Total stream size = ${audioStream.size.totalBytes} bytes");

  // Spin up test chunking proxy server
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final proxyPort = server.port;
  print("Proxy listening on port $proxyPort");

  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 30);

  final androidUa = YoutubeApiClient.android.payload["context"]?["client"]?["userAgent"] as String? ??
      "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip";

  server.listen((request) async {
    print("Proxy received ${request.method} request with Range: ${request.headers.value(HttpHeaders.rangeHeader)}");

    // 1. Probe total length
    final probeReq = await client.getUrl(targetUri);
    probeReq.headers.set(HttpHeaders.userAgentHeader, androidUa);
    probeReq.headers.set(HttpHeaders.rangeHeader, "bytes=0-0");
    final probeResp = await probeReq.close();
    final cr = probeResp.headers.value(HttpHeaders.contentRangeHeader);
    final totalBytes = int.parse(cr!.split('/').last.trim());
    await probeResp.drain();

    if (request.method == 'HEAD') {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(HttpHeaders.contentLengthHeader, totalBytes);
      request.response.headers.set(HttpHeaders.contentTypeHeader, 'audio/webm');
      request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      await request.response.close();
      print("Proxy answered HEAD: totalBytes=$totalBytes");
      return;
    }

    // Parse client range if any
    int startByte = 0;
    final clientRange = request.headers.value(HttpHeaders.rangeHeader);
    if (clientRange != null && clientRange.startsWith("bytes=")) {
      final parts = clientRange.substring(6).split("-");
      startByte = int.tryParse(parts[0]) ?? 0;
    }

    request.response.statusCode = HttpStatus.partialContent;
    request.response.headers.set(HttpHeaders.contentTypeHeader, 'audio/webm');
    request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    request.response.headers.set(HttpHeaders.contentRangeHeader, "bytes $startByte-${totalBytes - 1}/$totalBytes");
    request.response.headers.set(HttpHeaders.contentLengthHeader, totalBytes - startByte);

    print("Proxy beginning chunked streaming from byte $startByte to $totalBytes...");
    int currentStart = startByte;
    const chunkSize = 512 * 1024; // 512KB per GoogleVideo limit
    int chunkCount = 0;

    try {
      while (currentStart < totalBytes) {
        final currentEnd = min(currentStart + chunkSize - 1, totalBytes - 1);
        final chunkReq = await client.getUrl(targetUri);
        chunkReq.headers.set(HttpHeaders.userAgentHeader, androidUa);
        chunkReq.headers.set(HttpHeaders.rangeHeader, "bytes=$currentStart-$currentEnd");
        final chunkResp = await chunkReq.close();

        if (chunkResp.statusCode != 206) {
          print("ERROR: chunk request returned status ${chunkResp.statusCode}");
          break;
        }

        await request.response.addStream(chunkResp);
        chunkCount++;
        currentStart = currentEnd + 1;
      }
      await request.response.close();
      print("Streamed all $chunkCount chunks ($totalBytes bytes) successfully!");
    } catch (e) {
      print("Streaming exception: $e");
    }
  });

  // Now simulate ExoPlayer connecting to proxy
  print("\n--- Simulating ExoPlayer GET request ---");
  final exoReq = await client.getUrl(Uri.parse("http://127.0.0.1:$proxyPort/stream"));
  exoReq.headers.set(HttpHeaders.rangeHeader, "bytes=0-");
  final exoResp = await exoReq.close();
  print("ExoPlayer received status: ${exoResp.statusCode}");
  print("ExoPlayer Content-Range: ${exoResp.headers.value(HttpHeaders.contentRangeHeader)}");
  print("ExoPlayer Content-Length: ${exoResp.headers.value(HttpHeaders.contentLengthHeader)}");

  int totalBytesReceived = 0;
  await for (final chunk in exoResp) {
    totalBytesReceived += chunk.length;
  }
  print("ExoPlayer finished reading! Total received: $totalBytesReceived bytes");

  await server.close();
  yt.close();
  exit(0);
}
