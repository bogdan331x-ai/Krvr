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
       _authOverride = null,
       _prepareAuthenticationOverride = null,
       _callableOverride = null,
       _launchOverride = null,
       autoUpload = false,
       initialized = false;

  @visibleForTesting
  StravaService.test(
    this.uid, {
    required http.Client client,
    required SharedPreferences preferences,
    required StravaTokens? initialTokens,
    this.refreshRequest,
    this.networkAvailable,
    required Future<void> Function(StravaTokens tokens) saveTokens,
    Future<Object?> Function(String name, Map<String, dynamic>? data)?
    callableRequest,
    Future<bool> Function(Uri url)? launchAuthorization,
    FirebaseAuth? auth,
    Future<void> Function()? prepareAuthentication,
  }) : _http = client,
       isCurrentAccount = auth == null ? _alwaysCurrentAccount : null,
       _prefs = preferences,
       tokens = initialTokens,
       autoUpload = initialTokens != null,
       initialized = true,
       _saveTokensOverride = saveTokens,
       _authOverride = auth,
       _prepareAuthenticationOverride =
           prepareAuthentication ?? (auth == null ? _skipAuthentication : null),
       _callableOverride = callableRequest,
       _launchOverride = launchAuthorization;

  final String uid;
  final http.Client _http;
  final _secure = const FlutterSecureStorage();
  final FirebaseAuth? _authOverride;
  final Future<void> Function()? _prepareAuthenticationOverride;
  late final _auth = _authOverride ?? FirebaseAuth.instance;
  late final _functions = FirebaseFunctions.instanceFor(
    app: _auth.app,
    region: 'us-central1',
  );
  final Future<Map<String, dynamic>> Function(String token)? refreshRequest;
  final Future<bool> Function()? networkAvailable;
  final bool Function()? isCurrentAccount;
  final Future<void> Function(StravaTokens tokens)? _saveTokensOverride;
  final Future<Object?> Function(String name, Map<String, dynamic>? data)?
  _callableOverride;
  final Future<bool> Function(Uri url)? _launchOverride;
  final _links = AppLinks();
  SharedPreferences? _prefs;
  StreamSubscription<Uri>? _linksSubscription;
  StreamSubscription<List<ConnectivityResult>>? _networkSubscription;
  Timer? _timer;
  bool _foreground = true;

  /// The retry queue only polls while the app is visible.
  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (initialized) _scheduleQueueTimer();
  }

  void _scheduleQueueTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_foreground || _disposed) return;
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(processQueue()),
    );
  }
  Future<String>? _refreshFuture;
  Future<void> _queueWrites = Future.value();
  bool _processing = false;
  bool _disconnecting = false;
  bool _disposed = false;
  bool _authorizing = false;
  bool _starting = false;
  bool _manualRefresh = false;
  bool _importing = false;
  String? _importsAthleteId;
  List<StravaActivity> _importedActivities = [];
  int? _lastImportTimestamp;
  int? _importAfter;
  int? _importBefore;
  int? _importNewest;
  int _importPage = 1;
  bool _importStarted = false;
  bool _hasMoreImports = false;
  String? importError;
  StravaTokens? tokens;
  bool autoUpload;
  bool initialized;
  String? error;
  final List<StravaUpload> uploads = [];

  String get _tokenKey => 'strava_tokens_$uid';
  String get _queueKey => 'strava_queue_$uid';
  String get _autoKey => 'strava_auto_$uid';
  String get _stateKey => 'strava_state_$uid';
  String get _importsKey => 'strava_imports_$uid';
  bool get isBusy =>
      _starting ||
      _authorizing ||
      _disconnecting ||
      _manualRefresh ||
      _importing ||
      _processing;
  bool get awaitingAuthorization =>
      tokens == null && _prefs?.getString(_stateKey) != null;
  bool get isImporting => _importing;
  bool get hasMoreImports => _hasMoreImports;
  bool get importStarted => _importStarted;
  List<StravaActivity> get importedActivities =>
      List.unmodifiable(_importedActivities);
  String externalId(String sessionId) => 'krvr-$uid-$sessionId';

  static bool _alwaysCurrentAccount() => true;
  static Future<void> _skipAuthentication() async {}

  void _ensureAccount() {
    final check = isCurrentAccount;
    if (check != null) {
      if (!check()) {
        throw StateError(
          'The signed-in account changed. Please sign in again.',
        );
      }
      return;
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Please sign in to Krvr to use Strava.');
    }
    if (user.uid != uid) {
      throw StateError('The signed-in account changed. Please sign in again.');
    }
  }

  Future<void> _prepareAuthentication() async {
    final override = _prepareAuthenticationOverride;
    if (override != null) {
      await override();
    } else {
      _ensureAccount();
      final user = _auth.currentUser;
      if (user == null) {
        throw StateError('Please sign in to Krvr to use Strava.');
      }
      final String? token;
      try {
        token = await user.getIdToken(true);
      } on FirebaseAuthException catch (error) {
        if (error.code == 'user-token-expired' ||
            error.code == 'invalid-user-token' ||
            error.code == 'user-disabled' ||
            error.code == 'user-not-found') {
          throw StateError(
            'Your Krvr sign-in has expired. Please sign in again.',
          );
        }
        rethrow;
      }
      if (token == null || token.isEmpty) {
        throw StateError(
          'Your Krvr sign-in could not be verified. Please sign in again.',
        );
      }
      if (_auth.currentUser?.uid != uid) {
        throw StateError(
          'The signed-in account changed. Please sign in again.',
        );
      }
    }
    _ensureAccount();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<Object?> _call(String name, [Map<String, dynamic>? data]) async {
    try {
      final override = _callableOverride;
      if (override != null) return await override(name, data);
      final result = await _functions.httpsCallable(name).call(data);
      return result.data;
    } on FirebaseFunctionsException catch (error) {
      if (error.code == 'unauthenticated') {
        throw StateError(
          'Your Krvr sign-in could not be verified. Please sign out and sign in again.',
        );
      }
      rethrow;
    }
  }

  Map<String, dynamic> _responseMap(Object? value) {
    if (value is! Map || value.keys.any((key) => key is! String)) {
      throw const FormatException('Invalid Strava service response.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<void> _saveTokens(StravaTokens value) async {
    final saveTokens = _saveTokensOverride;
    if (saveTokens != null) {
      await saveTokens(value);
    } else {
      await _secure.write(key: _tokenKey, value: jsonEncode(value.toJson()));
    }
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
        if (_prefs!.containsKey(_stateKey) &&
            !await _prefs!.remove(_stateKey)) {
          throw StateError('Could not clear authorization state.');
        }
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
      _scheduleQueueTimer();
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
    if (isBusy || awaitingAuthorization || tokens != null) {
      throw StateError('A Strava connection is already in progress or active.');
    }
    _starting = true;
    error = null;
    _changed();
    try {
      await _prepareAuthentication();
      final result = await _call('stravaStart');
      _ensureAccount();
      final data = _responseMap(result);
      final state = data['state'];
      final urlString = data['url'];
      if (state is! String || state.isEmpty || urlString is! String) {
        throw const FormatException('Invalid Strava authorization response.');
      }
      final url = Uri.parse(urlString);
      if (url.scheme != 'https' || url.host != 'www.strava.com') {
        throw const FormatException('Invalid Strava authorization URL.');
      }
      if (!await _prefs!.setString(_stateKey, state)) {
        throw StateError('Could not save authorization state.');
      }
      final launch = _launchOverride;
      var opened = false;
      try {
        opened = launch == null
            ? await launchUrl(url, mode: LaunchMode.externalApplication)
            : await launch(url);
      } finally {
        if (!opened && !_authorizing && _prefs!.getString(_stateKey) == state) {
          if (!await _prefs!.remove(_stateKey)) {
            throw StateError('Could not clear authorization state.');
          }
        }
      }
      if (!opened) {
        throw StateError('Could not open Strava authorization.');
      }
    } finally {
      _starting = false;
      _changed();
    }
  }

  Future<void> cancelAuthorization() async {
    _ensureAccount();
    if (isBusy) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    final prefs = _prefs;
    if (prefs == null) throw StateError('Strava is not initialized.');
    if (!await prefs.remove(_stateKey)) {
      throw StateError('Could not clear authorization state.');
    }
    error = null;
    _changed();
  }

  Future<void> handleCallback(Uri uri) async {
    if (uri.scheme != 'krvr' || uri.host != 'oauth' || uri.path != '/strava') {
      return;
    }
    final state = uri.queryParameters['state'];
    if (tokens != null ||
        state == null ||
        state != _prefs?.getString(_stateKey) ||
        _authorizing) {
      return;
    }
    _authorizing = true;
    error = null;
    _changed();
    var connected = false;
    StravaTokens? completedConnection;
    void reportError(Object failure) {
      if (connected && !identical(tokens, completedConnection)) {
        debugPrint('Strava authorization cleanup failed: $failure');
        return;
      }
      _setError(
        connected
            ? 'Connected, but Strava authorization cleanup failed: $failure'
            : 'Strava authorization failed: $failure',
      );
    }

    try {
      _ensureAccount();
      final result = await _call('stravaFinish', {'state': state});
      _ensureAccount();
      final received = StravaTokens.fromJson(_responseMap(result));
      await _saveTokens(received);
      tokens = received;
      _changed();
      if (!await _prefs!.remove(_stateKey)) {
        throw StateError('Could not clear authorization state.');
      }
      _authorizing = false;
      connected = true;
      completedConnection = received;
      _changed();
      await _call('stravaAcknowledge', {'state': state});
      unawaited(processQueue());
    } on StateError catch (e) {
      reportError(e);
    } on Exception catch (e) {
      reportError(e);
    } finally {
      if (!connected) {
        _authorizing = false;
        _changed();
      }
    }
  }

  Future<void> disconnect() async {
    _ensureAccount();
    if (_processing || _disconnecting || _importing) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    _disconnecting = true;
    error = null;
    _changed();
    try {
      final pendingRefresh = _refreshFuture;
      if (pendingRefresh != null) await pendingRefresh;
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
      _changed();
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
    final pendingRefresh = _refreshFuture;
    if (pendingRefresh != null) return pendingRefresh;
    if (current.expiresAt >
        DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300) {
      return Future.value(current.accessToken);
    }
    return _refreshFuture ??= _refresh(current)
        .whenComplete(() => _refreshFuture = null);
  }

  Future<void> refreshConnection() async {
    _ensureAccount();
    final current = tokens;
    if (current == null) throw StateError('Strava is not connected.');
    if (_processing) {
      throw StateError('Wait for the current Strava upload to finish.');
    }
    if (isBusy) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    _manualRefresh = true;
    error = null;
    _changed();
    try {
      await (_refreshFuture ??= _refresh(current)
          .whenComplete(() => _refreshFuture = null));
    } finally {
      _manualRefresh = false;
      _changed();
    }
  }

  Future<String> _refresh(StravaTokens current) async {
    final request = refreshRequest;
    final Map<String, dynamic> response;
    if (request != null) {
      response = await request(current.refreshToken);
    } else {
      final result = await _call('stravaRefresh', {
        'refreshToken': current.refreshToken,
      });
      response = _responseMap(result);
    }
    _ensureAccount();
    final next = StravaTokens.fromJson(response, previous: current);
    await _saveTokens(next);
    tokens = next;
    _changed();
    return next.accessToken;
  }

  void loadImportedActivities() {
    _ensureAccount();
    final athleteId = tokens?.athleteId;
    final prefs = _prefs;
    if (athleteId == null) throw StateError('Connect Strava first.');
    if (prefs == null) throw StateError('Strava is not initialized.');
    if (_importsAthleteId == athleteId) return;
    final raw = prefs.getString(_importsKey);
    final List<StravaActivity> activities;
    int? timestamp;
    if (raw == null) {
      activities = [];
    } else {
      final data = _responseMap(jsonDecode(raw));
      if (data['athleteId'] != athleteId) {
        activities = [];
      } else {
        final items = data['activities'];
        final cursor = data['lastSync'];
        if (items is! List ||
            (cursor != null && (cursor is! int || cursor < 0))) {
          throw const FormatException('Invalid saved Strava activity data.');
        }
        activities = [
          for (final item in items) StravaActivity.fromJson(_responseMap(item)),
        ];
        timestamp = cursor as int?;
      }
    }
    _importedActivities = activities;
    _lastImportTimestamp = timestamp;
    _importsAthleteId = athleteId;
    _importStarted = false;
    _hasMoreImports = false;
    importError = null;
  }

  Future<void> syncActivities({bool full = false}) async {
    loadImportedActivities();
    if (isBusy || _processing) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    _importPage = 1;
    _importAfter = full || _lastImportTimestamp == null
        ? null
        : math.max(0, _lastImportTimestamp! - 1);
    _importBefore = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000 + 1;
    _importNewest = _lastImportTimestamp;
    _importStarted = true;
    _hasMoreImports = true;
    await loadMoreActivities();
  }

  Future<void> loadMoreActivities() async {
    _ensureAccount();
    if (!_importStarted || !_hasMoreImports) {
      throw StateError('Start a Strava activity import first.');
    }
    if (isBusy || _processing) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    const perPage = 30;
    _importing = true;
    importError = null;
    _changed();
    try {
      final access = await accessToken();
      final current = tokens;
      final prefs = _prefs;
      if (current == null || prefs == null) {
        throw StateError('Connect Strava first.');
      }
      final result = _responseMap(
        await _call('stravaActivities', {
          'accessToken': access,
          'refreshToken': current.refreshToken,
          'page': _importPage,
          'perPage': perPage,
          if (_importAfter != null) 'after': _importAfter,
          if (_importBefore != null) 'before': _importBefore,
        }),
      );
      _ensureAccount();
      final refreshed = result['tokens'];
      if (refreshed != null) {
        final updated = StravaTokens.fromJson(
          _responseMap(refreshed),
          previous: current,
        );
        await _saveTokens(updated);
        tokens = updated;
      }
      final status = result['status'];
      if (status == 'rate_limited') {
        final retry = result['retryAfter'];
        throw StateError(
          retry is int && retry > 0
              ? 'Strava rate limit reached. Retry after $retry seconds.'
              : 'Strava rate limit reached. Please try again later.',
        );
      }
      if (status == 'unauthorized') {
        throw StateError(
          'Strava access was denied. Disconnect and reconnect to grant activity access.',
        );
      }
      if (status != 'ok') {
        throw StateError(
          'Strava activities could not be loaded. Please retry.',
        );
      }
      final items = result['activities'];
      if (items is! List || items.length > perPage) {
        throw const FormatException('Invalid Strava activity response.');
      }
      final byId = {
        for (final activity in _importedActivities) activity.id: activity,
      };
      var newest = _importNewest;
      for (final item in items) {
        final activity = StravaActivity.fromJson(_responseMap(item));
        byId[activity.id] = activity;
        final timestamp = activity.startTime.millisecondsSinceEpoch ~/ 1000;
        if (newest == null || timestamp > newest) newest = timestamp;
      }
      final merged = byId.values.toList()
        ..sort((a, b) => b.startTime.compareTo(a.startTime));
      final hasMore = items.length == perPage;
      final lastSync = hasMore ? _lastImportTimestamp : newest;
      if (!await prefs.setString(
        _importsKey,
        jsonEncode({
          'athleteId': current.athleteId,
          'activities': merged.map((activity) => activity.toJson()).toList(),
          'lastSync': lastSync,
        }),
      )) {
        throw StateError('Could not save imported Strava activities.');
      }
      _importedActivities = merged;
      _importNewest = newest;
      _lastImportTimestamp = lastSync;
      _hasMoreImports = hasMore;
      _importPage++;
    } on FirebaseFunctionsException catch (error) {
      importError = error.code == 'resource-exhausted'
          ? 'Strava rate limit reached. Please try again later.'
          : 'Strava activities could not be loaded: ${error.message ?? error.code}';
      debugPrint(importError);
      rethrow;
    } on StateError catch (error) {
      importError = error.message;
      debugPrint('Strava import failed: $error');
      rethrow;
    } on Exception catch (error) {
      importError = 'Strava activities could not be loaded: $error';
      debugPrint('Strava import failed: $error');
      rethrow;
    } finally {
      _importing = false;
      _changed();
      unawaited(processQueue());
    }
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
    if (_processing || _importing) {
      throw StateError('Wait for the current Strava action to finish.');
    }
    if (tokens != null) await disconnect();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await _secure.delete(key: _tokenKey);
    await _queueWrites;
    for (final key in [_queueKey, _autoKey, _stateKey, _importsKey]) {
      await prefs.remove(key);
    }
    uploads.clear();
    _importedActivities = [];
    _importsAthleteId = null;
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
        _importing ||
        _disconnecting ||
        _disposed ||
        tokens == null ||
        _prefs == null) {
      return;
    }
    _processing = true;
    _changed();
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
      _changed();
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
        final readToken = await accessToken();
        final response = await _http
            .get(
              Uri.https('www.strava.com', '/api/v3/uploads/${item.uploadId}'),
              headers: {'Authorization': 'Bearer $readToken'},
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
