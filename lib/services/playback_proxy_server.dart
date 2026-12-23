import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Lightweight local HTTP audio stream proxy for uninterrupted media playback.
/// Intercepts audio stream requests and forwards both HEAD and GET with authentic mobile streaming headers
/// so audio players never encounter HTTP 403 Forbidden errors and play full-length songs.
class PlaybackProxyServer {
  static final PlaybackProxyServer _instance = PlaybackProxyServer._internal();
  factory PlaybackProxyServer() => _instance;

  HttpServer? _server;
  int _port = 0;
  Completer<int>? _startCompleter;

  final HttpClient _client = HttpClient()
    ..idleTimeout = const Duration(seconds: 45)
    ..connectionTimeout = const Duration(seconds: 15);

  PlaybackProxyServer._internal();

  int get port => _port;
  bool get isRunning => _server != null;

  static bool _isAllowedAudioUri(Uri? uri) {
    if (uri == null || !uri.hasScheme || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    final host = uri.host.toLowerCase();
    return host.endsWith('.googlevideo.com') ||
        host.endsWith('.youtube.com') ||
        host.endsWith('.saavncdn.com') ||
        host.endsWith('.jiosaavn.com') ||
        host.endsWith('.mzstatic.com') ||
        host.endsWith('.scdn.co');
  }

  /// Ensures the proxy server is running and returns its loopback port
  Future<int> ensureStarted() async {
    if (_server != null) return _port;
    if (_startCompleter != null) {
      return _startCompleter!.future;
    }

    final completer = Completer<int>();
    _startCompleter = completer;
    try {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _port = _server!.port;
      _server!.listen(_handleRequest, onError: (_) {});
      completer.complete(_port);
      return _port;
    } catch (e) {
      completer.complete(0);
      return 0;
    } finally {
      _startCompleter = null;
    }
  }

  /// Converts any remote audio stream URL into a proxied loopback URL
  String getProxiedUrl(String targetUrl) {
    if (_port == 0) return targetUrl;
    return "http://127.0.0.1:$_port/stream?url=${Uri.encodeComponent(targetUrl)}";
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final queryUrl = request.uri.queryParameters['url'];
    if (queryUrl == null || queryUrl.isEmpty) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    try {
      var targetUri = Uri.tryParse(queryUrl);
      if (!_isAllowedAudioUri(targetUri)) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.write("Forbidden audio stream source");
        await request.response.close();
        return;
      }

      final isHead = request.method == 'HEAD';

      // Authentic mobile streaming client User-Agent
      final androidUa = YoutubeApiClient.android.payload["context"]?["client"]?["userAgent"] as String? ??
          "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip";

      HttpClientResponse? upstreamResp;
      for (int hop = 0; hop < 4; hop++) {
        final clientReq = await _client.getUrl(targetUri!).timeout(const Duration(seconds: 12));
        clientReq.followRedirects = false;
        clientReq.headers.set(HttpHeaders.userAgentHeader, androidUa);
        clientReq.headers.set(HttpHeaders.connectionHeader, "keep-alive");

        if (isHead) {
          clientReq.headers.set(HttpHeaders.rangeHeader, "bytes=0-0");
        } else {
          final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
          if (rangeHeader != null) {
            clientReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
          }
        }

        final resp = await clientReq.close().timeout(const Duration(seconds: 15));
        if (resp.statusCode >= 300 && resp.statusCode < 400) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain();
          if (loc == null) {
            upstreamResp = resp;
            break;
          }
          final nextUri = targetUri.resolve(loc);
          if (!_isAllowedAudioUri(nextUri)) {
            request.response.statusCode = HttpStatus.forbidden;
            await request.response.close();
            return;
          }
          targetUri = nextUri;
          continue;
        }
        upstreamResp = resp;
        break;
      }

      if (upstreamResp == null) {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
        return;
      }

      if (isHead) {
        if (upstreamResp.statusCode >= 400) {
          request.response.statusCode = upstreamResp.statusCode;
          await upstreamResp.drain();
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          upstreamResp.headers.contentType?.toString() ?? 'audio/webm',
        );

        final cr = upstreamResp.headers.value(HttpHeaders.contentRangeHeader);
        if (cr != null && cr.contains('/')) {
          final totalBytes = cr.split('/').last.trim();
          request.response.headers.set(HttpHeaders.contentLengthHeader, totalBytes);
        }
        await upstreamResp.drain();
        await request.response.close();
      } else {
        request.response.statusCode = upstreamResp.statusCode;

        // Forward vital streaming headers to ExoPlayer
        upstreamResp.headers.forEach((name, values) {
          final lower = name.toLowerCase();
          if (lower == 'content-type' ||
              lower == 'content-length' ||
              lower == 'content-range' ||
              lower == 'accept-ranges') {
            for (final value in values) {
              request.response.headers.add(name, value);
            }
          }
        });

        // Stream entire song audio chunks to ExoPlayer
        await upstreamResp.pipe(request.response);
      }
    } catch (e) {
      debugPrint("PlaybackProxyServer streaming error: $e");
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  void stop() {
    _server?.close(force: true);
    _server = null;
    _port = 0;
  }
}
