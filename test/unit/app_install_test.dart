import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skilltrack/services/app_install_service.dart';

void main() {
  group('AppInstallService Unit Tests', () {
    final service = AppInstallService.instance;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('All download and web URLs are valid HTTPS schemes', () {
      expect(AppInstallService.directApkUrl, startsWith('https://'));
      expect(AppInstallService.directApkUrl, endsWith('.apk'));

      expect(AppInstallService.latestReleaseUrl, startsWith('https://'));
      expect(AppInstallService.githubReleasesUrl, startsWith('https://'));
      expect(AppInstallService.githubReleasesApiUrl, startsWith('https://'));
      expect(AppInstallService.directHostedApkUrl, startsWith('https://'));
      expect(AppInstallService.directHostedApkUrl, endsWith('.apk'));
      expect(AppInstallService.vercelVersionManifestUrl, startsWith('https://'));
      expect(AppInstallService.vercelVersionManifestUrl, endsWith('.json'));
      expect(AppInstallService.liveWebUrl, startsWith('https://'));

      expect(Uri.parse(AppInstallService.directApkUrl).isAbsolute, isTrue);
      expect(Uri.parse(AppInstallService.latestReleaseUrl).isAbsolute, isTrue);
      expect(Uri.parse(AppInstallService.githubReleasesUrl).isAbsolute, isTrue);
      expect(Uri.parse(AppInstallService.liveWebUrl).isAbsolute, isTrue);
    });

    test('Non-web default stub values return safe fallbacks', () {
      expect(service.isInstalledPWA, isFalse);
      expect(service.triggerInstall(), isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(service.isNativeAndroid, isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(service.isNativeAndroid, isTrue);

      debugDefaultTargetPlatformOverride = null;
    });

    test('compareSemver accurately compares version strings', () {
      expect(AppInstallService.compareSemver('1.0.1', '1.0.0'), greaterThan(0));
      expect(AppInstallService.compareSemver('v2.0.0', '1.9.9'), greaterThan(0));
      expect(AppInstallService.compareSemver('v1.0.0+4', '1.0.0'), equals(0));
      expect(AppInstallService.compareSemver('1.2.0', '1.2.1'), lessThan(0));
      expect(AppInstallService.compareSemver('1.0.0-beta', '1.0.0'), equals(0));
    });

    test('parseGitHubReleases skips drafts and non-APK releases', () {
      final releases = [
        {
          'draft': true,
          'tag_name': 'v9.9.9',
          'assets': [
            {
              'name': 'SkillTrack-v9.9.9.apk',
              'browser_download_url': 'https://example.com/draft.apk',
            }
          ],
        },
        {
          'draft': false,
          'tag_name': 'v1.5.0',
          'assets': [
            {
              'name': 'notes.txt',
              'browser_download_url': 'https://example.com/notes.txt',
            }
          ],
        },
        {
          'draft': false,
          'tag_name': 'v1.2.0',
          'body': 'Added in-app APK updater.',
          'assets': [
            {
              'name': 'SkillTrack-v1.2.0.apk',
              'browser_download_url':
                  'https://github.com/Naresh63-hub/SkillTrack/releases/download/v1.2.0/SkillTrack-v1.2.0.apk',
              'size': 25 * 1024 * 1024,
            }
          ],
        },
      ];

      final info = AppInstallService.parseGitHubReleases(
        releases,
        currentVersion: '1.0.0',
      );

      expect(info, isNotNull);
      expect(info!.version, '1.2.0');
      expect(info.tagName, 'v1.2.0');
      expect(info.fileName, 'SkillTrack-v1.2.0.apk');
      expect(info.isUpdateAvailable, isTrue);
      expect(info.formattedSize, '25.0 MB');
    });

    test('checkForAppUpdate respects 24h dismiss unless ignoreDismissed is true',
        () async {
      final mockClient = MockClient((request) async {
        if (request.url.toString() == AppInstallService.githubReleasesApiUrl) {
          return http.Response(
            jsonEncode([
              {
                'draft': false,
                'tag_name': 'v1.3.0',
                'assets': [
                  {
                    'name': 'SkillTrack-v1.3.0.apk',
                    'browser_download_url':
                        'https://github.com/Naresh63-hub/SkillTrack/releases/download/v1.3.0/SkillTrack-v1.3.0.apk',
                    'size': 20971520,
                  }
                ],
              }
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final initial = await service.checkForAppUpdate(client: mockClient);
      expect(initial, isNotNull);
      expect(initial!.isUpdateAvailable, isTrue);

      await service.dismissUpdateFor24Hours('1.3.0');

      final dismissed = await service.checkForAppUpdate(client: mockClient);
      expect(dismissed, isNotNull);
      expect(dismissed!.isUpdateAvailable, isFalse);

      final forced = await service.checkForAppUpdate(
        client: mockClient,
        ignoreDismissed: true,
      );
      expect(forced!.isUpdateAvailable, isTrue);
    });

    test(
        'checkForAppUpdate detects Vercel direct APK with app-version.json manifest',
        () async {
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url == AppInstallService.vercelVersionManifestUrl) {
          return http.Response(
            jsonEncode({
              'version': '1.1.0',
              'apkUrl': AppInstallService.directHostedApkUrl,
              'fileName': 'SkillTrack-latest.apk',
              'sizeBytes': 26214400,
              'releaseNotes': 'Vercel direct release',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (url == AppInstallService.directHostedApkUrl &&
            request.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: {
              'content-type': 'application/vnd.android.package-archive',
              'content-length': '26214400',
            },
          );
        }
        return http.Response('Not found', 404);
      });

      final info = await service.checkForAppUpdate(
        client: mockClient,
        ignoreDismissed: true,
      );
      expect(info, isNotNull);
      expect(info!.source, equals('direct'));
      expect(info.version, equals('1.1.0'));
      expect(info.apkUrl, equals(AppInstallService.directHostedApkUrl));
      expect(info.isUpdateAvailable, isTrue);
    });

    test(
        'checkForAppUpdate rejects Vercel HTML fallback when APK is not uploaded',
        () async {
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url == AppInstallService.vercelVersionManifestUrl ||
            url == AppInstallService.directHostedApkUrl) {
          return http.Response(
            '<!doctype html><html><body>SPA fallback</body></html>',
            200,
            headers: {
              'content-type': 'text/html; charset=utf-8',
              'content-length': '150000',
            },
          );
        }
        return http.Response('Not found', 404);
      });

      final info = await service.checkForAppUpdate(
        client: mockClient,
        ignoreDismissed: true,
      );
      expect(info, isNull);
    });

    test(
        'checkForAppUpdate prefers Vercel direct APK when version equals GitHub Release',
        () async {
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url == AppInstallService.vercelVersionManifestUrl) {
          return http.Response(
            jsonEncode({
              'version': '1.4.0',
              'apkUrl': AppInstallService.directHostedApkUrl,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (url == AppInstallService.directHostedApkUrl &&
            request.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: {
              'content-type': 'application/vnd.android.package-archive',
              'content-length': '22000000',
            },
          );
        }
        if (url == AppInstallService.githubReleasesApiUrl) {
          return http.Response(
            jsonEncode([
              {
                'draft': false,
                'tag_name': 'v1.4.0',
                'assets': [
                  {
                    'name': 'app-release.apk',
                    'browser_download_url': AppInstallService.directApkUrl,
                    'size': 22000000,
                  }
                ],
              }
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final info = await service.checkForAppUpdate(
        client: mockClient,
        ignoreDismissed: true,
      );
      expect(info, isNotNull);
      expect(info!.source, equals('direct'));
      expect(info.apkUrl, equals(AppInstallService.directHostedApkUrl));
      expect(info.version, equals('1.4.0'));
    });
  });
}
