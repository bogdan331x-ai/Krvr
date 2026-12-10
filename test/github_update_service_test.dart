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

  group('APK downloads', () {
    late Directory temporaryDirectory;
    late HttpServer server;
    late List<int> responseBytes;
    late int responseStatus;
    late List<String> requests;
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp('krvr-apk-test-');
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
          final socket = await request.response.detachSocket(writeHeaders: false);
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

    test('reports an interrupted response and removes the partial file', () async {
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
    });

    test('rejects invalid and truncated APKs without leaving partial files', () async {
      final validBytes = responseBytes;
      for (final bytes in [
        <int>[0x50, 0x4b],
        List<int>.filled(40, 0),
        validBytes.sublist(0, validBytes.length - 10),
        ZipEncoder().encode(
          Archive()..addFile(ArchiveFile('other', 1, [1])),
        ),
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
    });
  });
}
