import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_new_pipe_extractor/flutter_new_pipe_extractor.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;
import 'saavn_audio_service.dart';

enum DownloadStatus {
  idle,
  queued,
  downloading,
  completed,
  failed,
}

class TrackDownloadItem {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String artworkUrl;
  final Duration duration;
  final String? directStreamUrl;

  DownloadStatus status;
  double progress; // 0.0 to 1.0
  int receivedBytes;
  int totalBytes;
  String? localFilePath;
  DateTime? completedAt;
  String? error;

  TrackDownloadItem({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.artworkUrl = '',
    this.duration = const Duration(minutes: 3),
    this.directStreamUrl,
    this.status = DownloadStatus.idle,
    this.progress = 0.0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.localFilePath,
    this.completedAt,
    this.error,
  });

  TrackDownloadItem copyWith({
    DownloadStatus? status,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    String? localFilePath,
    DateTime? completedAt,
    String? error,
  }) {
    return TrackDownloadItem(
      id: id,
      title: title,
      artist: artist,
      album: album,
      artworkUrl: artworkUrl,
      duration: duration,
      directStreamUrl: directStreamUrl,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      localFilePath: localFilePath ?? this.localFilePath,
      completedAt: completedAt ?? this.completedAt,
      error: error ?? this.error,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'artworkUrl': artworkUrl,
    'durationSeconds': duration.inSeconds,
    'directStreamUrl': directStreamUrl,
    'localFilePath': localFilePath,
    'totalBytes': totalBytes,
    'completedAt': completedAt?.toIso8601String(),
  };

  factory TrackDownloadItem.fromJson(Map<String, dynamic> json) => TrackDownloadItem(
    id: json['id'] as String,
    title: json['title'] as String,
    artist: json['artist'] as String,
    album: json['album'] as String? ?? '',
    artworkUrl: json['artworkUrl'] as String? ?? '',
    duration: Duration(seconds: json['durationSeconds'] as int? ?? 180),
    directStreamUrl: json['directStreamUrl'] as String?,
    status: DownloadStatus.completed,
    progress: 1.0,
    receivedBytes: json['totalBytes'] as int? ?? 0,
    totalBytes: json['totalBytes'] as int? ?? 0,
    localFilePath: json['localFilePath'] as String?,
    completedAt: json['completedAt'] != null ? DateTime.tryParse(json['completedAt'] as String) : null,
  );
}

class DownloadManagerState {
  final Map<String, TrackDownloadItem> activeDownloads; // queued or downloading
  final Map<String, TrackDownloadItem> completedDownloads; // saved offline
  final Map<String, TrackDownloadItem> failedDownloads; // failed tracks
  final TrackDownloadItem? currentTrack;
  final int batchCompletedCount;
  final int batchTotalCount;

  const DownloadManagerState({
    this.activeDownloads = const {},
    this.completedDownloads = const {},
    this.failedDownloads = const {},
    this.currentTrack,
    this.batchCompletedCount = 0,
    this.batchTotalCount = 0,
  });

  bool get isDownloading => activeDownloads.isNotEmpty;

  double get overallProgress {
    if (batchTotalCount == 0) return 0.0;
    final completedFraction = batchCompletedCount / batchTotalCount;
    final currentFraction = (currentTrack != null ? currentTrack!.progress : 0.0) / batchTotalCount;
    return (completedFraction + currentFraction).clamp(0.0, 1.0);
  }

  int get totalCompletedCount => completedDownloads.length;

  int get totalStorageBytes {
    int total = 0;
    for (final item in completedDownloads.values) {
      total += item.totalBytes;
    }
    return total;
  }
}

class DownloadManagerService {
  static final DownloadManagerService _instance = DownloadManagerService._internal();
  factory DownloadManagerService() => _instance;
  static DownloadManagerService get instance => _instance;

  DownloadManagerService._internal();

  final Map<String, TrackDownloadItem> _activeDownloads = {};
  final Map<String, TrackDownloadItem> _completedDownloads = {};
  final Map<String, TrackDownloadItem> _failedDownloads = {};
  final List<String> _downloadQueue = [];
  final Set<String> _cancelledIds = {};
  bool _isWorkerRunning = false;
  TrackDownloadItem? _currentDownloadingTrack;
  int _batchCompletedCount = 0;
  int _batchTotalCount = 0;

  http.Client? _activeClient;
  Future<void> _manifestWriteChain = Future.value();
  static bool _newPipeReady = false;

  final StreamController<DownloadManagerState> _stateController = StreamController<DownloadManagerState>.broadcast();
  Stream<DownloadManagerState> get stateStream => _stateController.stream;
  Map<String, TrackDownloadItem> get failedDownloads => Map.unmodifiable(_failedDownloads);

  DownloadManagerState get currentState => DownloadManagerState(
    activeDownloads: Map.unmodifiable(_activeDownloads),
    completedDownloads: Map.unmodifiable(_completedDownloads),
    failedDownloads: Map.unmodifiable(_failedDownloads),
    currentTrack: _currentDownloadingTrack,
    batchCompletedCount: _batchCompletedCount,
    batchTotalCount: _batchTotalCount,
  );

  static String generateTrackId(String title, String artist) {
    final raw = "${title.trim().toLowerCase()}___${artist.trim().toLowerCase()}";
    return md5.convert(utf8.encode(raw)).toString();
  }

  static String _primaryArtistKey(String title, String artist) {
    final primaryArtist = artist.split(RegExp(r'[,&]|feat\.|ft\.', caseSensitive: false)).first.trim().toLowerCase();
    final raw = "${title.trim().toLowerCase()}___$primaryArtist";
    return md5.convert(utf8.encode(raw)).toString();
  }

  TrackDownloadItem? _findCompletedMatch(String title, String artist) {
    final exact = _completedDownloads[generateTrackId(title, artist)];
    if (exact != null) return exact;
    final cleanTitle = title.trim().toLowerCase();
    final primaryKey = _primaryArtistKey(title, artist);
    final byPrimary = _completedDownloads[primaryKey];
    if (byPrimary != null) return byPrimary;
    for (final item in _completedDownloads.values) {
      if (item.title.trim().toLowerCase() == cleanTitle) {
        final itemArtist = item.artist.trim().toLowerCase();
        final reqArtist = artist.trim().toLowerCase();
        if (itemArtist.isEmpty || reqArtist.isEmpty || itemArtist.contains(reqArtist) || reqArtist.contains(itemArtist)) {
          return item;
        }
      }
    }
    return null;
  }

  Future<void> init() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final manifestFile = File('${appDir.path}/offline_manifest.json');
      if (await manifestFile.exists()) {
        final content = await manifestFile.readAsString();
        final list = jsonDecode(content) as List<dynamic>;
        for (final item in list) {
          if (item is! Map) continue;
          final track = TrackDownloadItem.fromJson(Map<String, dynamic>.from(item));
          if (track.localFilePath != null) {
            final file = File(track.localFilePath!);
            if (file.existsSync() && file.lengthSync() > 1024) {
              _completedDownloads[track.id] = track;
            }
          }
        }
        debugPrint("[DownloadManager] Restored ${_completedDownloads.length} offline tracks from disk manifest.");
      }
    } catch (e) {
      debugPrint("[DownloadManager] Init error: $e");
    }
    _broadcast();
  }

  Future<void> _saveManifest() {
    final next = _manifestWriteChain.then((_) async {
      try {
        final appDir = await getApplicationDocumentsDirectory();
        final tmpFile = File('${appDir.path}/offline_manifest.json.tmp');
        final manifestFile = File('${appDir.path}/offline_manifest.json');
        final list = _completedDownloads.values.map((item) => item.toJson()).toList();
        await tmpFile.writeAsString(jsonEncode(list));
        await tmpFile.rename(manifestFile.path);
      } catch (e) {
        debugPrint("[DownloadManager] Manifest write error: $e");
      }
    });
    _manifestWriteChain = next;
    return next;
  }

  void _broadcast() {
    if (!_stateController.isClosed) {
      _stateController.add(currentState);
    }
  }

  bool isTrackDownloaded(String title, String artist) {
    final item = _findCompletedMatch(title, artist);
    if (item == null || item.localFilePath == null) return false;
    final file = File(item.localFilePath!);
    return file.existsSync() && file.lengthSync() > 1024;
  }

  bool isTrackDownloading(String title, String artist) {
    final id = generateTrackId(title, artist);
    return _activeDownloads.containsKey(id);
  }

  TrackDownloadItem? getTrackDownloadItem(String title, String artist) {
    final id = generateTrackId(title, artist);
    return _activeDownloads[id] ?? _findCompletedMatch(title, artist) ?? _failedDownloads[id];
  }

  File? getOfflineAudioFile(String title, String artist) {
    final item = _findCompletedMatch(title, artist);
    if (item != null && item.localFilePath != null) {
      final file = File(item.localFilePath!);
      if (file.existsSync() && file.lengthSync() > 1024) {
        return file;
      }
    }
    return null;
  }

  Future<void> downloadTrack({
    required String title,
    required String artist,
    String album = '',
    String artworkUrl = '',
    Duration duration = const Duration(minutes: 3),
    String? directStreamUrl,
  }) async {
    final id = generateTrackId(title, artist);

    if (isTrackDownloaded(title, artist)) {
      debugPrint("[DownloadManager] '$title' is already downloaded.");
      return;
    }

    if (_activeDownloads.containsKey(id)) {
      debugPrint("[DownloadManager] '$title' is already in download queue.");
      return;
    }

    final item = TrackDownloadItem(
      id: id,
      title: title,
      artist: artist,
      album: album,
      artworkUrl: artworkUrl,
      duration: duration,
      directStreamUrl: directStreamUrl,
      status: DownloadStatus.queued,
    );

    _activeDownloads[id] = item;
    _downloadQueue.add(id);

    if (_batchTotalCount == 0 || _batchCompletedCount >= _batchTotalCount) {
      _batchTotalCount = 1;
      _batchCompletedCount = 0;
    } else {
      _batchTotalCount++;
    }

    _broadcast();
    _processQueue();
  }

  Future<void> downloadPlaylist({
    required String playlistTitle,
    required List<Map<String, dynamic>> tracks,
  }) async {
    int addedCount = 0;
    for (final t in tracks) {
      final title = t['title'] as String? ?? '';
      final artist = t['artist'] as String? ?? '';
      if (title.isEmpty || isTrackDownloaded(title, artist)) continue;

      final id = generateTrackId(title, artist);
      if (_activeDownloads.containsKey(id)) continue;

      final item = TrackDownloadItem(
        id: id,
        title: title,
        artist: artist,
        album: t['album'] as String? ?? playlistTitle,
        artworkUrl: t['artworkUrl'] as String? ?? '',
        duration: Duration(seconds: t['durationSeconds'] as int? ?? 180),
        directStreamUrl: t['fullStreamUrl'] as String?,
        status: DownloadStatus.queued,
      );

      _activeDownloads[id] = item;
      _downloadQueue.add(id);
      addedCount++;
    }

    if (addedCount > 0) {
      _batchTotalCount += addedCount;
      _broadcast();
      _processQueue();
    }
  }

  Future<void> _processQueue() async {
    if (_isWorkerRunning) return;
    _isWorkerRunning = true;

    try {
      while (_downloadQueue.isNotEmpty) {
        final nextId = _downloadQueue.removeAt(0);
        if (_cancelledIds.contains(nextId)) {
          _cancelledIds.remove(nextId);
          _activeDownloads.remove(nextId);
          continue;
        }
        final item = _activeDownloads[nextId];
        if (item == null) continue;

        _failedDownloads.remove(nextId);
        _currentDownloadingTrack = item;
        item.status = DownloadStatus.downloading;
        _broadcast();

        try {
          await _performDownload(item);
          if (item.status == DownloadStatus.completed && !_cancelledIds.contains(nextId)) {
            _activeDownloads.remove(nextId);
            _completedDownloads[nextId] = item;
            _batchCompletedCount++;
            await _saveManifest();
          } else {
            _activeDownloads.remove(nextId);
          }
        } catch (e) {
          debugPrint("[DownloadManager] Error downloading ${item.title}: $e");
          item.status = DownloadStatus.failed;
          item.error = e.toString();
          _activeDownloads.remove(nextId);
          _failedDownloads[nextId] = item;
        } finally {
          _cancelledIds.remove(nextId);
          _currentDownloadingTrack = null;
          _broadcast();
        }
      }
    } finally {
      _isWorkerRunning = false;
      _currentDownloadingTrack = null;
      _batchTotalCount = 0;
      _batchCompletedCount = 0;
      _broadcast();
    }
  }

  Future<void> _performDownload(TrackDownloadItem item) async {
    if (_cancelledIds.contains(item.id)) {
      item.status = DownloadStatus.idle;
      return;
    }

    String? streamUrl = item.directStreamUrl;

    // 1. First probe JioSaavn 320kbps CD stream
    if (streamUrl == null || streamUrl.isEmpty) {
      try {
        final saavn = await SaavnAudioService.findFullTrack(item.title, item.artist);
        if (_cancelledIds.contains(item.id)) return;
        if (saavn != null && saavn.streamUrl.isNotEmpty) {
          streamUrl = saavn.streamUrl;
        }
      } catch (e) {
        debugPrint("[DownloadManager] JioSaavn lookup error: $e");
      }
    }

    // 2. Fallback to NewPipe Extractor on Android
    if ((streamUrl == null || streamUrl.isEmpty) && Platform.isAndroid) {
      try {
        if (!_newPipeReady) {
          await NewPipeExtractor.init();
          _newPipeReady = true;
        }
        final query = "${item.title} ${item.artist} audio";
        final searchResults = await NewPipeExtractor.search(
          query,
          contentFilters: [SearchContentFilters.videos],
        ).timeout(const Duration(seconds: 4));
        if (_cancelledIds.contains(item.id)) return;

        final videoItems = searchResults.whereType<VideoSearchResultItem>().toList();
        if (videoItems.isNotEmpty) {
          final targetUrl = videoItems.first.url;
          final parsed = Uri.tryParse(targetUrl);
          String targetId = targetUrl;
          if (parsed != null && parsed.queryParameters.containsKey('v')) {
            targetId = parsed.queryParameters['v']!;
          } else if (parsed != null && parsed.pathSegments.isNotEmpty) {
            targetId = parsed.pathSegments.last;
          }
          final videoInfo = await NewPipeExtractor.getVideoInfo(targetId).timeout(const Duration(seconds: 5));
          if (_cancelledIds.contains(item.id)) return;
          if (videoInfo.audioStreams.isNotEmpty) {
            final audioStreams = List<AudioStream>.from(videoInfo.audioStreams);
            audioStreams.sort((a, b) => b.bitrate.compareTo(a.bitrate));
            streamUrl = audioStreams.first.content;
          }
        }
      } catch (e) {
        debugPrint("[DownloadManager] NewPipe lookup error: $e");
      }
    }

    // 3. Fallback to YoutubeExplode for resilient offline saving
    if (streamUrl == null || streamUrl.isEmpty) {
      yt_exp.YoutubeExplode? yt;
      try {
        yt = yt_exp.YoutubeExplode();
        final results = await yt.search
            .search("${item.title} ${item.artist} audio", filter: yt_exp.TypeFilters.video)
            .timeout(const Duration(seconds: 5));
        if (_cancelledIds.contains(item.id)) return;
        if (results.isNotEmpty) {
          final manifest = await yt.videos.streamsClient
              .getManifest(results.first.id, ytClients: [yt_exp.YoutubeApiClient.android])
              .timeout(const Duration(seconds: 5));
          streamUrl = manifest.audioOnly.withHighestBitrate().url.toString();
        }
      } catch (e) {
        debugPrint("[DownloadManager] YoutubeExplode fallback error: $e");
      } finally {
        yt?.close();
      }
    }

    if (_cancelledIds.contains(item.id)) {
      item.status = DownloadStatus.idle;
      return;
    }

    if (streamUrl == null || streamUrl.isEmpty) {
      throw Exception("Could not resolve audio stream URL for '${item.title}'");
    }

    final appDir = await getApplicationDocumentsDirectory();
    final offlineDir = Directory('${appDir.path}/offline_tracks');
    if (!await offlineDir.exists()) {
      await offlineDir.create(recursive: true);
    }

    final ext = streamUrl.contains('.webm') ? 'webm' : 'm4a';
    final localPath = '${offlineDir.path}/${item.id}.$ext';
    final targetFile = File(localPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    final client = http.Client();
    _activeClient = client;
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(streamUrl));
      request.headers['User-Agent'] = 'com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip';

      final response = await client.send(request).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw Exception("HTTP error ${response.statusCode} while downloading audio");
      }

      final contentLength = response.contentLength ?? 0;
      item.totalBytes = contentLength;

      final fileSink = targetFile.openWrite();
      sink = fileSink;
      int received = 0;
      DateTime lastBroadcast = DateTime.now();

      await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
        if (_cancelledIds.contains(item.id)) {
          await fileSink.close();
          sink = null;
          if (await targetFile.exists()) await targetFile.delete();
          item.status = DownloadStatus.idle;
          return;
        }

        fileSink.add(chunk);
        received += chunk.length;
        item.receivedBytes = received;
        item.progress = contentLength > 0 ? (received / contentLength).clamp(0.0, 1.0) : 0.5;

        final now = DateTime.now();
        if (now.difference(lastBroadcast).inMilliseconds > 250) {
          lastBroadcast = now;
          _broadcast();
        }
      }

      await fileSink.flush();
      await fileSink.close();
      sink = null;

      if (received < 1024) {
        if (await targetFile.exists()) await targetFile.delete();
        throw Exception("Downloaded audio file incomplete ($received bytes)");
      }

      item.status = DownloadStatus.completed;
      item.progress = 1.0;
      item.localFilePath = targetFile.path;
      item.completedAt = DateTime.now();
      item.totalBytes = received;
      debugPrint("[DownloadManager] Completed download: ${item.title} ($received bytes)");
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      if (await targetFile.exists()) await targetFile.delete();
      rethrow;
    } finally {
      try {
        client.close();
      } catch (_) {}
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
    }
  }

  void cancelDownload(String trackId) {
    _cancelledIds.add(trackId);
    if (_currentDownloadingTrack?.id == trackId) {
      _activeClient?.close();
      _currentDownloadingTrack = null;
    }
    _downloadQueue.remove(trackId);
    if (_activeDownloads.remove(trackId) != null && _batchTotalCount > 0) {
      _batchTotalCount = (_batchTotalCount - 1).clamp(0, 100000);
    }
    _broadcast();
  }

  void cancelAll() {
    for (final id in _activeDownloads.keys) {
      _cancelledIds.add(id);
    }
    if (_currentDownloadingTrack != null) {
      _cancelledIds.add(_currentDownloadingTrack!.id);
    }
    _activeClient?.close();
    _downloadQueue.clear();
    _activeDownloads.clear();
    _currentDownloadingTrack = null;
    _batchTotalCount = 0;
    _batchCompletedCount = 0;
    _broadcast();
  }

  Future<void> deleteDownload(String title, String artist) async {
    final match = _findCompletedMatch(title, artist);
    final id = match?.id ?? generateTrackId(title, artist);
    final item = _completedDownloads.remove(id);
    if (item != null && item.localFilePath != null) {
      final file = File(item.localFilePath!);
      if (await file.exists()) {
        await file.delete();
      }
      await _saveManifest();
      _broadcast();
    }
  }

  Future<void> deleteAllDownloads() async {
    for (final item in _completedDownloads.values) {
      if (item.localFilePath != null) {
        final file = File(item.localFilePath!);
        if (await file.exists()) {
          await file.delete();
        }
      }
    }
    _completedDownloads.clear();
    await _saveManifest();
    _broadcast();
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return "0 MB";
    if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(1)} KB";
    }
    return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
  }
}
