import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_new_pipe_extractor/flutter_new_pipe_extractor.dart';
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
  final TrackDownloadItem? currentTrack;
  final int batchCompletedCount;
  final int batchTotalCount;

  const DownloadManagerState({
    this.activeDownloads = const {},
    this.completedDownloads = const {},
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
  final List<String> _downloadQueue = [];
  bool _isWorkerRunning = false;
  TrackDownloadItem? _currentDownloadingTrack;
  int _batchCompletedCount = 0;
  int _batchTotalCount = 0;

  http.Client? _activeClient;
  bool _isCancelled = false;

  final StreamController<DownloadManagerState> _stateController = StreamController<DownloadManagerState>.broadcast();
  Stream<DownloadManagerState> get stateStream => _stateController.stream;

  DownloadManagerState get currentState => DownloadManagerState(
    activeDownloads: Map.unmodifiable(_activeDownloads),
    completedDownloads: Map.unmodifiable(_completedDownloads),
    currentTrack: _currentDownloadingTrack,
    batchCompletedCount: _batchCompletedCount,
    batchTotalCount: _batchTotalCount,
  );

  static String generateTrackId(String title, String artist) {
    final raw = "${title.trim().toLowerCase()}___${artist.trim().toLowerCase()}";
    return md5.convert(utf8.encode(raw)).toString();
  }

  Future<void> init() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final manifestFile = File('${appDir.path}/offline_manifest.json');
      if (await manifestFile.exists()) {
        final content = await manifestFile.readAsString();
        final list = jsonDecode(content) as List<dynamic>;
        for (final item in list) {
          final track = TrackDownloadItem.fromJson(item as Map<String, dynamic>);
          if (track.localFilePath != null && File(track.localFilePath!).existsSync()) {
            _completedDownloads[track.id] = track;
          }
        }
        debugPrint("[DownloadManager] Restored ${_completedDownloads.length} offline tracks from disk manifest.");
      }
    } catch (e) {
      debugPrint("[DownloadManager] Init error: $e");
    }
    _broadcast();
  }

  Future<void> _saveManifest() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final manifestFile = File('${appDir.path}/offline_manifest.json');
      final list = _completedDownloads.values.map((item) => item.toJson()).toList();
      await manifestFile.writeAsString(jsonEncode(list));
    } catch (e) {
      debugPrint("[DownloadManager] Manifest write error: $e");
    }
  }

  void _broadcast() {
    if (!_stateController.isClosed) {
      _stateController.add(currentState);
    }
  }

  bool isTrackDownloaded(String title, String artist) {
    final id = generateTrackId(title, artist);
    final item = _completedDownloads[id];
    return item != null && item.localFilePath != null && File(item.localFilePath!).existsSync();
  }

  bool isTrackDownloading(String title, String artist) {
    final id = generateTrackId(title, artist);
    return _activeDownloads.containsKey(id);
  }

  TrackDownloadItem? getTrackDownloadItem(String title, String artist) {
    final id = generateTrackId(title, artist);
    return _activeDownloads[id] ?? _completedDownloads[id];
  }

  File? getOfflineAudioFile(String title, String artist) {
    final id = generateTrackId(title, artist);
    final item = _completedDownloads[id];
    if (item != null && item.localFilePath != null) {
      final file = File(item.localFilePath!);
      if (file.existsSync()) {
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

    while (_downloadQueue.isNotEmpty) {
      final nextId = _downloadQueue.removeAt(0);
      final item = _activeDownloads[nextId];
      if (item == null) continue;

      _currentDownloadingTrack = item;
      item.status = DownloadStatus.downloading;
      _broadcast();

      try {
        await _performDownload(item);
        if (item.status == DownloadStatus.completed) {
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
      }

      _currentDownloadingTrack = null;
      _broadcast();
    }

    _isWorkerRunning = false;
    _batchTotalCount = 0;
    _batchCompletedCount = 0;
    _broadcast();
  }

  Future<void> _performDownload(TrackDownloadItem item) async {
    _isCancelled = false;
    String? streamUrl = item.directStreamUrl;

    // 1. First probe JioSaavn 320kbps CD stream
    if (streamUrl == null || streamUrl.isEmpty) {
      try {
        final saavn = await SaavnAudioService.findFullTrack(item.title, item.artist);
        if (saavn != null && saavn.streamUrl.isNotEmpty) {
          streamUrl = saavn.streamUrl;
        }
      } catch (_) {}
    }

    // 2. Fallback to NewPipe Extractor stream URL if available
    if (streamUrl == null || streamUrl.isEmpty) {
      try {
        final query = "${item.title} ${item.artist} audio";
        final searchResults = await NewPipeExtractor.search(
          query,
          contentFilters: [SearchContentFilters.videos],
        ).timeout(const Duration(seconds: 4));

        final videoItems = searchResults.whereType<VideoSearchResultItem>().toList();
        if (videoItems.isNotEmpty) {
          final target = videoItems.first;
          final targetUrl = target.url;
          final targetId = targetUrl.contains('v=') ? targetUrl.split('v=').last.split('&').first : targetUrl;
          final videoInfo = await NewPipeExtractor.getVideoInfo(targetId).timeout(const Duration(seconds: 5));
          if (videoInfo.audioStreams.isNotEmpty) {
            final audioStreams = List<AudioStream>.from(videoInfo.audioStreams);
            audioStreams.sort((a, b) => b.bitrate.compareTo(a.bitrate));
            streamUrl = audioStreams.first.content;
          }
        }
      } catch (_) {}
    }

    if (streamUrl == null || streamUrl.isEmpty) {
      throw Exception("Could not resolve 320kbps audio stream URL for '${item.title}'");
    }

    final appDir = await getApplicationDocumentsDirectory();
    final offlineDir = Directory('${appDir.path}/offline_tracks');
    if (!await offlineDir.exists()) {
      await offlineDir.create(recursive: true);
    }

    final localPath = '${offlineDir.path}/${item.id}.m4a';
    final targetFile = File(localPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    _activeClient = http.Client();
    final request = http.Request('GET', Uri.parse(streamUrl));
    request.headers['User-Agent'] = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36';

    final response = await _activeClient!.send(request);
    if (response.statusCode != 200 && response.statusCode != 206) {
      throw Exception("HTTP error ${response.statusCode} while downloading audio");
    }

    final contentLength = response.contentLength ?? 0;
    item.totalBytes = contentLength;

    final sink = targetFile.openWrite();
    int received = 0;
    DateTime lastBroadcast = DateTime.now();

    try {
      await for (final chunk in response.stream) {
        if (_isCancelled) {
          await sink.close();
          if (await targetFile.exists()) await targetFile.delete();
          item.status = DownloadStatus.idle;
          return;
        }

        sink.add(chunk);
        received += chunk.length;
        item.receivedBytes = received;
        item.progress = contentLength > 0 ? (received / contentLength).clamp(0.0, 1.0) : 0.5;

        // Throttle UI broadcasts to every 250ms for buttery-smooth 60fps rendering
        final now = DateTime.now();
        if (now.difference(lastBroadcast).inMilliseconds > 250) {
          lastBroadcast = now;
          _broadcast();
        }
      }

      await sink.flush();
      await sink.close();

      item.status = DownloadStatus.completed;
      item.progress = 1.0;
      item.localFilePath = targetFile.path;
      item.completedAt = DateTime.now();
      item.totalBytes = received;
      debugPrint("[DownloadManager] Completed download: ${item.title} ($received bytes)");
    } catch (e) {
      await sink.close();
      if (await targetFile.exists()) await targetFile.delete();
      rethrow;
    } finally {
      _activeClient = null;
    }
  }

  void cancelDownload(String trackId) {
    if (_currentDownloadingTrack?.id == trackId) {
      _isCancelled = true;
      _activeClient?.close();
    }
    _downloadQueue.remove(trackId);
    _activeDownloads.remove(trackId);
    _broadcast();
  }

  void cancelAll() {
    _isCancelled = true;
    _activeClient?.close();
    _downloadQueue.clear();
    _activeDownloads.clear();
    _batchTotalCount = 0;
    _batchCompletedCount = 0;
    _broadcast();
  }

  Future<void> deleteDownload(String title, String artist) async {
    final id = generateTrackId(title, artist);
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
