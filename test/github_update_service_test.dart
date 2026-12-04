import 'package:flutter_application_ski/github_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GitHubUpdateService version comparison', () {
    test('compares v-prefixed release tags against app versions', () {
      expect(GitHubUpdateService.isNewerVersion('v0.4.0', '0.3.9+12'), isTrue);
      expect(GitHubUpdateService.isNewerVersion('v0.4.0', '0.4.0'), isFalse);
      expect(GitHubUpdateService.isNewerVersion('v0.3.9', '0.4.0'), isFalse);
    });

    test('orders semantic prereleases before their final release', () {
      expect(
        GitHubUpdateService.isNewerVersion('v1.2.0', '1.2.0-rc.2'),
        isTrue,
      );
      expect(
        GitHubUpdateService.isNewerVersion('v1.2.0-rc.2', '1.2.0-rc.10'),
        isFalse,
      );
    });

    test('rejects versions without a semantic major.minor.patch', () {
      expect(
        () => GitHubUpdateService.isNewerVersion('v1.2', '1.1.0'),
        throwsArgumentError,
      );
    });
  });

  group('GitHubRelease parsing', () {
    test('finds an APK asset case-insensitively', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.4.0',
        'name': 'Ski Tracker 0.4.0',
        'body': '  Bug fixes  ',
        'html_url': 'https://github.com/bogdan331x-ai/ski-tracking-app/releases/tag/v0.4.0',
        'assets': [
          {
            'name': 'ski-app-v0.4.0.APK',
            'browser_download_url': 'https://github.com/bogdan331x-ai/ski-tracking-app/releases/download/v0.4.0/ski-app.apk',
          },
        ],
      });

      expect(release, isNotNull);
      expect(release!.tagName, 'v0.4.0');
      expect(release.body, 'Bug fixes');
      expect(release.apkAssetName, 'ski-app-v0.4.0.APK');
      expect(release.hasApk, isTrue);
    });

    test(
      'keeps releases without an APK available for notes but not install',
      () {
        final release = GitHubRelease.fromJson({
          'tag_name': 'v0.5.0',
          'assets': const [],
        });

        expect(release, isNotNull);
        expect(release!.hasApk, isFalse);
      },
    );

    test('ignores malformed release tags and non-GitHub APK URLs', () {
      expect(
        GitHubRelease.fromJson({'tag_name': 'latest', 'assets': const []}),
        isNull,
      );
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.5.0',
        'assets': [
          {
            'name': 'app.apk',
            'browser_download_url': 'https://example.com/app.apk',
          },
        ],
      });
      expect(release!.hasApk, isFalse);
    });
  });
}
