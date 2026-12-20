import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:app_links/app_links.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'strava_models.dart';

class StravaService extends ChangeNotifier {
  StravaService(
    this.uid, {
    http.Client? client,
    this.refreshRequest,
    this.networkAvailable,
    this.isCurrentAccount,
    Future<void> Function(StravaTokens tokens)? saveTokens,
  }) : _http = client ?? http.Client(),
       _saveTokensOverride = saveTokens,
       autoUpload = false,
       initialized = false;

  @visibleForTesting
  StravaService.test(
    this.uid, {
    required http.Client client,
    required SharedPreferences preferences,
    required StravaTokens initialTokens,
    required this.refreshRequest,
    this.networkAvailable,
    required Future<void> Function(StravaTokens tokens) saveTokens,
  }) : _http = client,
       isCurrentAccount = _alwaysCurrentAccount,
       _prefs = preferences,
       tokens = initialTokens,
       autoUpload = true,
       initialized = true,
       _saveTokensOverride = saveTokens;

  final String uid;
  final http.Client _http;
  final _secure = const FlutterSecureStorage();
  late final _functions = FirebaseFunctions.instance;
  final Future<Map<String, dynamic>> Function(String token)? refreshRequest;
  final Future<bool> Function()? networkAvailable;
  final bool Function()? isCurrentAccount;
  final Future<void> Function(StravaTokens tokens)? _saveTokensOverride;
  final _links = AppLinks();
  SharedPreferences? _prefs;
  StreamSubscription<Uri>? _linksSubscription;
  StreamSubscription<List<ConnectivityResult>>? _networkSubscription;
  Timer? _timer;
  Future<String>? _refreshFuture;
  Future<void> _queueWrites = Future.value();
  bool _processing = false;
  bool _disconnecting = false;
  bool _disposed = false;
  bool _authorizing = false;
  StravaTokens? tokens;
  bool autoUpload;
  bool initialized;
  String? error;
  final List<StravaUpload> uploads = [];

  String get _tokenKey => 'strava_tokens_$uid';
  String get _queueKey => 'strava_queue_$uid';
  String get _autoKey => 'strava_auto_$uid';
  String get _stateKey => 'strava_state_$uid';
  String externalId(String sessionId) => 'krvr-$uid-$sessionId';

  static bool _alwaysCurrentAccount() => true;

  void _ensureAccount() {
    if (!(isCurrentAccount?.call() ??
        FirebaseAuth.instance.currentUser?.uid == uid)) {
      throw StateError('The signed-in account changed.');
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      final saved = await _secure.read(key: _tokenKey);
      if (_disposed) return;
      if (saved != null) {
        tokens = StravaTokens.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
      }
      autoUpload = _prefs!.getBool(_autoKey) ?? false;
      final queue = _prefs!.getString(_queueKey);
      if (queue != null) {
        uploads.addAll(
          (jsonDecode(queue) as List).map(
            (item) => StravaUpload.fromJson(item as Map<String, dynamic>),
          ),
        );
        for (final item in uploads) {
          item.recoverAfterRestart();
        }
        await _saveQueue();
        if (_disposed) return;
      }
      _linksSubscription = _links.uriLinkStream.listen(
        (uri) => unawaited(handleCallback(uri)),
        onError: (Object e) => _setError('Strava callback failed: $e'),
      );
      final initial = await _links.getInitialLink();
      if (_disposed) return;
      if (initial != null) unawaited(handleCallback(initial));
      _networkSubscription = Connectivity().onConnectivityChanged.listen((
        result,
      ) {
        if (!result.contains(ConnectivityResult.none)) {
          for (final item in uploads) {
            if (item.status == StravaUploadStatus.pending &&
                item.error == 'No network connection.') {
              item.retryAt = null;
            }
          }
          unawaited(processQueue());
        }
      }, onError: (Object e) => _setError('Network monitoring failed: $e'));
      _timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(processQueue()),
      );
      initialized = true;
      _changed();
      unawaited(processQueue());
    } on StateError catch (e) {
      _setError('Could not initialize Strava: $e');
    } on Exception catch (e) {
      _setError('Could not initialize Strava: $e');
    }
  }

  Future<void> connect() async {
    _ensureAccount();
    if (_prefs == null) throw StateError('Strava is not initialized.');
    final result = await _functions.httpsCallable('stravaStart').call();
    _ensureAccount();
    final data = Map<String, dynamic>.from(result.data as Map);
    final state = data['state'] as String;
    final url = Uri.parse(data['url'] as String);
    if (url.scheme != 'https' || url.host != 'www.strava.com') {
      throw const FormatException('Invalid Strava authorization URL.');
    }
    if (!await _prefs!.setString(_stateKey, state)) {
      throw StateError('Could not save authorization state.');
    }
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not open Strava authorization.');
    }
  }

  Future<void> handleCallback(Uri uri) async {
    if (uri.scheme != 'krvr' || uri.host != 'oauth' || uri.path != '/strava') {
      return;
    }
    final state = uri.queryParameters['state'];
    if (state == null ||
        state != _prefs?.getString(_stateKey) ||
        _authorizing) {
      return;
    }
    _authorizing = true;
    try {
      _ensureAccount();
      final result = await _functions.httpsCallable('stravaFinish').call({
        'state': state,
      });
      _ensureAccount();
      final received = StravaTokens.fromJson(
        Map<String, dynamic>.from(result.data as Map),
      );
      await _secure.write(key: _tokenKey, value: jsonEncode(received.toJson()));
      tokens = received;
      await _functions.httpsCallable('stravaAcknowledge').call({
        'state': state,
      });
      await _prefs!.remove(_stateKey);
      error = null;
      _changed();
      unawaited(processQueue());
    } on StateError catch (e) {
      _setError('Strava authorization failed: $e');
    } on Exception catch (e) {
      _setError('Strava authorization failed: $e');
    } finally {
      _authorizing = false;
    }
  }

  Future<void> disconnect() async {
    _ensureAccount();
    if (_processing || _disconnecting) {
      throw StateError('Wait for the current Strava upload to finish.');
    }
    _disconnecting = true;
    try {
      final current = tokens;
      String? revokeError;
      if (current != null) {
        try {
          final access = await accessToken();
          final response = await _http
              .post(
                Uri.https('www.strava.com', '/oauth/deauthorize'),
                headers: {'Authorization': 'Bearer $access'},
              )
              .timeout(const Duration(seconds: 20));
          if (response.statusCode < 200 || response.statusCode >= 300) {
            revokeError = 'Strava returned HTTP ${response.statusCode}.';
          }
        } on TimeoutException catch (error) {
          revokeError = error.toString();
        } on http.ClientException catch (error) {
          revokeError = error.toString();
        } on FirebaseFunctionsException catch (error) {
          revokeError = error.message ?? error.code;
        }
      }
      await _secure.delete(key: _tokenKey);
      tokens = null;
      autoUpload = false;
      if (!await _prefs!.setBool(_autoKey, false)) {
        throw StateError('Could not save the Strava disconnect preference.');
      }
      _changed();
      if (revokeError != null) {
        throw StateError(
          'Disconnected locally, but Strava could not be revoked ($revokeError). Revoke Krvr in Strava settings.',
        );
      }
    } finally {
      _disconnecting = false;
    }
  }

  Future<void> setAutoUpload(bool enabled) async {
    if (enabled && tokens == null) throw StateError('Connect Strava first.');
    if (!await _prefs!.setBool(_autoKey, enabled)) {
      throw StateError('Could not save auto-upload preference.');
    }
    autoUpload = enabled;
    _changed();
  }

  Future<String> accessToken() {
    _ensureAccount();
    final current = tokens;
    if (current == null) throw StateError('Strava is not connected.');
    if (current.expiresAt >
        DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300) {
      return Future.value(current.accessToken);
    }
    return _refreshFuture ??= _refresh(current)
        .whenComplete(() => _refreshFuture = null);
  }

  Future<String> _refresh(StravaTokens current) async {
    final request = refreshRequest;
    final Map<String, dynamic> response;
    if (request != null) {
      response = await request(current.refreshToken);
    } else {
      final result = await _functions.httpsCallable('stravaRefresh').call({
        'refreshToken': current.refreshToken,
      });
      response = Map<String, dynamic>.from(result.data as Map);
    }
    final next = StravaTokens.fromJson(response, previous: current);
    final saveTokens = _saveTokensOverride;
    if (saveTokens != null) {
      await saveTokens(next);
    } else {
      await _secure.write(key: _tokenKey, value: jsonEncode(next.toJson()));
    }
    tokens = next;
    _changed();
    return next.accessToken;
  }

  Future<void> enqueue({
    required String sessionId,
    required String name,
    required String gpx,
    String? validationError,
  }) async {
    _ensureAccount();
    if (_disconnecting) {
      throw StateError('Strava is disconnecting; the activity was not queued.');
    }
    final current = tokens;
    if (!autoUpload || current == null) return;
    final id = externalId(sessionId);
    if (uploads.any((item) => item.externalId == id)) return;
    uploads.add(
      StravaUpload(
        externalId: id,
        name: name,
        gpx: gpx,
        athleteId: current.athleteId,
        status: validationError == null
            ? StravaUploadStatus.pending
            : StravaUploadStatus.failed,
        error: validationError,
      ),
    );
    await _saveQueue();
    _changed();
    unawaited(processQueue());
  }

  Future<void> retry(String sessionId) async {
    _ensureAccount();
    final item = uploads.firstWhere(
      (item) => item.externalId == externalId(sessionId),
    );
    if (item.status == StravaUploadStatus.uploaded ||
        item.status == StravaUploadStatus.uploading) {
      return;
    }
    if (item.gpx.isEmpty) {
      throw StateError('This session has no timestamped GPS points to upload.');
    }
    if (item.error == 'Strava rate limit reached.' &&
        (item.retryAt?.isAfter(DateTime.now()) ?? false)) {
      throw StateError(
        'Strava rate limit is active. Please wait before retrying.',
      );
    }
    item.status = StravaUploadStatus.pending;
    item.error = null;
    item.retryAt = null;
    await _saveQueue();
    _changed();
    unawaited(processQueue());
  }

  Future<void> clearAccountData() async {
    if (_processing) {
      throw StateError('Wait for the current Strava upload to finish.');
    }
    if (tokens != null) await disconnect();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await _secure.delete(key: _tokenKey);
    await _queueWrites;
    for (final key in [_queueKey, _autoKey, _stateKey]) {
      await prefs.remove(key);
    }
    uploads.clear();
    _changed();
  }

  Future<void> discardSession(String sessionId) async {
    final id = externalId(sessionId);
    final matches = uploads.where((item) => item.externalId == id);
    if (matches.isEmpty) return;
    final item = matches.first;
    if (item.status == StravaUploadStatus.uploading ||
        (item.status == StravaUploadStatus.pending && item.uploadId != null)) {
      throw StateError(
        'Wait for the Strava upload to finish before deleting this session.',
      );
    }
    uploads.remove(item);
    await _saveQueue();
    _changed();
  }

  Future<void> _saveQueue() async {
    final prefs = _prefs;
    if (prefs == null) throw StateError('Strava queue storage is unavailable.');
    final encoded = jsonEncode(uploads.map((e) => e.toJson()).toList());
    final write = _queueWrites.then((_) async {
      if (!await prefs.setString(_queueKey, encoded)) {
        throw StateError('Could not persist the Strava upload queue.');
      }
    });
    _queueWrites = write.then(
      (_) {},
      onError: (Object error, StackTrace stack) {
        debugPrint('Strava queue write failed: $error\n$stack');
      },
    );
    await write;
  }

  void _setError(String message) {
    debugPrint(message);
    error = message;
    _changed();
  }

  Future<void> processQueue() async {
    if (_processing ||
        _disconnecting ||
        _disposed ||
        tokens == null ||
        _prefs == null) {
      return;
    }
    _processing = true;
    try {
      _ensureAccount();
      for (final item in List<StravaUpload>.of(uploads)) {
        if (_disposed || tokens == null) break;
        if (!uploads.contains(item)) continue;
        if (item.status != StravaUploadStatus.pending ||
            (item.retryAt?.isAfter(DateTime.now()) ?? false)) {
          continue;
        }
        if (item.athleteId != tokens!.athleteId) {
          item.status = StravaUploadStatus.failed;
          item.error = 'This activity belongs to a different Strava account.';
          await _saveQueue();
          _changed();
          continue;
        }
        await _process(item);
      }
    } on StateError catch (e) {
      _setError('Strava queue failed: $e');
    } on Exception catch (e) {
      _setError('Strava queue failed: $e');
    } finally {
      _processing = false;
    }
  }

  Future<void> _process(StravaUpload item) async {
    item.status = StravaUploadStatus.uploading;
    try {
      await _saveQueue();
    } on StateError {
      item.status = StravaUploadStatus.pending;
      rethrow;
    } on Exception {
      item.status = StravaUploadStatus.pending;
      rethrow;
    }
    _changed();
    try {
      final token = await accessToken();
      if (item.uploadId == null) {
        final checkNetwork = networkAvailable;
        final connected = checkNetwork == null
            ? !(await Connectivity().checkConnectivity()).contains(
                ConnectivityResult.none,
              )
            : await checkNetwork();
        if (!connected) {
          throw const _TemporaryStravaError('No network connection.');
        }
        final request = http.MultipartRequest(
          'POST',
          Uri.https('www.strava.com', '/api/v3/uploads'),
        );
        request.headers['Authorization'] = 'Bearer $token';
        request.fields.addAll({
          'data_type': 'gpx',
          'external_id': item.externalId,
          'name': item.name,
          'description': 'Recorded with Krvr',
          'activity_type': 'AlpineSki',
        });
        request.files.add(
          http.MultipartFile.fromString(
            'file',
            item.gpx,
            filename: 'activity.gpx',
          ),
        );
        _ensureAccount();
        final http.Response response;
        try {
          response = await http.Response.fromStream(
            await _http.send(request).timeout(const Duration(seconds: 30)),
          ).timeout(const Duration(seconds: 30));
        } on TimeoutException {
          throw const _PermanentStravaError(stravaUploadOutcomeUnknown);
        } on http.ClientException {
          throw const _PermanentStravaError(stravaUploadOutcomeUnknown);
        }
        _checkResponse(response);
        final Object? id;
        try {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          id = data['id_str'] ?? data['id'];
        } on FormatException {
          throw const _PermanentStravaError(stravaUploadOutcomeUnknown);
        } on TypeError {
          throw const _PermanentStravaError(stravaUploadOutcomeUnknown);
        }
        if (id == null) {
          throw const _PermanentStravaError(stravaUploadOutcomeUnknown);
        }
        item.uploadId = id.toString();
        await _saveQueue();
      }
      for (var attempt = 0; attempt < 10; attempt++) {
        final response = await _http
            .get(
              Uri.https('www.strava.com', '/api/v3/uploads/${item.uploadId}'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 20));
        _checkResponse(response);
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['error'] != null) {
          throw _PermanentStravaError(data['error'].toString());
        }
        if (data['activity_id'] != null) {
          item.status = StravaUploadStatus.uploaded;
          item.activityId = data['activity_id'].toString();
          item.error = null;
          await _saveQueue();
          _changed();
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      throw const _TemporaryStravaError(
        'Strava is still processing the upload.',
      );
    } on _PermanentStravaError catch (e) {
      item.status = StravaUploadStatus.failed;
      item.error = e.message;
    } on _TemporaryStravaError catch (e) {
      item.status = StravaUploadStatus.pending;
      item.error = e.message;
      item.attempts++;
      item.retryAt = DateTime.now().add(
        e.retryAfter ??
            Duration(
              seconds: math.min(
                3600,
                30 * (1 << math.min(item.attempts - 1, 7)),
              ),
            ),
      );
    } on StateError catch (e) {
      _deferUpload(item, e.toString());
    } on Exception catch (e) {
      _deferUpload(item, e.toString());
    }
    await _saveQueue();
    _changed();
  }

  void _deferUpload(StravaUpload item, String message) {
    item.status = StravaUploadStatus.pending;
    item.error = message;
    item.attempts++;
    item.retryAt = DateTime.now().add(
      Duration(
        seconds: math.min(3600, 30 * (1 << math.min(item.attempts - 1, 7))),
      ),
    );
  }

  void _checkResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 429) {
      final retrySeconds = int.tryParse(response.headers['retry-after'] ?? '');
      throw _TemporaryStravaError(
        'Strava rate limit reached.',
        retryAfter: Duration(seconds: retrySeconds ?? 900),
      );
    }
    if (response.statusCode == 401 && tokens != null) {
      final current = tokens!;
      tokens = StravaTokens(
        accessToken: current.accessToken,
        refreshToken: current.refreshToken,
        expiresAt: 0,
        athleteId: current.athleteId,
        athleteName: current.athleteName,
      );
    }
    if (response.statusCode >= 500 || response.statusCode == 401) {
      throw _TemporaryStravaError(
        'Strava returned HTTP ${response.statusCode}.',
      );
    }
    throw _PermanentStravaError(
      'Strava rejected the upload (HTTP ${response.statusCode}): ${response.body}',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_linksSubscription?.cancel());
    unawaited(_networkSubscription?.cancel());
    _http.close();
    super.dispose();
  }
}

class _PermanentStravaError implements Exception {
  const _PermanentStravaError(this.message);
  final String message;
  @override
  String toString() => message;
}

class _TemporaryStravaError implements Exception {
  const _TemporaryStravaError(this.message, {this.retryAfter});
  final String message;
  final Duration? retryAfter;
  @override
  String toString() => message;
}
