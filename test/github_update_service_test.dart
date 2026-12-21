import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_application_ski/github_update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocalHttpClient implements HttpClient {
  _LocalHttpClient(this.delegate, this.baseUri);

  final HttpClient delegate;
  final Uri baseUri;

  @override
  set connectionTimeout(Duration? value) => delegate.connectionTimeout = value;

  @override
  set idleTimeout(Duration value) => delegate.idleTimeout = value;

  @override
  set maxConnectionsPerHost(int? value) =>
      delegate.maxConnectionsPerHost = value;

  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      delegate.getUrl(baseUri.resolve(url.path));

  @override
  void close({bool force = false}) => delegate.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingHttpClient implements HttpClient {
  _FailingHttpClient(this.error);

  final Object error;

  @override
  set connectionTimeout(Duration? value) {}
  @override
  set idleTimeout(Duration value) {}
  @override
  set maxConnectionsPerHost(int? value) {}
  @override
  Future<HttpClientRequest> getUrl(Uri url) => Future.error(error);
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

    test('orders large numeric identifiers without integer overflow', () {
      expect(
        GitHubUpdateService.isNewerVersion(
          'v100000000000000000000.0.0',
          '99999999999999999999.0.0',
        ),
        isTrue,
      );
      expect(
        GitHubUpdateService.isNewerVersion(
          'v1.0.0-rc.100000000000000000000',
          '1.0.0-rc.99999999999999999999',
        ),
        isTrue,
      );
    });

    test('rejects versions without a semantic major.minor.patch', () {
      expect(
        () => GitHubUpdateService.isNewerVersion('v1.2', '1.1.0'),
        throwsArgumentError,
      );
    });

    test('rejects malformed semantic version identifiers', () {
      for (final version in [
        'v01.2.3',
        'v1.2.3-01',
        'v1.2.3-rc..1',
        'v1.2.3+',
        'v1.2.3+build..9',
      ]) {
        expect(GitHubUpdateService.isValidVersion(version), isFalse);
      }
      expect(GitHubUpdateService.isValidVersion('v0.2.8+9'), isTrue);
    });

    test('ignores build metadata for semantic precedence', () {
      expect(GitHubUpdateService.compareVersions('v0.2.8+9', '0.2.8+10'), 0);
      expect(GitHubUpdateService.compareVersions('v0.2.8+release', '0.2.8'), 0);
    });
  });

  group('update status', () {
    GitHubRelease release(String tag) =>
        GitHubRelease(tagName: tag, name: tag, body: '', htmlUrl: '');

    GitHubUpdateStatus status(String? tag, String version, String build) =>
        GitHubUpdateService.evaluateUpdate(
          release: tag == null ? null : release(tag),
          currentVersion: version,
          currentBuildNumber: build,
        );

    test('detects the new release without prompting after installation', () {
      expect(status('v0.2.8', '0.2.7', '8'), GitHubUpdateStatus.available);
      expect(status('v0.2.8', '0.2.8', '9'), GitHubUpdateStatus.upToDate);
      expect(status('v0.2.7', '0.2.8', '9'), GitHubUpdateStatus.upToDate);
      expect(status(null, '0.2.8', '9'), GitHubUpdateStatus.noRelease);
    });

    test('compares releases against 0.2.9 build 29', () {
      expect(status('v0.2.9', '0.2.9', '29'), GitHubUpdateStatus.upToDate);
      expect(status('v0.2.9+29', '0.2.9', '29'), GitHubUpdateStatus.upToDate);
      expect(status('v0.2.9+30', '0.2.9', '29'), GitHubUpdateStatus.available);
      expect(
        status('v0.3.0+29', '0.2.9', '29'),
        GitHubUpdateStatus.incompatibleBuild,
      );
      expect(status('v0.3.0+30', '0.2.9', '29'), GitHubUpdateStatus.available);
    });

    test('uses an explicit numeric release build without update loops', () {
      expect(status('v0.3.0+31', '0.3.0', '30'), GitHubUpdateStatus.available);
      expect(status('v0.3.0+31', '0.3.0', '31'), GitHubUpdateStatus.upToDate);
      expect(status('v0.2.8+10', '0.2.8', '9'), GitHubUpdateStatus.available);
      expect(status('v0.2.8+10', '0.2.8', '10'), GitHubUpdateStatus.upToDate);
      expect(status('v0.2.8+9', '0.2.8', '10'), GitHubUpdateStatus.upToDate);
      expect(
        status('v0.2.9+9', '0.2.8', '10'),
        GitHubUpdateStatus.incompatibleBuild,
      );
      expect(
        status('v0.2.9+10', '0.2.8', '10'),
        GitHubUpdateStatus.incompatibleBuild,
      );
      expect(status('v0.2.9+11', '0.2.8', '10'), GitHubUpdateStatus.available);
      expect(
        status('v0.2.8+release', '0.2.8', '9'),
        GitHubUpdateStatus.upToDate,
      );
      expect(status('v0.2.8+10', '0.2.8', ''), GitHubUpdateStatus.upToDate);
    });

    test('recognizes 0.3.1 with and without a numeric build tag', () {
      for (final tag in ['0.3.1', 'v0.3.1', 'v0.3.1+32']) {
        expect(status(tag, '0.3.0', '31'), GitHubUpdateStatus.available);
        expect(status(tag, '0.3.1', '32'), GitHubUpdateStatus.upToDate);
      }
      expect(
        status('v0.3.1+32', '0.3.0', '32'),
        GitHubUpdateStatus.incompatibleBuild,
      );
    });

    test('offers 0.3.3 to earlier versions without prompting after update', () {
      for (final tag in ['0.3.3', 'v0.3.3']) {
        expect(status(tag, '0.3.1', '32'), GitHubUpdateStatus.available);
        expect(status(tag, '0.3.2', '33'), GitHubUpdateStatus.available);
        expect(status(tag, '0.3.3', '34'), GitHubUpdateStatus.upToDate);
      }
      expect(GitHubUpdateService.compareVersions('v0.3.3', '0.3.3'), 0);
    });

    test('offers build 35 to build 34 only once', () {
      expect(status('v0.3.3+35', '0.3.3', '34'), GitHubUpdateStatus.available);
      expect(status('v0.3.3+35', '0.3.3', '35'), GitHubUpdateStatus.upToDate);
    });

    test('preserves prerelease precedence even with a newer build', () {
      expect(
        status('v0.2.8-rc.2+20', '0.2.8', '9'),
        GitHubUpdateStatus.upToDate,
      );
      expect(
        status('v0.2.8+10', '0.2.8-rc.2', '9'),
        GitHubUpdateStatus.available,
      );
    });
  });

  group('GitHubRelease parsing', () {
    test('selects the build 35 release APK', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.3.3+35',
        'assets': [
          {
            'name': 'ski-app-v0.3.3.apk',
            'browser_download_url':
                'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.3/ski-app-v0.3.3.apk',
          },
          {
            'name': 'ski-app-v0.3.3+35.apk',
            'browser_download_url':
                'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.3%2B35/ski-app-v0.3.3%2B35.apk',
          },
        ],
      });

      expect(release!.apkAssetName, 'ski-app-v0.3.3+35.apk');
      expect(release.hasApk, isTrue);
    });

    test('selects the v0.3.3 release APK', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.3.3',
        'assets': [
          {
            'name': 'ski-app-v0.3.2.apk',
            'browser_download_url':
                'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.2/ski-app-v0.3.2.apk',
          },
          {
            'name': 'ski-app-v0.3.3.apk',
            'browser_download_url':
                'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.3/ski-app-v0.3.3.apk',
          },
        ],
      });

      expect(release!.apkAssetName, 'ski-app-v0.3.3.apk');
      expect(release.hasApk, isTrue);
    });

    test('selects the workflow APK for each 0.3.1 tag format', () {
      for (final tag in ['v0.3.1', 'v0.3.1+32']) {
        final assetName = 'ski-app-$tag.apk';
        final release = GitHubRelease.fromJson({
          'tag_name': tag,
          'assets': [
            {
              'name': assetName,
              'browser_download_url':
                  'https://github.com/bogdan331x-ai/Krvr/releases/download/$tag/$assetName',
            },
          ],
        });

        expect(release!.apkAssetName, assetName);
        expect(release.hasApk, isTrue);
      }
    });

    test('finds an APK asset case-insensitively', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.4.0',
        'name': 'Ski Tracker 0.4.0',
        'body': '  Bug fixes  ',
        'html_url': 'https://github.com/bogdan331x-ai/ski-tracking-app/releases/tag/v0.4.0',
        'assets': [
          {
            'name': 'ski-app-v0.3.0.apk',
            'browser_download_url': 'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.0/ski-app-v0.3.0.apk',
          },
          {
            'name': 'ski-app-v0.4.0.APK',
            'browser_download_url': 'https://github.com/bogdan331x-ai/ski-tracking-app/releases/download/v0.4.0/ski-app-v0.4.0.APK',
          },
        ],
      });

      expect(release, isNotNull);
      expect(release!.tagName, 'v0.4.0');
      expect(release.body, 'Bug fixes');
      expect(release.apkAssetName, 'ski-app-v0.4.0.APK');
      expect(release.hasApk, isTrue);
    });

    test('does not select an APK for a different release tag', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.3.1',
        'assets': [
          {
            'name': 'ski-app-v0.3.0.apk',
            'browser_download_url': 'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.3.0/ski-app-v0.3.0.apk',
          },
        ],
      });

      expect(release!.hasApk, isFalse);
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
            'name': 'ski-app-v0.5.0.apk',
            'browser_download_url': 'https://example.com/app.apk',
          },
        ],
      });
      expect(release!.hasApk, isFalse);
    });

    test('does not offer an insecure APK URL', () {
      final release = GitHubRelease.fromJson({
        'tag_name': 'v0.2.8',
        'assets': [
          {
            'name': 'ski-app-v0.2.8.apk',
            'browser_download_url': 'http://github.com/app.apk',
          },
        ],
      });
      expect(release!.hasApk, isFalse);
    });
  });

  group('release checks', () {
    late HttpServer server;
    late List<String> requests;
    late int latestStatus;
    late Object latestBody;
    late Object releasesBody;

    setUp(() async {
      requests = [];
      latestStatus = HttpStatus.ok;
      latestBody = {'tag_name': 'v0.2.8', 'assets': []};
      releasesBody = <Object>[];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(request.uri.path);
        final latest = request.uri.path.endsWith('/latest');
        request.response.statusCode = latest ? latestStatus : HttpStatus.ok;
        request.response.write(jsonEncode(latest ? latestBody : releasesBody));
        await request.response.close();
      });
    });

    tearDown(() async => server.close(force: true));

    Future<GitHubRelease?> check() async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      late final List<HttpClient> clients;
      try {
        clients = [HttpClient(), HttpClient()];
      } finally {
        HttpOverrides.global = previousOverrides;
      }
      var index = 0;
      try {
        return await HttpOverrides.runZoned(
          () => GitHubUpdateService().fetchLatestRelease(),
          createHttpClient: (_) => _LocalHttpClient(
            clients[index++],
            Uri.parse('http://127.0.0.1:${server.port}'),
          ),
        );
      } finally {
        for (final client in clients) {
          client.close(force: true);
        }
      }
    }

    test(
      'checks the current repository and returns its latest release',
      () async {
        final release = await check();
        expect(release?.tagName, 'v0.2.8');
        expect(requests, ['/repos/bogdan331x-ai/Krvr/releases/latest']);
      },
    );

    test('falls back to the newest valid published release', () async {
      latestStatus = HttpStatus.notFound;
      latestBody = {'message': 'Not Found'};
      releasesBody = [
        {'tag_name': 'v0.2.7', 'assets': []},
        {'tag_name': 'v0.2.8', 'assets': []},
        {'tag_name': 'v0.3.0', 'draft': true, 'assets': []},
        {'tag_name': 'v0.4.0-rc.1', 'prerelease': true, 'assets': []},
        {'tag_name': 'invalid', 'assets': []},
      ];
      final release = await check();
      expect(release?.tagName, 'v0.2.8');
      expect(requests, [
        '/repos/bogdan331x-ai/Krvr/releases/latest',
        '/repos/bogdan331x-ai/Krvr/releases',
      ]);
    });

    test('surfaces GitHub rate limiting', () async {
      latestStatus = HttpStatus.forbidden;
      await expectLater(
        check(),
        throwsA(
          isA<GitHubUpdateException>().having(
            (error) => error.message,
            'message',
            contains('rate-limited'),
          ),
        ),
      );
    });
  });

  group('APK downloads', () {
    late Directory temporaryDirectory;
    late HttpServer server;
    late List<int> responseBytes;
    late int responseStatus;
    late List<String> requests;
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'krvr-apk-test-',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getTemporaryDirectory') {
              return temporaryDirectory.path;
            }
            throw MissingPluginException(call.method);
          });
      responseStatus = HttpStatus.ok;
      requests = [];
      final archive = Archive()
        ..addFile(ArchiveFile('AndroidManifest.xml', 4, [1, 2, 3, 4]));
      responseBytes = ZipEncoder().encode(archive);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(request.uri.path);
        if (request.uri.path == '/interrupted') {
          final socket = await request.response.detachSocket(
            writeHeaders: false,
          );
          socket.write(
            'HTTP/1.1 200 OK\r\nContent-Length: ${responseBytes.length + 10}\r\n'
            'Connection: close\r\n\r\n',
          );
          socket.add(responseBytes);
          await socket.flush();
          await socket.close();
          return;
        }
        if (request.uri.path == '/redirect') {
          request.response.statusCode = HttpStatus.found;
          request.response.headers.set(HttpHeaders.locationHeader, '/apk');
        } else {
          request.response.statusCode = responseStatus;
          request.response.contentLength = responseBytes.length;
          request.response.add(responseBytes);
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await server.close(force: true);
      await temporaryDirectory.delete(recursive: true);
    });

    Future<File> download(String path) {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      late final HttpClient client;
      try {
        client = HttpClient();
      } finally {
        HttpOverrides.global = previousOverrides;
      }
      final baseUri = Uri.parse('http://127.0.0.1:${server.port}');
      return HttpOverrides.runZoned(
        () => GitHubUpdateService().downloadApk(
          GitHubRelease(
            tagName: 'v0.2.7',
            name: 'v0.2.7',
            body: '',
            htmlUrl: '',
            apkAssetUrl: 'https://github.com$path',
          ),
          onProgress: (_, _) {},
        ),
        createHttpClient: (_) => _LocalHttpClient(client, baseUri),
      );
    }

    test('follows redirects and saves a complete APK', () async {
      final file = await download('/redirect');
      expect(requests, ['/redirect', '/apk']);
      expect(await file.readAsBytes(), responseBytes);
      expect(temporaryDirectory.listSync(), [isA<File>()]);
      expect(file.path, endsWith('.apk'));
    });

    test('reports connection and initial timeout errors clearly', () async {
      for (final (error, message) in [
        (const SocketException('network failed'), 'internet connection'),
        (TimeoutException('timed out'), 'timed out'),
      ]) {
        await expectLater(
          HttpOverrides.runZoned(
            () => GitHubUpdateService().downloadApk(
              const GitHubRelease(
                tagName: 'v0.2.8',
                name: 'v0.2.8',
                body: '',
                htmlUrl: '',
                apkAssetUrl: 'https://github.com/app.apk',
              ),
              onProgress: (_, _) {},
            ),
            createHttpClient: (_) => _FailingHttpClient(error),
          ),
          throwsA(
            isA<GitHubUpdateException>().having(
              (error) => error.message,
              'message',
              contains(message),
            ),
          ),
        );
      }
    });

    test('rejects unsuccessful HTTP responses', () async {
      responseStatus = HttpStatus.notFound;
      await expectLater(
        download('/apk'),
        throwsA(
          isA<GitHubUpdateException>().having(
            (error) => error.message,
            'message',
            contains('HTTP 404'),
          ),
        ),
      );
      expect(temporaryDirectory.listSync(), isEmpty);
    });

    test(
      'reports an interrupted response and removes the partial file',
      () async {
        await expectLater(
          download('/interrupted'),
          throwsA(
            isA<GitHubUpdateException>().having(
              (error) => error.message,
              'message',
              contains('incomplete'),
            ),
          ),
        );
        expect(temporaryDirectory.listSync(), isEmpty);
      },
    );

    test(
      'rejects invalid and truncated APKs without leaving partial files',
      () async {
        final validBytes = responseBytes;
        for (final bytes in [
          <int>[0x50, 0x4b],
          List<int>.filled(40, 0),
          validBytes.sublist(0, validBytes.length - 10),
          ZipEncoder().encode(Archive()..addFile(ArchiveFile('other', 1, [1]))),
        ]) {
          responseBytes = bytes;
          await expectLater(
            download('/apk'),
            throwsA(
              isA<GitHubUpdateException>().having(
                (error) => error.message,
                'message',
                contains('APK'),
              ),
            ),
          );
          expect(temporaryDirectory.listSync(), isEmpty);
        }
      },
    );
  });
}
