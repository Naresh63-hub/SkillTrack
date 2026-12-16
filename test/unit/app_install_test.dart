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
  });
}
