import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

const _githubOwner = 'bogdan331x-ai';
const _githubRepository = 'Krvr';
const _githubApiBase =
    'https://api.github.com/repos/$_githubOwner/$_githubRepository';
const _requestTimeout = Duration(seconds: 20);
const _maximumApkSizeBytes = 300 * 1024 * 1024;

class GitHubRelease {
  const GitHubRelease({
    required this.tagName,
    required this.name,
    required this.body,
    required this.htmlUrl,
    this.apkAssetName,
    this.apkAssetUrl,
  });

  final String tagName;
  final String name;
  final String body;
  final String htmlUrl;
  final String? apkAssetName;
  final String? apkAssetUrl;

  bool get hasApk => apkAssetUrl != null;

  static GitHubRelease? fromJson(Map<String, dynamic> json) {
    final tagName = json['tag_name'];
    if (tagName is! String || !GitHubUpdateService.isValidVersion(tagName)) {
      return null;
    }

    final rawAssets = json['assets'];
    final assets = rawAssets is List ? rawAssets : const [];
    String? apkAssetName;
    String? apkAssetUrl;
    for (final rawAsset in assets) {
      if (rawAsset is! Map) continue;
      final asset = Map<String, dynamic>.from(rawAsset);
      final name = asset['name'];
      final url = asset['browser_download_url'];
      final uri = url is String ? Uri.tryParse(url) : null;
      if (name is String &&
          name.toLowerCase() == 'ski-app-$tagName.apk'.toLowerCase() &&
          url is String &&
          uri?.scheme == 'https' &&
          uri?.host == 'github.com') {
        apkAssetName = name;
        apkAssetUrl = url;
        break;
      }
    }

    final bodyValue = json['body'];
    final releaseName = json['name'];
    final htmlUrl = json['html_url'];
    return GitHubRelease(
      tagName: tagName,
      name: releaseName is String && releaseName.trim().isNotEmpty
          ? releaseName.trim()
          : tagName,
      body: bodyValue is String ? bodyValue.trim() : '',
      htmlUrl: htmlUrl is String ? htmlUrl : '',
      apkAssetName: apkAssetName,
      apkAssetUrl: apkAssetUrl,
    );
  }
}

class GitHubUpdateException implements Exception {
  const GitHubUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum GitHubUpdateStatus { noRelease, upToDate, available, incompatibleBuild }

class GitHubUpdateService {
  static bool isValidVersion(String version) => _parseVersion(version) != null;

  Future<GitHubRelease?> fetchLatestRelease() async {
    final latestResponse = await _getJson('$_githubApiBase/releases/latest');
    if (latestResponse.statusCode == HttpStatus.ok) {
      final latestBody = latestResponse.body;
      final latestJson = latestBody is Map
          ? Map<String, dynamic>.from(latestBody)
          : null;
      final release = GitHubRelease.fromJson(latestJson ?? const {});
      if (release != null &&
          latestJson?['draft'] != true &&
          latestJson?['prerelease'] != true) {
        return release;
      }
    } else if (latestResponse.statusCode != HttpStatus.notFound) {
      throw _httpError(latestResponse.statusCode);
    }

    final releasesResponse = await _getJson(
      '$_githubApiBase/releases?per_page=30',
    );
    if (releasesResponse.statusCode != HttpStatus.ok) {
      throw _httpError(releasesResponse.statusCode);
    }
    final data = releasesResponse.body;
    if (data is! List) {
      throw const GitHubUpdateException(
        'GitHub returned an unexpected releases response.',
      );
    }

    GitHubRelease? newest;
    for (final item in data) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      if (json['draft'] == true || json['prerelease'] == true) continue;
      final release = GitHubRelease.fromJson(json);
      if (release == null) continue;
      if (newest == null ||
          compareVersions(release.tagName, newest.tagName) > 0) {
        newest = release;
      }
    }
    return newest;
  }

  Future<File> downloadApk(
    GitHubRelease release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final assetUrl = release.apkAssetUrl;
    final uri = assetUrl == null ? null : Uri.tryParse(assetUrl);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      throw const GitHubUpdateException(
        'This release does not have a valid APK download.',
      );
    }

    final client = _newClient();
    try {
      final response = await _getResponse(client, uri);
      if (response.statusCode != HttpStatus.ok) {
        throw _httpError(response.statusCode);
      }
      final totalBytes = response.contentLength;
      if (totalBytes > _maximumApkSizeBytes) {
        throw const GitHubUpdateException(
          'The APK is larger than the allowed download size.',
        );
      }

      final directory = await getTemporaryDirectory();
      final safeTag = release.tagName.replaceAll(
        RegExp(r'[^A-Za-z0-9._-]'),
        '_',
      );
      final apkFile = File(
        '${directory.path}${Platform.pathSeparator}ski-app-$safeTag-${DateTime.now().millisecondsSinceEpoch}.apk',
      );
      final partialFile = File('${apkFile.path}.part');
      final sink = partialFile.openWrite();
      var receivedBytes = 0;
      var sinkClosed = false;
      final progressWatch = Stopwatch()..start();
      var lastReportedBytes = 0;
      var lastReportedMs = 0;

      try {
        await for (final chunk in response.timeout(_requestTimeout)) {
          receivedBytes += chunk.length;
          if (receivedBytes > _maximumApkSizeBytes) {
            throw const GitHubUpdateException(
              'The APK is larger than the allowed download size.',
            );
          }
          sink.add(chunk);
          final elapsedMs = progressWatch.elapsedMilliseconds;
          final step = totalBytes > 0 ? totalBytes ~/ 100 : 512 * 1024;
          if (elapsedMs - lastReportedMs >= 150 &&
              receivedBytes - lastReportedBytes >= step) {
            lastReportedMs = elapsedMs;
            lastReportedBytes = receivedBytes;
            onProgress(receivedBytes, totalBytes);
          }
        }
        onProgress(receivedBytes, totalBytes);
        await sink.flush();
        await sink.close();
        sinkClosed = true;
        if (receivedBytes < 26 ||
            await partialFile.length() != receivedBytes ||
            (totalBytes >= 0 && receivedBytes != totalBytes)) {
          throw const GitHubUpdateException(
            'The APK download was incomplete. Please try again.',
          );
        }
        final partialPath = partialFile.path;
        await Isolate.run(() => _validateApk(File(partialPath)));
        await partialFile.rename(apkFile.path);
        return apkFile;
      } on Object catch (error, stackTrace) {
        if (!sinkClosed) await sink.close();
        if (await partialFile.exists()) await partialFile.delete();
        if (error is HttpException || error is TimeoutException) {
          throw const GitHubUpdateException(
            'The APK download was interrupted or incomplete. Please try again.',
          );
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
    } on SocketException {
      throw const GitHubUpdateException(
        'Could not download the APK. Check your internet connection and retry.',
      );
    } on TimeoutException {
      throw const GitHubUpdateException(
        'The APK download timed out. Please try again.',
      );
    } on HttpException {
      throw const GitHubUpdateException(
        'The APK download was interrupted. Please try again.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> _validateApk(File file) async {
    final input = InputFileStream(file.path);
    try {
      final signature = input.readBytes(4).toUint8List();
      if (signature.length != 4 ||
          signature[0] != 0x50 ||
          signature[1] != 0x4b ||
          signature[2] != 0x03 ||
          signature[3] != 0x04) {
        throw const GitHubUpdateException(
          'The downloaded file is not a valid APK. Please try again.',
        );
      }
      final directory = ZipDirectory();
      var hasManifest = false;
      for (final entry in directory.headers(
        input,
        verify: true,
        files: false,
      )) {
        if (entry.filename == 'AndroidManifest.xml') hasManifest = true;
      }
      if (directory.filePosition < 0 || !hasManifest) {
        throw const GitHubUpdateException(
          'The downloaded APK is invalid or incomplete. Please try again.',
        );
      }
    } on ArchiveException {
      throw const GitHubUpdateException(
        'The downloaded APK is invalid or incomplete. Please try again.',
      );
    } on RangeError {
      throw const GitHubUpdateException(
        'The downloaded APK is invalid or incomplete. Please try again.',
      );
    } on FormatException {
      throw const GitHubUpdateException(
        'The downloaded APK is invalid or incomplete. Please try again.',
      );
    } finally {
      await input.close();
    }
  }

  static bool isNewerVersion(String candidate, String current) =>
      compareVersions(candidate, current) > 0;

  static GitHubUpdateStatus evaluateUpdate({
    required GitHubRelease? release,
    required String currentVersion,
    required String currentBuildNumber,
  }) {
    if (release == null) return GitHubUpdateStatus.noRelease;

    final comparison = compareVersions(release.tagName, currentVersion);
    if (comparison < 0) return GitHubUpdateStatus.upToDate;

    final releaseBuild = _parseVersion(release.tagName)!.numericBuild;
    final installedBuild = int.tryParse(currentBuildNumber);
    if (releaseBuild != null && installedBuild != null && installedBuild >= 0) {
      if (releaseBuild <= installedBuild) {
        return comparison > 0
            ? GitHubUpdateStatus.incompatibleBuild
            : GitHubUpdateStatus.upToDate;
      }
      return GitHubUpdateStatus.available;
    }

    return comparison > 0
        ? GitHubUpdateStatus.available
        : GitHubUpdateStatus.upToDate;
  }

  static int compareVersions(String first, String second) {
    final firstVersion = _parseVersion(first);
    final secondVersion = _parseVersion(second);
    if (firstVersion == null || secondVersion == null) {
      throw ArgumentError('Expected semantic versions: "$first", "$second".');
    }

    for (var index = 0; index < 3; index++) {
      final comparison = _compareNumericIdentifiers(
        firstVersion.core[index],
        secondVersion.core[index],
      );
      if (comparison != 0) return comparison;
    }

    final firstPreRelease = firstVersion.preRelease;
    final secondPreRelease = secondVersion.preRelease;
    if (firstPreRelease.isEmpty || secondPreRelease.isEmpty) {
      if (firstPreRelease.isEmpty == secondPreRelease.isEmpty) return 0;
      return firstPreRelease.isEmpty ? 1 : -1;
    }

    final sharedLength = firstPreRelease.length < secondPreRelease.length
        ? firstPreRelease.length
        : secondPreRelease.length;
    for (var index = 0; index < sharedLength; index++) {
      final firstPart = firstPreRelease[index];
      final secondPart = secondPreRelease[index];
      if (firstPart == secondPart) continue;
      final firstNumeric = RegExp(r'^\d+$').hasMatch(firstPart);
      final secondNumeric = RegExp(r'^\d+$').hasMatch(secondPart);
      if (firstNumeric && secondNumeric) {
        return _compareNumericIdentifiers(firstPart, secondPart);
      }
      if (firstNumeric) return -1;
      if (secondNumeric) return 1;
      return firstPart.compareTo(secondPart);
    }
    return firstPreRelease.length.compareTo(secondPreRelease.length);
  }

  static _ParsedVersion? _parseVersion(String input) {
    final match = RegExp(
      r'^[vV]?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
      r'(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?'
      r'(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$',
    ).firstMatch(input.trim());
    if (match == null) return null;
    final core = [match.group(1)!, match.group(2)!, match.group(3)!];
    final preRelease = match.group(4)?.split('.') ?? const <String>[];
    if (preRelease.any(
      (part) => part.length > 1 && RegExp(r'^0\d+$').hasMatch(part),
    )) {
      return null;
    }
    final build = match.group(5);
    final numericBuild = build != null && RegExp(r'^\d+$').hasMatch(build)
        ? int.tryParse(build)
        : null;
    return _ParsedVersion(
      core: core,
      preRelease: preRelease,
      numericBuild: numericBuild,
    );
  }

  static int _compareNumericIdentifiers(String first, String second) {
    final lengthComparison = first.length.compareTo(second.length);
    return lengthComparison != 0 ? lengthComparison : first.compareTo(second);
  }

  static HttpClient _newClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = 8;

  static Future<_GitHubResponse> _getJson(String url) async {
    final client = _newClient();
    try {
      final response = await _getResponse(client, Uri.parse(url));
      final bodyText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(_requestTimeout);
      Object? body;
      if (bodyText.isNotEmpty) {
        try {
          body = jsonDecode(bodyText);
        } on FormatException {
          throw const GitHubUpdateException(
            'GitHub returned invalid JSON while checking for updates.',
          );
        }
      }
      return _GitHubResponse(response.statusCode, body);
    } on SocketException {
      throw const GitHubUpdateException(
        'Could not connect to GitHub. Check your internet connection.',
      );
    } on TimeoutException {
      throw const GitHubUpdateException(
        'GitHub did not respond in time. Please try again later.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<HttpClientResponse> _getResponse(
    HttpClient client,
    Uri uri,
  ) async {
    final request = await client.getUrl(uri).timeout(_requestTimeout);
    request.followRedirects = true;
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'flutter-application-ski')
      ..set('X-GitHub-Api-Version', '2022-11-28');
    return request.close().timeout(_requestTimeout);
  }

  static GitHubUpdateException _httpError(int statusCode) =>
      GitHubUpdateException(
        statusCode == HttpStatus.forbidden
            ? 'GitHub rate-limited the update check. Please try again later.'
            : 'GitHub update request failed (HTTP $statusCode).',
      );
}

class _GitHubResponse {
  const _GitHubResponse(this.statusCode, this.body);

  final int statusCode;
  final Object? body;
}

class _ParsedVersion {
  const _ParsedVersion({
    required this.core,
    required this.preRelease,
    required this.numericBuild,
  });

  final List<String> core;
  final List<String> preRelease;
  final int? numericBuild;
}
