import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final int currentBuildNumber;
  final int latestBuildNumber;
  final String title;
  final String releaseNotes;
  final String apkUrl;
  final int apkSizeBytes;
  final bool isUpdateAvailable;
  final bool forceUpdate;
  final DateTime? publishedAt;
  final String? errorMessage;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.currentBuildNumber,
    required this.latestBuildNumber,
    required this.title,
    required this.releaseNotes,
    required this.apkUrl,
    required this.apkSizeBytes,
    required this.isUpdateAvailable,
    this.forceUpdate = false,
    this.publishedAt,
    this.errorMessage,
  });

  String get formattedSize {
    if (apkSizeBytes <= 0) return "80 MB";
    final mb = apkSizeBytes / (1024 * 1024);
    return "${mb.toStringAsFixed(1)} MB";
  }
}

class AppUpdateService {
  static const String currentVersion = "1.1.19";
  static const int currentBuildNumber = 32;
  static const String defaultGitHubRepo = "intelligent-heisenberg/kairo";
  static const String _prefRepoKey = "kairo_ota_github_repo";

  static const String kSupabaseUrl = 'https://jqzrcymlpakwncrsnuxp.supabase.co';
  static const String kSupabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpxenJjeW1scGFrd25jcnNudXhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQzMjI1OTIsImV4cCI6MjA5OTg5ODU5Mn0.v8hHYgbNtvJVHzuJcAJX3Xlebcpw9Vz3CvFBShxB-Ak';

  static const MethodChannel _channel = MethodChannel("com.spotify.legit/audio_route");

  /// Detect whether the current device is running 64-bit (arm64) or 32-bit (armv7)
  static Future<String> getDeviceArchitecture() async {
    try {
      if (Platform.isAndroid) {
        final arch = await _channel.invokeMethod<String>('getDeviceArch');
        if (arch != null && arch.isNotEmpty) return arch;
      }
    } catch (e) {
      debugPrint('[AppUpdateService] Error getting architecture: $e');
    }
    return 'arm64';
  }

  /// Adapt an APK URL to the device architecture (e.g. swap arm64 with armv7 on 32-bit, or vice-versa)
  static Future<String> adaptApkUrlForArch(String rawUrl) async {
    if (rawUrl.isEmpty) return rawUrl;
    final arch = await getDeviceArchitecture();
    if (arch == 'armv7' && rawUrl.contains('arm64')) {
      return rawUrl.replaceAll('arm64', 'armv7');
    }
    if (arch == 'arm64' && rawUrl.contains('armv7')) {
      return rawUrl.replaceAll('armv7', 'arm64');
    }
    return rawUrl;
  }

  /// Get current configured GitHub repo (owner/repo)
  static Future<String> getGitHubRepo() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefRepoKey) ?? defaultGitHubRepo;
  }

  /// Save custom GitHub repo
  static Future<void> setGitHubRepo(String repo) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefRepoKey, repo.trim());
  }

  /// Check Supabase app_config, GitHub Releases, or custom OTA endpoint for the latest version
  static Future<AppUpdateInfo> checkForUpdate({String? repoOverride}) async {
    // 1. Primary: Check Supabase app_config table in cloud
    try {
      final configUrl = Uri.parse('$kSupabaseUrl/rest/v1/app_config?select=*&limit=1');
      final resp = await http.get(configUrl, headers: {
        'apikey': kSupabaseAnonKey,
        'Authorization': 'Bearer $kSupabaseAnonKey',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final config = list.first as Map<String, dynamic>;
          final remoteVersion = (config['latest_version'] ?? '').toString().replaceAll(RegExp(r'^[vV]'), '').trim();
          final rawApkUrl = (config['apk_download_url'] ?? '').toString().trim();
          final apkUrl = await adaptApkUrlForArch(rawApkUrl);
          final forceUpdate = config['force_update'] == true;
          final releaseNotes = (config['release_notes'] ?? '').toString().trim();

          final isNewer = _isVersionNewer(remoteVersion, "$currentVersion+$currentBuildNumber");
          if (isNewer && apkUrl.isNotEmpty) {
            final remoteBuild = _extractBuildNumber(remoteVersion);
            return AppUpdateInfo(
              currentVersion: currentVersion,
              latestVersion: remoteVersion.isNotEmpty ? remoteVersion : currentVersion,
              currentBuildNumber: currentBuildNumber,
              latestBuildNumber: remoteBuild > 0 ? remoteBuild : currentBuildNumber + 1,
              title: "Kairo Update v$remoteVersion",
              releaseNotes: releaseNotes.isNotEmpty
                  ? releaseNotes
                  : "Critical update with security hardening and performance improvements.",
              apkUrl: apkUrl,
              apkSizeBytes: 0,
              isUpdateAvailable: true,
              forceUpdate: forceUpdate,
              publishedAt: DateTime.now(),
            );
          } else {
            // Version is up to date according to Supabase app_config
            return AppUpdateInfo(
              currentVersion: currentVersion,
              latestVersion: remoteVersion.isNotEmpty ? remoteVersion : currentVersion,
              currentBuildNumber: currentBuildNumber,
              latestBuildNumber: currentBuildNumber,
              title: "Up to Date",
              releaseNotes: "You are running the latest version of Kairo.",
              apkUrl: apkUrl,
              apkSizeBytes: 0,
              isUpdateAvailable: false,
              forceUpdate: false,
              publishedAt: DateTime.now(),
            );
          }
        }
      }
    } catch (e) {
      debugPrint("[AppUpdateService] Supabase app_config query error: $e");
    }

    final repo = repoOverride ?? await getGitHubRepo();
    final isCustomUrl = repo.startsWith("http://") || repo.startsWith("https://");

    if (isCustomUrl) {
      return _fetchFromUrl(Uri.parse(repo));
    }

    // Auto-discover local Wi-Fi / USB OTA servers ONLY in debug builds
    if (kDebugMode) {
      final localCandidates = <Uri>[
        Uri.parse("http://192.168.0.100:8888/api/release"),
        Uri.parse("http://192.168.0.105:8888/api/release"),
        Uri.parse("http://10.0.2.2:8888/api/release"),
        Uri.parse("http://127.0.0.1:8888/api/release"),
      ];

      try {
        final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4)
            .timeout(const Duration(milliseconds: 600));
        for (final iface in interfaces) {
          for (final addr in iface.addresses) {
            final ip = addr.address;
            if (ip.startsWith("192.168.") || ip.startsWith("10.") || ip.startsWith("172.")) {
              final prefix = ip.substring(0, ip.lastIndexOf('.') + 1);
              for (final octet in [100, 101, 102, 103, 104, 105, 1, 2, 10]) {
                final uri = Uri.parse("http://$prefix$octet:8888/api/release");
                if (!localCandidates.contains(uri)) {
                  localCandidates.add(uri);
                }
              }
            }
          }
        }
      } catch (_) {}

      final probeFutures = localCandidates.map((candidate) async {
        try {
          final info = await _fetchFromUrl(candidate, timeout: const Duration(milliseconds: 1200));
          if (info.errorMessage == null && info.latestVersion.isNotEmpty && info.latestVersion != "1.0.0") {
            return info;
          }
        } catch (_) {}
        return null;
      });

      final results = await Future.wait(probeFutures);
      for (final info in results) {
        if (info != null && (info.isUpdateAvailable || info.errorMessage == null)) {
          return info;
        }
      }
    }

    // Fallback to GitHub releases API
    return _fetchFromUrl(
      Uri.parse("https://api.github.com/repos/$repo/releases/latest"),
      repoName: repo,
      timeout: const Duration(seconds: 4),
    );
  }

  static Future<AppUpdateInfo> _fetchFromUrl(Uri url, {String? repoName, Duration timeout = const Duration(seconds: 8)}) async {
    try {
      final response = await http.get(
        url,
        headers: {
          "Accept": "application/vnd.github.v3+json, application/json",
          "User-Agent": "Kairo-Android-OTA-Client",
        },
      ).timeout(timeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawTag = (data['tag_name'] ?? data['version'] ?? data['latestVersion'] ?? '').toString();
        final cleanTag = rawTag.replaceAll(RegExp(r'^[vV]'), '').trim();
        final title = (data['name'] ?? data['title'] ?? rawTag).toString();
        final body = (data['body'] ?? data['releaseNotes'] ?? data['notes'] ?? 'Performance improvements and bug fixes.').toString();
        final publishedStr = (data['published_at'] ?? data['publishedAt']) as String?;
        final publishedAt = publishedStr != null ? DateTime.tryParse(publishedStr) : null;

        // Find APK asset matching device architecture
        final assets = (data['assets'] as List? ?? []);
        String apkUrl = (data['apkUrl'] ?? data['apk_url'] ?? '').toString();
        int apkSize = int.tryParse((data['apkSize'] ?? data['apk_size'] ?? data['size'] ?? 0).toString()) ?? 0;
        final arch = await getDeviceArchitecture();

        for (final asset in assets) {
          final assetName = (asset['name'] ?? '').toString().toLowerCase();
          if (assetName.endsWith('.apk') && assetName.contains(arch)) {
            apkUrl = (asset['browser_download_url'] ?? asset['url'] ?? '').toString();
            apkSize = int.tryParse((asset['size'] ?? 0).toString()) ?? 0;
            break;
          }
        }

        if (apkUrl.isEmpty) {
          for (final asset in assets) {
            final assetName = (asset['name'] ?? '').toString().toLowerCase();
            if (assetName.endsWith('.apk')) {
              apkUrl = (asset['browser_download_url'] ?? asset['url'] ?? '').toString();
              apkSize = int.tryParse((asset['size'] ?? 0).toString()) ?? 0;
              break;
            }
          }
        }

        if (apkUrl.isEmpty && repoName != null) {
          apkUrl = (data['html_url'] ?? 'https://github.com/$repoName/releases').toString();
        }

        final remoteBuild = _extractBuildNumber(cleanTag);
        final updateAvailable = _isVersionNewer(cleanTag, "$currentVersion+$currentBuildNumber");

        return AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: cleanTag.isNotEmpty ? cleanTag : currentVersion,
          currentBuildNumber: currentBuildNumber,
          latestBuildNumber: remoteBuild > 0 ? remoteBuild : currentBuildNumber,
          title: title.isNotEmpty ? title : "Kairo Update v$cleanTag",
          releaseNotes: body,
          apkUrl: apkUrl,
          apkSizeBytes: apkSize,
          isUpdateAvailable: updateAvailable,
          publishedAt: publishedAt,
        );
      } else if (response.statusCode == 404) {
        return AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: currentVersion,
          currentBuildNumber: currentBuildNumber,
          latestBuildNumber: currentBuildNumber,
          title: "No Releases Published Yet",
          releaseNotes: repoName != null
              ? "Repository '$repoName' has no published GitHub Releases yet.\nCreate a release tagged 'v1.0.4' and attach 'app-release.apk'."
              : "No release found at $url",
          apkUrl: "",
          apkSizeBytes: 0,
          isUpdateAvailable: false,
          errorMessage: repoName != null ? "No releases found on GitHub for '$repoName'." : "Endpoint returned 404 Not Found.",
        );
      } else {
        return AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: currentVersion,
          currentBuildNumber: currentBuildNumber,
          latestBuildNumber: currentBuildNumber,
          title: "Check Failed",
          releaseNotes: "Server returned status ${response.statusCode}.",
          apkUrl: "",
          apkSizeBytes: 0,
          isUpdateAvailable: false,
          errorMessage: "Server responded with status ${response.statusCode}",
        );
      }
    } catch (e) {
      debugPrint("AppUpdateService fetch error: $e");
      String errorMsg = "Unable to connect to update server. Please check your internet connection.";
      if (e is TimeoutException || e.toString().contains("TimeoutException")) {
        errorMsg = "Connection timed out while checking for updates.";
      }
      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        latestBuildNumber: currentBuildNumber,
        title: "Network Error",
        releaseNotes: errorMsg,
        apkUrl: "",
        apkSizeBytes: 0,
        isUpdateAvailable: false,
        errorMessage: errorMsg,
      );
    }
  }

  /// Compares two semver versions (e.g. "1.1.0" vs "1.0.9+12")
  static bool _isVersionNewer(String remote, [String? local]) {
    try {
      final localVersion = local ?? "$currentVersion+$currentBuildNumber";
      final remoteParts = remote.split('+').first.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      final localParts = localVersion.split('+').first.split('.').map((e) => int.tryParse(e) ?? 0).toList();

      while (remoteParts.length < 3) {
        remoteParts.add(0);
      }
      while (localParts.length < 3) {
        localParts.add(0);
      }

      for (int i = 0; i < 3; i++) {
        if (remoteParts[i] > localParts[i]) return true;
        if (remoteParts[i] < localParts[i]) return false;
      }

      // If semantic versions match, compare build numbers if present
      final remoteBuild = _extractBuildNumber(remote);
      final localBuild = _extractBuildNumber(localVersion);
      if (remoteBuild > localBuild && remoteBuild > 0) return true;

      return false;
    } catch (_) {
      return false;
    }
  }

  static int _extractBuildNumber(String versionStr) {
    if (versionStr.contains('+')) {
      final parts = versionStr.split('+');
      if (parts.length > 1) {
        return int.tryParse(parts[1]) ?? 0;
      }
    }
    return 0;
  }

  /// Streams the APK download chunk-by-chunk and installs it natively.
  /// Seamlessly handles both single URLs and comma-separated multi-part cloud chunks (e.g. Supabase Storage parts).
  static Future<void> downloadAndInstall({
    required String apkUrl,
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
  }) async {
    final client = http.Client();

    final resolvedUrl = await adaptApkUrlForArch(apkUrl);

    // Check if resolvedUrl contains comma-separated multi-part chunks (e.g. Supabase free-tier split storage)
    final isMultiPart = resolvedUrl.contains(',');
    final targetUrls = isMultiPart
        ? resolvedUrl.split(',').map((u) => u.trim()).where((u) => u.isNotEmpty).toList()
        : <String>[resolvedUrl.trim()];

    if (isMultiPart) {
      debugPrint("[AppUpdateService] Detected ${targetUrls.length} cloud chunk parts for download.");
      IOSink? sink;
      try {
        final tempDir = await getTemporaryDirectory();
        final apkFile = File("${tempDir.path}/kairo_update.apk");

        if (await apkFile.exists()) {
          await apkFile.delete();
        }

        sink = apkFile.openWrite();
        int grandTotalReceived = 0;
        const int estimatedTotal = 48000000;

        for (int partIdx = 0; partIdx < targetUrls.length; partIdx++) {
          final partUrl = targetUrls[partIdx];
          Uri currentUri = Uri.parse(partUrl);
          if (!kDebugMode && currentUri.scheme != 'https') {
            throw Exception("Insecure update URL scheme rejected in release build.");
          }
          http.StreamedResponse? response;
          int redirectCount = 0;

          while (redirectCount < 6) {
            final request = http.Request('GET', currentUri);
            request.headers['User-Agent'] = 'Kairo-Android-OTA-Client';
            request.headers['Accept'] = '*/*';
            request.followRedirects = false;

            final streamed = await client.send(request).timeout(const Duration(seconds: 45));
            if (streamed.statusCode >= 300 &&
                streamed.statusCode < 400 &&
                streamed.headers.containsKey('location')) {
              final nextUri = currentUri.resolve(streamed.headers['location']!);
              if (!kDebugMode && nextUri.scheme != 'https') {
                throw Exception("Insecure redirect rejected.");
              }
              currentUri = nextUri;
              redirectCount++;
              continue;
            }
            response = streamed;
            break;
          }

          if (response == null || (response.statusCode != 200 && response.statusCode != 206)) {
            final code = response?.statusCode ?? 500;
            throw Exception("Update chunk ${partIdx + 1} failed with HTTP $code.");
          }

          await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
            sink.add(chunk);
            grandTotalReceived += chunk.length;
            onProgress(
              (grandTotalReceived / estimatedTotal).clamp(0.0, 0.99),
              grandTotalReceived,
              estimatedTotal,
            );
          }
        }

        await sink.flush();
        await sink.close();
        sink = null;

        onProgress(1.0, grandTotalReceived, grandTotalReceived);

        if (grandTotalReceived < 5 * 1024 * 1024) {
          throw Exception("Downloaded package is incomplete ($grandTotalReceived bytes).");
        }

        final installLaunched = await installApk(apkFile.path);
        client.close();
        if (!installLaunched) {
          throw Exception("Failed to launch package installer. Please check app install permissions.");
        }
        return;
      } catch (e) {
        try {
          await sink?.close();
        } catch (_) {}
        client.close();
        debugPrint("[AppUpdateService] Multi-part download failed: $e");
        throw Exception("Multi-part update download failed. Please check your connection and try again.");
      }
    }

    // Standard Single URL Download Flow using architecture-resolved URL (ARM64 vs ARMv7 parity)
    final urlsToTry = <String>[resolvedUrl.trim()];
    if (kDebugMode) {
      if (resolvedUrl.contains("192.168.0.105:8888")) {
        urlsToTry.insert(0, resolvedUrl.replaceAll("192.168.0.105:8888", "192.168.0.100:8888"));
      } else if (!resolvedUrl.contains("192.168.0.100:8888") && resolvedUrl.contains(":8888")) {
        urlsToTry.add("http://192.168.0.100:8888/app-release.apk");
      }
    }

    dynamic lastError;
    for (final initialUrl in urlsToTry) {
      IOSink? sink;
      try {
        Uri currentUri = Uri.parse(initialUrl);
        if (!kDebugMode && currentUri.scheme != 'https') {
          throw Exception("Insecure update URL scheme rejected in release build.");
        }
        http.StreamedResponse? response;
        int redirectCount = 0;

        // Support up to 6 redirect hops (GitHub Releases / Cloud CDN / AWS S3)
        while (redirectCount < 6) {
          final request = http.Request('GET', currentUri);
          request.headers['User-Agent'] = 'Kairo-Android-OTA-Client';
          request.headers['Accept'] = '*/*';
          request.followRedirects = false;

          final streamed = await client.send(request).timeout(const Duration(seconds: 25));
          if (streamed.statusCode >= 300 &&
              streamed.statusCode < 400 &&
              streamed.headers.containsKey('location')) {
            final nextUri = currentUri.resolve(streamed.headers['location']!);
            if (!kDebugMode && nextUri.scheme != 'https') {
              throw Exception("Insecure redirect rejected.");
            }
            currentUri = nextUri;
            redirectCount++;
            continue;
          }
          response = streamed;
          break;
        }

        if (response == null || (response.statusCode != 200 && response.statusCode != 206)) {
          final code = response?.statusCode ?? 500;
          throw Exception("Server returned HTTP $code while downloading update.");
        }

        final totalBytes = response.contentLength ?? 0;
        int receivedBytes = 0;

        final tempDir = await getTemporaryDirectory();
        final apkFile = File("${tempDir.path}/kairo_update.apk");

        if (await apkFile.exists()) {
          await apkFile.delete();
        }

        sink = apkFile.openWrite();

        await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (totalBytes > 0) {
            onProgress(receivedBytes / totalBytes, receivedBytes, totalBytes);
          } else {
            onProgress(0.5, receivedBytes, 0);
          }
        }

        await sink.flush();
        await sink.close();
        sink = null;

        // Integrity check: valid Android APK must be >= 5 MB
        if (receivedBytes < 5 * 1024 * 1024) {
          throw Exception(
            "Downloaded package is incomplete ($receivedBytes bytes). Please retry on stable internet.",
          );
        }

        // Trigger Android native package installation
        final installLaunched = await installApk(apkFile.path);
        client.close();
        if (!installLaunched) {
          throw Exception("Failed to launch package installer. Please allow installing unknown apps for Kairo.");
        }
        return;
      } catch (e) {
        try {
          await sink?.close();
        } catch (_) {}
        lastError = e;
        debugPrint("[AppUpdateService] Update download error: $e");
        continue;
      }
    }
    client.close();
    throw lastError ?? Exception("Failed to download update package.");
  }

  /// Triggers native Android Package Installer Intent
  static Future<bool> installApk(String filePath) async {
    try {
      final result = await _channel.invokeMethod<bool>("installApk", {"filePath": filePath});
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint("Native installApk error: ${e.message}");
      return false;
    } catch (e) {
      debugPrint("installApk unexpected error: $e");
      return false;
    }
  }
}
