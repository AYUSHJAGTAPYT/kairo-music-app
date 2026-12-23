import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_new_pipe_extractor/flutter_new_pipe_extractor.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;
import 'package:dart_des/dart_des.dart';
import 'user_session_service.dart';

class SearchTrack {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String artworkUrl;
  final Duration duration;
  final String? videoId;
  final String? previewUrl;
  final String? fullStreamUrl;
  final String? addedBy;

  const SearchTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.artworkUrl,
    required this.duration,
    this.videoId,
    this.previewUrl,
    this.fullStreamUrl,
    this.addedBy,
  });

  SearchTrack copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? artworkUrl,
    Duration? duration,
    String? videoId,
    String? previewUrl,
    String? fullStreamUrl,
    String? addedBy,
  }) {
    return SearchTrack(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      duration: duration ?? this.duration,
      videoId: videoId ?? this.videoId,
      previewUrl: previewUrl ?? this.previewUrl,
      fullStreamUrl: fullStreamUrl ?? this.fullStreamUrl,
      addedBy: addedBy ?? this.addedBy,
    );
  }
}

class SearchArtist {
  final String id;
  final String name;
  final String artworkUrl;

  const SearchArtist({
    required this.id,
    required this.name,
    required this.artworkUrl,
  });
}

class SearchAlbum {
  final String id;
  final String title;
  final String artist;
  final String artworkUrl;
  final String releaseYear;

  const SearchAlbum({
    required this.id,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.releaseYear,
  });
}

class SearchResults {
  final List<SearchTrack> tracks;
  final List<SearchArtist> artists;
  final List<SearchAlbum> albums;
  final SearchTrack? topResult;
  final bool hadNetworkError;

  const SearchResults({
    this.tracks = const [],
    this.artists = const [],
    this.albums = const [],
    this.topResult,
    this.hadNetworkError = false,
  });

  bool get isEmpty => tracks.isEmpty && artists.isEmpty && albums.isEmpty;
}

/// Spotube-Grade Global Multi-Source Music Search Engine
/// Simultaneously queries:
/// 1. iTunes Global Music API (100M+ international tracks across all languages, pristine studio metadata, 600x600 1:1 HD covers)
/// 2. JioSaavn CDN (320kbps CD lossless stream URLs for Indian & South Asian catalog)
/// 3. NewPipe / YouTube Music Engine (unreleased, indie, anime OSTs, remixes, and ultra-niche regional songs)
/// Applies Spotube relevance scoring & anti-false-positive filtering so any song in the world is found cleanly.
class SearchEngineService {
  static final SearchEngineService _instance = SearchEngineService._internal();
  factory SearchEngineService() => _instance;
  SearchEngineService._internal();

  yt_exp.YoutubeExplode? _yt;
  final http.Client _client = http.Client();
  static const String _desKey = '38346591';

  static final RegExp _officialMusicRegex = RegExp(
    r"official\s(video|audio|music\svideo|lyric\svideo|visualizer)",
    caseSensitive: false,
  );

  static String _unescape(String text) {
    return text
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static String? _decryptSaavnUrl(String? enc) {
    if (enc == null || enc.isEmpty) return null;
    try {
      final key = utf8.encode(_desKey);
      final bytes = base64.decode(enc.trim());
      final desECB = DES(key: key, mode: DESMode.ECB, paddingType: DESPaddingType.PKCS5);
      final decryptedBytes = desECB.decrypt(bytes);
      final rawDecryptedUrl = utf8.decode(decryptedBytes).trim();
      if (!rawDecryptedUrl.startsWith('http')) return null;
      return rawDecryptedUrl.replaceAll('_96.mp4', '_320.mp4');
    } catch (_) {
      return null;
    }
  }

  static String _normalizeDiacritics(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäåā]'), 'a')
        .replaceAll(RegExp(r'[èéêëēę]'), 'e')
        .replaceAll(RegExp(r'[ìíîïī]'), 'i')
        .replaceAll(RegExp(r'[òóôõöō]'), 'o')
        .replaceAll(RegExp(r'[ùúûüū]'), 'u')
        .replaceAll(RegExp(r'[ýÿ]'), 'y')
        .replaceAll(RegExp(r'[çćč]'), 'c')
        .replaceAll(RegExp(r'[ñń]'), 'n')
        .replaceAll(RegExp(r'[śš]'), 's')
        .replaceAll(RegExp(r'[źżž]'), 'z')
        .replaceAll(RegExp(r'[ł]'), 'l')
        .replaceAll(RegExp(r'[đ]'), 'd')
        .replaceAll(RegExp(r'[ß]'), 'ss');
  }

  List<String> _extractTokens(String text) {
    return _normalizeDiacritics(text)
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length > 1)
        .toList();
  }

  /// Spotube Candidate Scoring Algorithm with False-Positive Rejection
  double _calculateRelevanceScore(String title, String artist, List<String> queryTokens) {
    if (queryTokens.isEmpty) return 1.0;

    final tNorm = _normalizeDiacritics(title);
    final aNorm = _normalizeDiacritics(artist);
    final tWords = _extractTokens(title).toSet();
    final aWords = _extractTokens(artist).toSet();

    double matchedCount = 0;
    double score = 0;

    for (final tok in queryTokens) {
      if (tWords.contains(tok)) {
        matchedCount += 1.0;
        score += 4.0;
      } else if (aWords.contains(tok)) {
        matchedCount += 1.0;
        score += 3.0;
      } else if (tok.length > 4 && tNorm.contains(tok)) {
        matchedCount += 0.5;
        score += 1.5;
      } else if (tok.length > 4 && aNorm.contains(tok)) {
        matchedCount += 0.5;
        score += 1.0;
      }
    }

    // Spotube official tag bonus
    if (_officialMusicRegex.hasMatch(tNorm)) {
      score += 1.5;
    }

    // Strict Anti-False-Positive Filter:
    // Discard accidental single-word or partial collisions when multi-word query is searched
    final matchRatio = matchedCount / queryTokens.length;
    if (queryTokens.length >= 3) {
      if (matchedCount < 1.5 && matchRatio < 0.35) {
        return 0.0;
      }
    } else {
      if (matchedCount < 0.5) {
        return 0.0;
      }
    }

    return score;
  }

  /// Global Federated Search across iTunes + JioSaavn + YouTube/NewPipe
  Future<SearchResults> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const SearchResults();

    final queryTokens = _extractTokens(trimmed);

    final List<Map<String, dynamic>> rawTrackCandidates = [];
    final List<SearchArtist> artists = [];
    final List<SearchAlbum> albums = [];
    int networkSuccessCount = 0;
    int networkFailureCount = 0;

    // Concurrently execute Global iTunes + Regional JioSaavn searches
    final futures = <Future<void>>[];

    // 1. iTunes Global Search (Official 100M+ Global Catalog, 600x600 1:1 Album Art)
    futures.add(() async {
      try {
        final itunesUrl = Uri.parse(
          'https://itunes.apple.com/search?term=${Uri.encodeComponent(trimmed)}&entity=song&limit=25',
        );
        final resp = await _client.get(itunesUrl).timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          networkSuccessCount++;
          final data = jsonDecode(resp.body);
          final items = data['results'] as List? ?? [];
          for (final item in items) {
            final title = _unescape((item['trackName'] ?? '').toString());
            final artist = _unescape((item['artistName'] ?? '').toString());
            final album = _unescape((item['collectionName'] ?? '').toString());
            final rawArt = (item['artworkUrl100'] ?? '').toString();
            final artwork = rawArt.replaceAll('100x100bb', '600x600bb');
            final durMs = int.tryParse((item['trackTimeMillis'] ?? 180000).toString()) ?? 180000;
            final prevUrl = (item['previewUrl'] ?? '').toString();

            if (title.isNotEmpty) {
              final score = _calculateRelevanceScore(title, artist, queryTokens);
              if (score > 0) {
                rawTrackCandidates.add({
                  'score': score + 1.0, // High preference for official studio releases
                  'track': SearchTrack(
                    id: 'itunes_${item['trackId'] ?? title}',
                    title: title,
                    artist: artist,
                    album: album,
                    artworkUrl: artwork,
                    duration: Duration(milliseconds: durMs),
                    previewUrl: prevUrl,
                  ),
                });
              }
            }
          }
        }
      } catch (e) {
        networkFailureCount++;
        debugPrint("Spotube Engine: iTunes Global Search error: $e");
      }
    }());

    // 2. iTunes Artists & Albums Search
    futures.add(() async {
      try {
        final itunesArtistUrl = Uri.parse(
          'https://itunes.apple.com/search?term=${Uri.encodeComponent(trimmed)}&entity=musicArtist&limit=6',
        );
        final resp = await _client.get(itunesArtistUrl).timeout(const Duration(seconds: 3));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          final items = data['results'] as List? ?? [];
          for (final item in items) {
            final name = _unescape((item['artistName'] ?? '').toString());
            if (name.isNotEmpty && !artists.any((a) => a.name.toLowerCase() == name.toLowerCase())) {
              final itunesArt = (item['artworkUrl100'] ?? item['artworkUrl60'])?.toString();
              artists.add(SearchArtist(
                id: (item['artistId'] ?? name).toString(),
                name: name,
                artworkUrl: (itunesArt != null && itunesArt.isNotEmpty)
                    ? itunesArt
                    : UserSessionService.getArtistImage(name),
              ));
            }
          }
        }
      } catch (_) {}
    }());

    // 3. JioSaavn Search (320kbps CD Lossless CDN for Indian & South Asian Music)
    futures.add(() async {
      try {
        final saavnTrackUrl = Uri.parse(
          'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(trimmed)}',
        );
        final resp = await _client.get(saavnTrackUrl).timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          networkSuccessCount++;
          final data = jsonDecode(resp.body);
          final items = data['results'] as List? ?? [];
          for (final item in items) {
            final title = _unescape((item['song'] ?? item['title'] ?? '').toString());
            final artist = _unescape((item['primary_artists'] ?? item['singers'] ?? '').toString());
            final album = _unescape((item['album'] ?? (item['more_info']?['album'] ?? '')).toString());
            final rawImage = (item['image'] ?? (item['more_info']?['image'] ?? '')).toString();
            final artwork = rawImage.replaceAll('150x150', '500x500');
            final durationSec = int.tryParse((item['duration'] ?? 180).toString()) ?? 180;
            final enc = (item['encrypted_media_url'] ?? (item['more_info']?['encrypted_media_url'])) as String?;
            final fullStreamUrl = _decryptSaavnUrl(enc);

            if (title.isNotEmpty) {
              final score = _calculateRelevanceScore(title, artist, queryTokens);
              // CRITICAL: Reject JioSaavn fuzzy false positives (e.g. "Tamma Tamma" for Polish queries)
              if (score > 0) {
                rawTrackCandidates.add({
                  'score': score + (fullStreamUrl != null ? 2.0 : 0.0), // Bonus for direct 320kbps lossless
                  'track': SearchTrack(
                    id: 'saavn_${item['id'] ?? title}',
                    title: title,
                    artist: artist,
                    album: album,
                    artworkUrl: artwork,
                    duration: Duration(seconds: durationSec),
                    fullStreamUrl: fullStreamUrl,
                  ),
                });

                // Extract primary artist
                final primaryArtistName = artist.split(',').first.trim();
                if (primaryArtistName.isNotEmpty &&
                    !artists.any((a) => a.name.toLowerCase() == primaryArtistName.toLowerCase())) {
                  artists.add(SearchArtist(
                    id: (item['artist_id'] ?? primaryArtistName).toString(),
                    name: primaryArtistName,
                    artworkUrl: artwork,
                  ));
                }

                // Extract album
                if (album.isNotEmpty && !albums.any((a) => a.title.toLowerCase() == album.toLowerCase())) {
                  final year = (item['year'] ?? (item['more_info']?['year'] ?? '2024')).toString();
                  albums.add(SearchAlbum(
                    id: (item['album_id'] ?? album).toString(),
                    title: album,
                    artist: artist,
                    artworkUrl: artwork,
                    releaseYear: year,
                  ));
                }
              }
            }
          }
        }
      } catch (e) {
        networkFailureCount++;
        debugPrint("Spotube Engine: JioSaavn Track Search error: $e");
      }
    }());

    // 4. Dedicated Artists & Albums from JioSaavn
    futures.add(() async {
      try {
        final saavnArtistUrl = Uri.parse(
          'https://www.jiosaavn.com/api.php?__call=search.getArtistResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(trimmed)}',
        );
        final resp = await _client.get(saavnArtistUrl).timeout(const Duration(seconds: 3));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          final items = data['results'] as List? ?? [];
          for (final ar in items) {
            final name = _unescape((ar['name'] ?? '').toString());
            var image = (ar['image'] ?? '').toString();
            image = image.replaceAll('50x50', '500x500').replaceAll('150x150', '500x500');
            if (name.isNotEmpty && !artists.any((a) => a.name.toLowerCase() == name.toLowerCase())) {
              artists.add(SearchArtist(
                id: (ar['id'] ?? name).toString(),
                name: name,
                artworkUrl: image,
              ));
            }
          }
        }
      } catch (_) {}
    }());

    // Await primary concurrent services
    await Future.wait(futures);

    // Fast-fail if all primary lookups failed due to offline/network loss
    final bool skipOnlineFallback = (networkSuccessCount == 0 && networkFailureCount >= 2);

    // 5. Universal Fallback: If results are empty or scarce and online, query NewPipe / YouTubeExplode
    if (!skipOnlineFallback && (rawTrackCandidates.isEmpty || rawTrackCandidates.length < 3)) {
      try {
        debugPrint("Spotube Engine: Few/zero commercial tracks found for '$trimmed'. Querying YouTube/NewPipe global stream...");
        bool newPipeSucceeded = false;

        if (Platform.isAndroid) {
          try {
            final npResults = await NewPipeExtractor.search(
              trimmed,
              contentFilters: [SearchContentFilters.videos],
            ).timeout(const Duration(seconds: 4));

            final videos = npResults.whereType<VideoSearchResultItem>();
            for (final v in videos) {
              String? vId;
              final uri = Uri.tryParse(v.url);
              if (uri != null && uri.queryParameters.containsKey("v")) {
                vId = uri.queryParameters["v"];
              } else if (v.url.contains("v=")) {
                vId = v.url.split("v=").last.split("&").first;
              }

              String trackTitle = v.name;
              String artistName = v.uploaderName;
              if (trackTitle.contains(' - ')) {
                final parts = trackTitle.split(' - ');
                if (parts.length >= 2) {
                  artistName = parts[0].trim();
                  trackTitle = parts.sublist(1).join(' - ').trim();
                }
              }
              trackTitle = trackTitle
                  .replaceAll(RegExp(r'\((official\s*(music\s*)?video|audio|lyric\s*video|visualizer|mv)\)', caseSensitive: false), '')
                  .replaceAll(RegExp(r'\[(official\s*(music\s*)?video|audio|lyric\s*video|visualizer|mv)\]', caseSensitive: false), '')
                  .trim();

              final artwork = v.thumbnails.isNotEmpty ? v.thumbnails.first.url : "";
              final score = _calculateRelevanceScore(v.name, v.uploaderName, queryTokens);

              rawTrackCandidates.add({
                'score': score > 0 ? score : 1.0,
                'track': SearchTrack(
                  id: 'yt_${vId ?? v.url}',
                  title: trackTitle,
                  artist: artistName,
                  album: "YouTube Music",
                  artworkUrl: artwork,
                  duration: Duration(seconds: v.duration),
                  videoId: vId,
                ),
              });
              newPipeSucceeded = true;
            }
          } catch (npError) {
            debugPrint("NewPipe search fallback error: $npError");
          }
        }

        // Secondary YouTubeExplode fallback if NewPipe didn't produce items
        if (!newPipeSucceeded) {
          _yt ??= yt_exp.YoutubeExplode();
          final searchList = await _yt!.search.search(
            trimmed,
            filter: yt_exp.TypeFilters.video,
          ).timeout(const Duration(seconds: 4));

          for (final video in searchList.take(15)) {
            String trackTitle = video.title;
            String artistName = video.author;
            if (trackTitle.contains(' - ')) {
              final parts = trackTitle.split(' - ');
              if (parts.length >= 2) {
                artistName = parts[0].trim();
                trackTitle = parts.sublist(1).join(' - ').trim();
              }
            }
            trackTitle = trackTitle
                .replaceAll(RegExp(r'\((official\s*(music\s*)?video|audio|lyric\s*video|visualizer|mv)\)', caseSensitive: false), '')
                .replaceAll(RegExp(r'\[(official\s*(music\s*)?video|audio|lyric\s*video|visualizer|mv)\]', caseSensitive: false), '')
                .trim();

            final artwork = video.thumbnails.highResUrl;
            final score = _calculateRelevanceScore(video.title, video.author, queryTokens);

            rawTrackCandidates.add({
              'score': score > 0 ? score : 1.0,
              'track': SearchTrack(
                id: 'yt_${video.id.value}',
                title: trackTitle,
                artist: artistName,
                album: "YouTube Music",
                artworkUrl: artwork,
                duration: video.duration ?? const Duration(minutes: 3),
                videoId: video.id.value,
              ),
            });
          }
        }
      } catch (ytError) {
        debugPrint("Spotube Engine: YouTube global search fallback error: $ytError");
      }
    }

    // 6. Spotube Ranking, Deduplication, and Smart Merging
    rawTrackCandidates.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));

    String normalizeCleanKey(String title, String artist) {
      final t = _normalizeDiacritics(title)
          .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
          .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final aWords = _normalizeDiacritics(artist)
          .replaceAll('&', ' ')
          .replaceAll(',', ' ')
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .split(RegExp(r'\s+'))
          .where((w) => w.length > 2)
          .toList();
      final firstArtist = aWords.isNotEmpty ? aWords.first : '';
      return '$t|$firstArtist';
    }

    final List<SearchTrack> finalTracks = [];
    final Map<String, int> seenKeyIndices = {};

    for (final candidate in rawTrackCandidates) {
      final track = candidate['track'] as SearchTrack;
      final cleanKey = normalizeCleanKey(track.title, track.artist);

      if (!seenKeyIndices.containsKey(cleanKey)) {
        seenKeyIndices[cleanKey] = finalTracks.length;
        finalTracks.add(track);
      } else {
        final existingIdx = seenKeyIndices[cleanKey]!;
        final existing = finalTracks[existingIdx];

        // 1. Studio Artwork Priority: Always upgrade to pristine 600x600 iTunes studio cover
        final bestArtwork = track.artworkUrl.contains('600x600bb')
            ? track.artworkUrl
            : (existing.artworkUrl.contains('600x600bb')
                ? existing.artworkUrl
                : (track.artworkUrl.isNotEmpty ? track.artworkUrl : existing.artworkUrl));

        // 2. Audio Stream Priority: Merge 320kbps CD lossless stream from JioSaavn
        final bestStream = existing.fullStreamUrl ?? track.fullStreamUrl;
        final bestVideoId = existing.videoId ?? track.videoId;

        finalTracks[existingIdx] = existing.copyWith(
          artworkUrl: bestArtwork,
          fullStreamUrl: bestStream,
          videoId: bestVideoId,
        );
      }
    }

    // Determine Top Result
    SearchTrack? top;
    if (finalTracks.isNotEmpty) {
      top = finalTracks.first;
    }

    return SearchResults(
      tracks: finalTracks,
      artists: artists,
      albums: albums,
      topResult: top,
      hadNetworkError: finalTracks.isEmpty && networkSuccessCount == 0 && networkFailureCount > 0,
    );
  }

  /// Fetch tracks for an album using JioSaavn album details or search fallback
  Future<List<SearchTrack>> fetchAlbumTracks(String albumTitle, {String? albumId}) async {
    final List<SearchTrack> tracks = [];

    if (albumId != null && albumId.isNotEmpty) {
      try {
        final albumUrl = Uri.https('www.jiosaavn.com', '/api.php', {
          '__call': 'content.getAlbumDetails',
          '_format': 'json',
          'cc': 'in',
          'albumid': albumId,
        });
        final resp = await _client.get(albumUrl).timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          final list = (data['list'] ?? data['songs']) as List? ?? [];
          for (final item in list) {
            final title = _unescape((item['title'] ?? item['song'] ?? '').toString());
            final artist = _unescape((item['primary_artists'] ?? item['singers'] ?? '').toString());
            final album = _unescape((item['album'] ?? albumTitle).toString());
            final rawImage = (item['image'] ?? '').toString();
            final artwork = rawImage.replaceAll('150x150', '500x500');
            final durationSec = int.tryParse((item['duration'] ?? 180).toString()) ?? 180;
            final enc = (item['encrypted_media_url'] ?? item['more_info']?['encrypted_media_url']) as String?;
            final fullStreamUrl = _decryptSaavnUrl(enc);

            if (title.isNotEmpty) {
              tracks.add(
                SearchTrack(
                  id: (item['id'] ?? title).toString(),
                  title: title,
                  artist: artist,
                  album: album,
                  artworkUrl: artwork,
                  duration: Duration(seconds: durationSec),
                  fullStreamUrl: fullStreamUrl,
                ),
              );
            }
          }
        }
      } catch (e) {
        debugPrint("fetchAlbumTracks getAlbumDetails error: $e");
      }
    }

    if (tracks.isEmpty) {
      final res = await search(albumTitle);
      tracks.addAll(res.tracks);
    }

    return tracks;
  }

  /// Fetch top tracks for an artist with automatic artist ID resolution
  Future<List<SearchTrack>> fetchArtistTopTracks(String artistName, {String? artistId}) async {
    final List<SearchTrack> tracks = [];
    String? resolvedArtistId = artistId;

    // 1. If artistId was not provided, resolve it dynamically via JioSaavn artist search
    if (resolvedArtistId == null || resolvedArtistId.isEmpty) {
      try {
        final searchUrl = Uri.parse(
          'https://www.jiosaavn.com/api.php?__call=search.getArtistResults&_format=json&cc=in&q=${Uri.encodeComponent(artistName)}',
        );
        final searchResp = await _client.get(searchUrl).timeout(const Duration(seconds: 4));
        if (searchResp.statusCode == 200) {
          final sData = jsonDecode(searchResp.body);
          final results = sData['results'] as List? ?? [];
          if (results.isNotEmpty) {
            resolvedArtistId = results.first['id']?.toString();
          }
        }
      } catch (e) {
        debugPrint("resolveArtistId error for '$artistName': $e");
      }
    }

    // 2. Fetch artist page details and extract official top songs
    if (resolvedArtistId != null && resolvedArtistId.isNotEmpty) {
      try {
        final artistUrl = Uri.https('www.jiosaavn.com', '/api.php', {
          '__call': 'artist.getArtistPageDetails',
          '_format': 'json',
          'cc': 'in',
          'artistId': resolvedArtistId,
        });
        final resp = await _client.get(artistUrl).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);

          List<dynamic> rawSongs = [];
          if (data['topSongs'] is Map && (data['topSongs'] as Map)['songs'] is List) {
            rawSongs = (data['topSongs'] as Map)['songs'] as List;
          } else if (data['topSongs'] is List) {
            rawSongs = data['topSongs'] as List;
          } else if (data['top_songs'] is List) {
            rawSongs = data['top_songs'] as List;
          } else if (data['songs'] is List) {
            rawSongs = data['songs'] as List;
          }

          for (final item in rawSongs) {
            if (item is! Map) continue;
            final title = _unescape((item['song'] ?? item['title'] ?? '').toString());
            final artist = _unescape((item['primary_artists'] ?? item['singers'] ?? artistName).toString());
            final album = _unescape((item['album'] ?? '').toString());
            final rawImage = (item['image'] ?? '').toString();
            final artwork = rawImage.replaceAll('150x150', '500x500').replaceAll('50x50', '500x500');
            final durationSec = int.tryParse((item['duration'] ?? 180).toString()) ?? 180;
            final enc = (item['encrypted_media_url'] ?? item['more_info']?['encrypted_media_url']) as String?;
            final fullStreamUrl = _decryptSaavnUrl(enc);

            if (title.isNotEmpty) {
              tracks.add(
                SearchTrack(
                  id: (item['id'] ?? title).toString(),
                  title: title,
                  artist: artist,
                  album: album,
                  artworkUrl: artwork,
                  duration: Duration(seconds: durationSec),
                  fullStreamUrl: fullStreamUrl,
                ),
              );
            }
          }
        }
      } catch (e) {
        debugPrint("fetchArtistTopTracks error for artistId $resolvedArtistId: $e");
      }
    }

    // 3. Fallback: Federated search for artist name if JioSaavn topSongs returned empty
    if (tracks.isEmpty) {
      try {
        final res = await search(artistName);
        tracks.addAll(res.tracks);
      } catch (e) {
        debugPrint("fetchArtistTopTracks search fallback error: $e");
      }
    }

    return tracks;
  }
}
