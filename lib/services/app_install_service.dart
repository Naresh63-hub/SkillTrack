import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'pwa_install.dart';

class AppUpdateInfo {
  final String version;
  final String tagName;
  final String apkUrl;
  final String fileName;
  final int? fileSizeBytes;
  final String? releaseNotes;
  final String source; // 'github' or 'direct'
  final bool isUpdateAvailable;

  const AppUpdateInfo({
    required this.version,
    required this.tagName,
    required this.apkUrl,
    required this.fileName,
    this.fileSizeBytes,
    this.releaseNotes,
    this.source = 'github',
    required this.isUpdateAvailable,
  });

  String get formattedSize {
    final bytes = fileSizeBytes;
    if (bytes == null || bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

enum ApkDownloadStatus {
  idle,
  downloading,
  permissionNeeded,
  complete,
  error,
}

class ApkDownloadEvent {
  final ApkDownloadStatus status;
  final int progress;
  final int downloadedBytes;
  final int totalBytes;
  final String? message;
  final String? filePath;

  const ApkDownloadEvent({
    required this.status,
    this.progress = 0,
    this.downloadedBytes = 0,
    this.totalBytes = -1,
    this.message,
    this.filePath,
  });
}

class AppInstallService {
  AppInstallService._();
  static final AppInstallService instance = AppInstallService._();

  static const String currentAppVersion = '1.0.1';

  static const String directApkUrl =
      'https://github.com/Naresh63-hub/SkillTrack/releases/latest/download/app-release.apk';
  static const String latestReleaseUrl =
      'https://github.com/Naresh63-hub/SkillTrack/releases/latest';
  static const String githubReleasesUrl =
      'https://github.com/Naresh63-hub/SkillTrack/releases';
  static const String githubReleasesApiUrl =
      'https://api.github.com/repos/Naresh63-hub/SkillTrack/releases?per_page=10';
  static const String directHostedApkUrl =
      'https://skill-track-ashy.vercel.app/SkillTrack-latest.apk';
  static const String vercelVersionManifestUrl =
      'https://skill-track-ashy.vercel.app/app-version.json';
  static const String liveWebUrl = 'https://skill-track-ashy.vercel.app';

  static const MethodChannel _methodChannel =
      MethodChannel('com.skilltrack.app/update');
  static const EventChannel _eventChannel =
      EventChannel('com.skilltrack.app/update_events');

  static const String _dismissedVersionKey = 'dismissed_update_version';
  static const String _dismissedUntilMsKey = 'dismissed_update_until_ms';

  /// Returns true if currently running on the web.
  bool get isWeb => kIsWeb;

  /// Returns true when running inside the native Android APK.
  bool get isNativeAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Returns true if running as an installed standalone PWA.
  bool get isInstalledPWA => isPWAStandalone();

  /// Prompts the browser's native install dialog if available.
  bool triggerInstall() => triggerPWAInstall();

  /// Compares two semantic version strings (e.g., "v1.2.0" vs "1.1.9").
  /// Returns > 0 if [a] > [b], < 0 if [a] < [b], or 0 if equal.
  static int compareSemver(String a, String b) {
    final partsA = _parseSemverParts(a);
    final partsB = _parseSemverParts(b);
    final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (int i = 0; i < maxLen; i++) {
      final valA = i < partsA.length ? partsA[i] : 0;
      final valB = i < partsB.length ? partsB[i] : 0;
      if (valA != valB) return valA.compareTo(valB);
    }
    return 0;
  }

  static List<int> _parseSemverParts(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    clean = clean.split('+').first.split('-').first;
    return clean
        .split('.')
        .map((seg) => int.tryParse(seg.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }

  /// Gets the installed app version from Android PackageManager, or fallback.
  Future<String> getCurrentAppVersion() async {
    if (!isNativeAndroid) return currentAppVersion;
    try {
      final result = await _methodChannel
          .invokeMapMethod<String, dynamic>('getAppVersion');
      final versionName = result?['versionName']?.toString();
      if (versionName != null && versionName.isNotEmpty) {
        return versionName;
      }
    } catch (_) {}
    return currentAppVersion;
  }

  /// Parses GitHub Releases JSON payload and selects the newest `.apk` asset release.
  static AppUpdateInfo? parseGitHubReleases(
    List<dynamic> releases, {
    required String currentVersion,
  }) {
    for (final item in releases) {
      if (item is! Map) continue;
      if (item['draft'] == true) continue;

      final assets = item['assets'];
      if (assets is! List) continue;

      Map? apkAsset;
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = (asset['name'] ?? '').toString().toLowerCase();
        final url = (asset['browser_download_url'] ?? '').toString();
        if (name.endsWith('.apk') && url.startsWith('https://')) {
          apkAsset = asset;
          break;
        }
      }
      if (apkAsset == null) continue;

      final tag = (item['tag_name'] ?? '1.0.0').toString();
      final cleanVersion =
          tag.startsWith('v') || tag.startsWith('V') ? tag.substring(1) : tag;
      final apkUrl = apkAsset['browser_download_url'].toString();
      final fileName = (apkAsset['name'] ?? 'SkillTrack-latest.apk').toString();
      final sizeRaw = apkAsset['size'];
      final sizeBytes = sizeRaw is int
          ? sizeRaw
          : int.tryParse(sizeRaw?.toString() ?? '');
      final notes = item['body']?.toString().trim();

      return AppUpdateInfo(
        version: cleanVersion,
        tagName: tag,
        apkUrl: apkUrl,
        fileName: fileName,
        fileSizeBytes: sizeBytes,
        releaseNotes: notes != null && notes.isNotEmpty ? notes : null,
        source: 'github',
        isUpdateAvailable: compareSemver(cleanVersion, currentVersion) > 0,
      );
    }
    return null;
  }

  /// Checks both the Vercel direct APK (`app-version.json` + `HEAD` check)
  /// and GitHub Releases API for the newest valid `.apk`.
  Future<AppUpdateInfo?> checkForAppUpdate({
    http.Client? client,
    bool ignoreDismissed = false,
  }) async {
    final httpClient = client ?? http.Client();
    final shouldCloseClient = client == null;
    try {
      final installedVersion = await getCurrentAppVersion();
      final results = await Future.wait<AppUpdateInfo?>([
        _checkDirectVercelApk(
          httpClient,
          installedVersion: installedVersion,
        ),
        _checkGitHubReleaseApk(
          httpClient,
          installedVersion: installedVersion,
        ),
      ]);

      final directLatest = results[0];
      final githubLatest = results[1];
      AppUpdateInfo? latest;

      if (directLatest != null && githubLatest != null) {
        final cmp = compareSemver(directLatest.version, githubLatest.version);
        // Prefer Vercel direct APK when its version is newer or equal,
        // or on Web where same-origin `<a download>` avoids cross-origin limits.
        latest = (cmp >= 0 || kIsWeb) ? directLatest : githubLatest;
      } else {
        latest = directLatest ?? githubLatest;
      }

      if (latest == null) return null;

      if (!ignoreDismissed && latest.isUpdateAvailable) {
        final prefs = await SharedPreferences.getInstance();
        final dismissedVer = prefs.getString(_dismissedVersionKey);
        final dismissedUntil = prefs.getInt(_dismissedUntilMsKey) ?? 0;
        if (dismissedVer == latest.version &&
            DateTime.now().millisecondsSinceEpoch < dismissedUntil) {
          return AppUpdateInfo(
            version: latest.version,
            tagName: latest.tagName,
            apkUrl: latest.apkUrl,
            fileName: latest.fileName,
            fileSizeBytes: latest.fileSizeBytes,
            releaseNotes: latest.releaseNotes,
            source: latest.source,
            isUpdateAvailable: false,
          );
        }
      }

      return latest;
    } catch (_) {
      return null;
    } finally {
      if (shouldCloseClient) {
        httpClient.close();
      }
    }
  }

  Future<AppUpdateInfo?> _checkGitHubReleaseApk(
    http.Client httpClient, {
    required String installedVersion,
  }) async {
    try {
      final response = await httpClient.get(
        Uri.parse(githubReleasesApiUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'SkillTrack-App',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          return parseGitHubReleases(
            decoded,
            currentVersion: installedVersion,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  Future<AppUpdateInfo?> _checkDirectVercelApk(
    http.Client httpClient, {
    required String installedVersion,
  }) async {
    String? manifestVersion;
    var targetApkUrl = directHostedApkUrl;
    var fileName = 'SkillTrack-latest.apk';
    int? manifestSizeBytes;
    String? notes;

    try {
      final manifestRes = await httpClient
          .get(Uri.parse(vercelVersionManifestUrl))
          .timeout(const Duration(seconds: 4));
      final manifestType =
          (manifestRes.headers['content-type'] ?? '').toLowerCase();
      if (manifestRes.statusCode == 200 && !manifestType.contains('text/html')) {
        final decoded = jsonDecode(manifestRes.body);
        if (decoded is Map) {
          final rawVer = decoded['version']?.toString().trim();
          if (rawVer != null && rawVer.isNotEmpty) {
            manifestVersion = rawVer.startsWith('v') || rawVer.startsWith('V')
                ? rawVer.substring(1)
                : rawVer;
          }
          final rawApk = decoded['apkUrl']?.toString().trim();
          if (rawApk != null &&
              rawApk.startsWith('https://') &&
              rawApk.toLowerCase().endsWith('.apk')) {
            targetApkUrl = rawApk;
          }
          final rawName = decoded['fileName']?.toString().trim();
          if (rawName != null && rawName.isNotEmpty) {
            fileName = rawName;
          }
          final rawSize = decoded['sizeBytes'];
          manifestSizeBytes = rawSize is int
              ? rawSize
              : int.tryParse(rawSize?.toString() ?? '');
          final rawNotes = decoded['releaseNotes']?.toString().trim();
          if (rawNotes != null && rawNotes.isNotEmpty) {
            notes = rawNotes;
          }
        }
      }
    } catch (_) {}

    try {
      final headRes = await httpClient
          .head(Uri.parse(targetApkUrl))
          .timeout(const Duration(seconds: 5));
      final contentType = (headRes.headers['content-type'] ?? '').toLowerCase();
      final contentLength =
          int.tryParse(headRes.headers['content-length'] ?? '');
      if (headRes.statusCode >= 200 &&
          headRes.statusCode < 300 &&
          !contentType.contains('text/html') &&
          (contentLength == null || contentLength >= 100 * 1024)) {
        final resolvedVersion = manifestVersion ?? installedVersion;
        return AppUpdateInfo(
          version: resolvedVersion,
          tagName: manifestVersion != null ? 'v$manifestVersion' : 'latest',
          apkUrl: targetApkUrl,
          fileName: fileName,
          fileSizeBytes: contentLength ?? manifestSizeBytes,
          releaseNotes: notes,
          source: 'direct',
          isUpdateAvailable: manifestVersion != null &&
              compareSemver(manifestVersion, installedVersion) > 0,
        );
      }
    } catch (_) {}
    return null;
  }

  /// Remembers a dismissed update version for 24 hours.
  Future<void> dismissUpdateFor24Hours(String version) async {
    final prefs = await SharedPreferences.getInstance();
    final untilMs = DateTime.now()
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;
    await prefs.setString(_dismissedVersionKey, version);
    await prefs.setInt(_dismissedUntilMsKey, untilMs);
  }

  /// Streams native Android APK download progress and installer triggers.
  Stream<ApkDownloadEvent> startNativeApkDownload({
    required String apkUrl,
    String versionName = 'latest',
  }) {
    if (!isNativeAndroid) {
      return Stream.value(
        const ApkDownloadEvent(
          status: ApkDownloadStatus.error,
          message: 'Native APK installer is only available on Android.',
        ),
      );
    }

    late final StreamController<ApkDownloadEvent> controller;
    StreamSubscription<dynamic>? sub;

    controller = StreamController<ApkDownloadEvent>(
      onListen: () async {
        sub = _eventChannel.receiveBroadcastStream().listen(
          (raw) {
            if (raw is! Map) return;
            final type = raw['event']?.toString() ?? '';
            switch (type) {
              case 'progress':
                controller.add(
                  ApkDownloadEvent(
                    status: ApkDownloadStatus.downloading,
                    progress: (raw['progress'] as num?)?.toInt() ?? 0,
                    downloadedBytes:
                        (raw['downloadedBytes'] as num?)?.toInt() ?? 0,
                    totalBytes: (raw['totalBytes'] as num?)?.toInt() ?? -1,
                  ),
                );
                break;
              case 'permission_needed':
                controller.add(
                  ApkDownloadEvent(
                    status: ApkDownloadStatus.permissionNeeded,
                    progress: 100,
                    filePath: raw['path']?.toString(),
                    message:
                        'Enable "Install unknown apps" for SkillTrack in Android Settings to continue.',
                  ),
                );
                break;
              case 'complete':
                controller.add(
                  ApkDownloadEvent(
                    status: ApkDownloadStatus.complete,
                    progress: 100,
                    filePath: raw['path']?.toString(),
                  ),
                );
                break;
              case 'error':
                controller.add(
                  ApkDownloadEvent(
                    status: ApkDownloadStatus.error,
                    message:
                        raw['message']?.toString() ?? 'APK download failed.',
                  ),
                );
                break;
            }
          },
          onError: (Object err) {
            controller.add(
              ApkDownloadEvent(
                status: ApkDownloadStatus.error,
                message: err.toString(),
              ),
            );
          },
        );

        try {
          await _methodChannel.invokeMethod('downloadAndInstall', {
            'url': apkUrl,
            'versionName': versionName,
          });
        } catch (e) {
          if (!controller.isClosed) {
            controller.add(
              ApkDownloadEvent(
                status: ApkDownloadStatus.error,
                message: e.toString(),
              ),
            );
          }
        }
      },
      onCancel: () async {
        await sub?.cancel();
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );

    return controller.stream;
  }

  /// Checks whether Android allows this app to install APK packages.
  Future<bool> canRequestPackageInstalls() async {
    if (!isNativeAndroid) return false;
    try {
      final res = await _methodChannel
          .invokeMethod<bool>('canRequestPackageInstalls');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's "Install unknown apps" permission screen for SkillTrack.
  Future<void> openUnknownSourcesSettings() async {
    if (!isNativeAndroid) return;
    try {
      await _methodChannel.invokeMethod('openUnknownSourcesSettings');
    } catch (_) {}
  }

  /// Auto-resumes APK installation after the user grants permission and returns to the app.
  Future<bool> installPendingApk() async {
    if (!isNativeAndroid) return false;
    try {
      final res =
          await _methodChannel.invokeMethod<bool>('installPendingApk');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Initiates Android APK download (web `<a download>` or external browser fallback).
  Future<bool> downloadAndroidApk({
    String? customUrl,
    String fileName = 'SkillTrack-latest.apk',
  }) async {
    final targetUrl = (customUrl != null && customUrl.startsWith('https://'))
        ? customUrl
        : directApkUrl;

    if (kIsWeb) {
      final triggered = triggerWebFileDownload(targetUrl, fileName);
      if (triggered) return true;
    }

    final uri = Uri.parse(targetUrl);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    // Fallback to releases page
    final fallbackUri = Uri.parse(latestReleaseUrl);
    if (await canLaunchUrl(fallbackUri)) {
      return await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  /// Opens the GitHub Releases page.
  Future<bool> openGitHubReleases() async {
    final uri = Uri.parse(githubReleasesUrl);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  /// Opens the production Vercel web URL.
  Future<bool> openLiveWeb() async {
    final uri = Uri.parse(liveWebUrl);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
