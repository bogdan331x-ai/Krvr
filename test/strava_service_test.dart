import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_ski/strava_models.dart';
import 'package:flutter_application_ski/strava_service.dart';
import 'package:flutter_application_ski/screens/strava_activities_screen.dart';
import 'package:flutter_application_ski/widgets/strava_account_card.dart';

StravaTokens token({required int expiresAt}) => StravaTokens(
  accessToken: 'access',
  refreshToken: 'refresh-old',
  expiresAt: expiresAt,
  athleteId: '42',
  athleteName: 'Skier',
);

Map<String, dynamic> activity(
  int id,
  DateTime date, {
  String sport = 'AlpineSki',
}) => {
  'id': id,
  'name': 'Activity $id',
  'sport_type': sport,
  'start_date': date.toUtc().toIso8601String(),
  'distance': 5000,
  'moving_time': 600,
  'elapsed_time': 700,
  'total_elevation_gain': 120,
  'average_speed': 5,
  'max_speed': 10,
};

class _Auth implements FirebaseAuth {
  _Auth(this.user);

  User? user;

  @override
  User? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User implements User {
  _User(this.uid, this.readToken);

  @override
  final String uid;
  final Future<String?> Function(bool forceRefresh) readToken;

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) =>
      readToken(forceRefresh);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('asks the user to sign in before starting Strava', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    var callableInvoked = false;
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      auth: _Auth(null),
      callableRequest: (_, _) async {
        callableInvoked = true;
        return null;
      },
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StravaAccountCard(service: service)),
      ),
    );
    await tester.tap(find.text('Connect Strava'));
    await tester.pump();
    expect(find.textContaining('Please sign in to Krvr'), findsOneWidget);
    expect(callableInvoked, isFalse);
  });

  test(
    'refreshes Firebase authentication before calling stravaStart',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final operations = <String>[];
      final auth = _Auth(
        _User('user', (forceRefresh) async {
          expect(forceRefresh, isTrue);
          operations.add('token');
          return 'test-id-token';
        }),
      );
      final service = StravaService.test(
        'user',
        client: MockClient((_) async => http.Response('', 500)),
        preferences: prefs,
        initialTokens: null,
        auth: auth,
        callableRequest: (name, _) async {
          operations.add(name);
          return {
            'state': 'state-1',
            'url': 'https://www.strava.com/oauth/authorize',
          };
        },
        launchAuthorization: (_) async => true,
        saveTokens: (_) async {},
      );
      addTearDown(service.dispose);
      await service.connect();
      expect(operations, ['token', 'stravaStart']);
    },
  );

  test(
    'does not call Strava if the account changes during token refresh',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final tokenResult = Completer<String?>();
      final auth = _Auth(_User('user', (_) => tokenResult.future));
      var callableInvoked = false;
      final service = StravaService.test(
        'user',
        client: MockClient((_) async => http.Response('', 500)),
        preferences: prefs,
        initialTokens: null,
        auth: auth,
        callableRequest: (_, _) async {
          callableInvoked = true;
          return null;
        },
        saveTokens: (_) async {},
      );
      addTearDown(service.dispose);
      final connecting = service.connect();
      auth.user = _User('other-user', (_) async => 'test-id-token');
      tokenResult.complete('test-id-token');
      await expectLater(connecting, throwsA(isA<StateError>()));
      expect(callableInvoked, isFalse);
    },
  );

  test('does not call Strava without a Firebase ID token', () async {
    final prefs = await SharedPreferences.getInstance();
    var callableInvoked = false;
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      auth: _Auth(_User('user', (_) async => null)),
      callableRequest: (_, _) async {
        callableInvoked = true;
        return null;
      },
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await expectLater(
      service.connect(),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('sign in again'),
        ),
      ),
    );
    expect(callableInvoked, isFalse);
  });

  test(
    'reports rejected callable authentication with sign-in guidance',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final service = StravaService.test(
        'user',
        client: MockClient((_) async => http.Response('', 500)),
        preferences: prefs,
        initialTokens: null,
        auth: _Auth(_User('user', (_) async => 'test-id-token')),
        callableRequest: (_, _) async => throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Sign in first.',
        ),
        saveTokens: (_) async {},
      );
      addTearDown(service.dispose);
      await expectLater(
        service.connect(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('sign in again'),
          ),
        ),
      );
      expect(service.awaitingAuthorization, isFalse);
    },
  );

  testWidgets('connects through the callback and shows the athlete', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final start = Completer<Object?>();
    final operations = <String>[];
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (name, data) async {
        operations.add(name);
        if (name == 'stravaStart') return start.future;
        expect(data, {'state': 'state-1'});
        if (name == 'stravaFinish') {
          return {
            'access_token': 'access-new',
            'refresh_token': 'refresh-new',
            'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
            'athlete': {'id': 42, 'firstname': 'Skier'},
          };
        }
        expect(name, 'stravaAcknowledge');
        expect(operations, ['stravaStart', 'stravaFinish', 'save', name]);
        return null;
      },
      launchAuthorization: (url) async {
        expect(url.host, 'www.strava.com');
        return true;
      },
      saveTokens: (_) async => operations.add('save'),
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StravaAccountCard(service: service)),
      ),
    );
    expect(find.text('Not connected'), findsOneWidget);
    await tester.tap(find.text('Connect Strava'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<TextButton>(find.byType(TextButton).first).onPressed,
      isNull,
    );
    start.complete({
      'state': 'state-1',
      'url': 'https://www.strava.com/oauth/authorize',
    });
    await tester.pumpAndSettle();
    expect(find.text('Cancel authorization'), findsOneWidget);

    await service.handleCallback(Uri.parse('krvr://oauth/strava?state=wrong'));
    expect(operations, ['stravaStart']);
    await service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-1'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Skier · 42'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(prefs.getString('strava_state_user'), isNull);
  });

  testWidgets('a failed acknowledgment does not leave authorization pending', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final ackStarted = Completer<void>();
    final acknowledgment = Completer<Object?>();
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (name, _) async {
        if (name == 'stravaStart') {
          return {
            'state': 'state-1',
            'url': 'https://www.strava.com/oauth/authorize',
          };
        }
        if (name == 'stravaFinish') {
          return {
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_at': 2000000000,
            'athlete': {'id': 42, 'firstname': 'Skier'},
          };
        }
        ackStarted.complete();
        return acknowledgment.future;
      },
      launchAuthorization: (_) async => true,
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await service.connect();
    final callback = service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-1'),
    );
    await ackStarted.future;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StravaAccountCard(service: service)),
      ),
    );
    expect(service.tokens, isNotNull);
    expect(service.awaitingAuthorization, isFalse);
    expect(prefs.getString('strava_state_user'), isNull);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Refresh'))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Disconnect'))
          .onPressed,
      isNotNull,
    );
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
      isNotNull,
    );
    acknowledgment.completeError(
      FirebaseFunctionsException(code: 'unavailable', message: 'Try again.'),
    );
    await callback;
    expect(service.error, contains('Try again'));
  });

  test('an old acknowledgment cannot clear a newer authorization', () async {
    final prefs = await SharedPreferences.getInstance();
    final firstAck = Completer<Object?>();
    final firstAckStarted = Completer<void>();
    final secondFinish = Completer<Object?>();
    final secondFinishStarted = Completer<void>();
    var starts = 0;
    Map<String, dynamic> connectedTokens() => {
      'access_token': 'access',
      'refresh_token': 'refresh',
      'expires_at': 2000000000,
      'athlete': {'id': 42, 'firstname': 'Skier'},
    };

    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (name, data) async {
        if (name == 'stravaStart') {
          starts++;
          return {
            'state': 'state-$starts',
            'url': 'https://www.strava.com/oauth/authorize',
          };
        }
        if (name == 'stravaFinish') {
          if (data!['state'] == 'state-1') return connectedTokens();
          secondFinishStarted.complete();
          return secondFinish.future;
        }
        if (data!['state'] == 'state-1') {
          firstAckStarted.complete();
          return firstAck.future;
        }
        return null;
      },
      launchAuthorization: (_) async => true,
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await service.connect();
    final first = service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-1'),
    );
    await firstAckStarted.future;
    service.tokens = null;
    await service.connect();
    final second = service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-2'),
    );
    await secondFinishStarted.future;
    firstAck.complete(null);
    await first;
    expect(service.isBusy, isTrue);
    secondFinish.complete(connectedTokens());
    await second;
    expect(service.isBusy, isFalse);
    expect(service.tokens, isNotNull);
  });

  test('imports pages, deduplicates IDs, persists and advances the incremental cursor', () async {
    final prefs = await SharedPreferences.getInstance();
    final base = DateTime.utc(2026, 1, 1);
    final requests = <Map<String, dynamic>>[];
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: token(expiresAt: 2000000000),
      callableRequest: (name, data) async {
        expect(name, 'stravaActivities');
        requests.add(Map<String, dynamic>.from(data!));
        if (requests.length == 1) {
          return {
            'status': 'ok',
            'activities': [
              for (var i = 1; i <= 30; i++)
                activity(i, base.add(Duration(minutes: i))),
            ],
          };
        }
        if (requests.length == 2) {
          return {
            'status': 'ok',
            'activities': [
              activity(30, base.add(const Duration(minutes: 30))),
              activity(
                31,
                base.subtract(const Duration(minutes: 1)),
                sport: 'Run',
              ),
            ],
          };
        }
        return {
          'status': 'ok',
          'activities': [
            activity(30, base.add(const Duration(minutes: 30))),
            activity(32, base.add(const Duration(minutes: 31))),
          ],
        };
      },
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await service.syncActivities();
    expect(service.hasMoreImports, isTrue);
    expect(service.importedActivities, hasLength(30));
    final partial = jsonDecode(prefs.getString('strava_imports_user')!) as Map;
    expect(partial['lastSync'], isNull);
    await service.loadMoreActivities();
    expect(service.hasMoreImports, isFalse);
    expect(service.importedActivities, hasLength(31));
    expect(requests[0]['page'], 1);
    expect(requests[0]['perPage'], 30);
    expect(requests[1]['page'], 2);
    expect(requests[1]['before'], requests[0]['before']);
    expect(requests[0].containsKey('after'), isFalse);
    await service.syncActivities();
    expect(requests[2]['page'], 1);
    expect(
      requests[2]['after'],
      base.add(const Duration(minutes: 30)).millisecondsSinceEpoch ~/ 1000 - 1,
    );
    expect(service.importedActivities, hasLength(32));
    expect(service.importedActivities.first.distanceKm, 5);
    expect(service.importedActivities.first.averageSpeedKmh, 18);
    expect(service.importedActivities.first.maxSpeedKmh, 36);
    final stored = jsonDecode(prefs.getString('strava_imports_user')!) as Map;
    expect(
      (stored['activities'] as List).first,
      containsPair('strava_activity_id', '32'),
    );
    expect(
      service.importedActivities.where((item) => item.isSnowSport),
      hasLength(31),
    );

    final reloaded = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: token(expiresAt: 2000000000),
      saveTokens: (_) async {},
    );
    addTearDown(reloaded.dispose);
    reloaded.loadImportedActivities();
    expect(reloaded.importedActivities, hasLength(32));
  });

  test(
    'persists rotated tokens even when activity import is rate limited',
    () async {
      final prefs = await SharedPreferences.getInstance();
      StravaTokens? saved;
      final service = StravaService.test(
        'user',
        client: MockClient((_) async => http.Response('', 500)),
        preferences: prefs,
        initialTokens: token(expiresAt: 2000000000),
        callableRequest: (_, _) async => {
          'status': 'rate_limited',
          'retryAfter': 120,
          'tokens': {
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'expires_at': 2000000000,
          },
        },
        saveTokens: (next) async => saved = next,
      );
      addTearDown(service.dispose);
      await expectLater(service.syncActivities(), throwsStateError);
      expect(saved?.refreshToken, 'new-refresh');
      expect(service.tokens?.refreshToken, 'new-refresh');
      expect(service.importError, contains('120 seconds'));
      expect(service.hasMoreImports, isTrue);
    },
  );

  testWidgets('import screen filters snow sports and can show other sports', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: token(expiresAt: 2000000000),
      callableRequest: (_, _) async => {
        'status': 'ok',
        'activities': [
          activity(1, DateTime.utc(2026, 1, 1)),
          activity(2, DateTime.utc(2026, 1, 2), sport: 'Run'),
        ],
      },
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(home: StravaActivitiesScreen(service: service)),
    );
    await tester.tap(find.text('Import activities'));
    await tester.pumpAndSettle();
    expect(find.text('Activity 1'), findsOneWidget);
    expect(find.text('Activity 2'), findsNothing);
    await tester.tap(find.text('Show all sports'));
    await tester.pumpAndSettle();
    expect(find.text('Activity 2'), findsOneWidget);
  });

  test('cancelling authorization ignores a later callback', () async {
    final prefs = await SharedPreferences.getInstance();
    final calls = <String>[];
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (name, _) async {
        calls.add(name);
        return {
          'state': 'state-1',
          'url': 'https://www.strava.com/oauth/authorize',
        };
      },
      launchAuthorization: (_) async => true,
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await service.connect();
    expect(service.awaitingAuthorization, isTrue);
    await service.cancelAuthorization();
    await service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-1'),
    );
    expect(service.awaitingAuthorization, isFalse);
    expect(service.tokens, isNull);
    expect(calls, ['stravaStart']);
  });

  test('authorization errors are visible and can be cancelled', () async {
    final prefs = await SharedPreferences.getInstance();
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (name, _) async {
        if (name == 'stravaStart') {
          return {
            'state': 'state-1',
            'url': 'https://www.strava.com/oauth/authorize',
          };
        }
        throw FirebaseFunctionsException(
          code: 'failed-precondition',
          message: 'Strava authorization was denied.',
        );
      },
      launchAuthorization: (_) async => true,
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await service.connect();
    await service.handleCallback(
      Uri.parse('krvr://oauth/strava?state=state-1'),
    );
    expect(service.error, contains('authorization was denied'));
    expect(service.tokens, isNull);
    await service.cancelAuthorization();
    expect(service.error, isNull);
  });

  test('a failed authorization launch clears the pending state', () async {
    final prefs = await SharedPreferences.getInstance();
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: null,
      callableRequest: (_, _) async => {
        'state': 'state-1',
        'url': 'https://www.strava.com/oauth/authorize',
      },
      launchAuthorization: (_) async => throw StateError('Browser unavailable'),
      saveTokens: (_) async {},
    );
    addTearDown(service.dispose);
    await expectLater(service.connect(), throwsStateError);
    expect(service.awaitingAuthorization, isFalse);
    expect(service.isBusy, isFalse);
  });

  test(
    'refreshes through the callable before an upload and its status read',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final completed = Completer<void>();
      final methods = <String>[];
      var refreshCalls = 0;
      final service = StravaService.test(
        'user',
        client: MockClient((request) async {
          methods.add(request.method);
          expect(request.headers['authorization'], 'Bearer access-new');
          return request.method == 'POST'
              ? http.Response(jsonEncode({'id': 567}), 201)
              : http.Response(jsonEncode({'activity_id': 890}), 200);
        }),
        preferences: prefs,
        initialTokens: token(expiresAt: 0),
        networkAvailable: () async => true,
        callableRequest: (name, data) async {
          expect(name, 'stravaRefresh');
          expect(data, {'refreshToken': 'refresh-old'});
          refreshCalls++;
          return {
            'access_token': 'access-new',
            'refresh_token': 'refresh-new',
            'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
          };
        },
        saveTokens: (_) async {},
      );
      addTearDown(service.dispose);
      service.addListener(() {
        if (service.uploads.isNotEmpty &&
            service.uploads.single.status == StravaUploadStatus.uploaded &&
            !completed.isCompleted) {
          completed.complete();
        }
      });
      await service.enqueue(sessionId: '123', name: 'Ski', gpx: '<gpx/>');
      await completed.future.timeout(const Duration(seconds: 5));
      expect(refreshCalls, 1);
      expect(methods, ['POST', 'GET']);
    },
  );

  test(
    'manual refresh shares its request with concurrent token reads',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final refresh = Completer<Map<String, dynamic>>();
      var calls = 0;
      final service = StravaService.test(
        'user',
        client: MockClient((_) async => http.Response('', 500)),
        preferences: prefs,
        initialTokens: token(
          expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        ),
        refreshRequest: (_) {
          calls++;
          return refresh.future;
        },
        saveTokens: (_) async {},
      );
      addTearDown(service.dispose);
      final manualRefresh = service.refreshConnection();
      final read = service.accessToken();
      expect(service.isBusy, isTrue);
      refresh.complete({
        'access_token': 'access-new',
        'refresh_token': 'refresh-new',
        'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      });
      await manualRefresh;
      expect(await read, 'access-new');
      expect(calls, 1);
      expect(service.isBusy, isFalse);
    },
  );

  test('refresh rotates and persists the new refresh token once', () async {
    final prefs = await SharedPreferences.getInstance();
    var refreshCalls = 0;
    StravaTokens? saved;
    final service = StravaService.test(
      'user',
      client: MockClient((_) async => http.Response('', 500)),
      preferences: prefs,
      initialTokens: token(expiresAt: 0),
      refreshRequest: (oldToken) async {
        expect(oldToken, 'refresh-old');
        refreshCalls++;
        return {
          'access_token': 'access-new',
          'refresh_token': 'refresh-new',
          'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        };
      },
      saveTokens: (next) async => saved = next,
    );
    expect(await Future.wait([service.accessToken(), service.accessToken()]), [
      'access-new',
      'access-new',
    ]);
    expect(refreshCalls, 1);
    expect(saved?.refreshToken, 'refresh-new');
    expect(service.tokens?.refreshToken, 'refresh-new');
    service.dispose();
  });

  test('interrupted uploads are recovered without blindly sending again', () {
    final item = StravaUpload(
      externalId: 'id',
      name: 'Ski',
      gpx: '',
      athleteId: '42',
      status: StravaUploadStatus.uploading,
    );
    item.recoverAfterRestart();
    expect(item.status, StravaUploadStatus.failed);
    expect(item.error, stravaUploadOutcomeUnknown);
    item.status = StravaUploadStatus.uploading;
    item.uploadId = '123';
    item.recoverAfterRestart();
    expect(item.status, StravaUploadStatus.pending);
  });

  test(
    'queue deduplicates sessions and persists successful upload status',
    () async {
      final prefs = await SharedPreferences.getInstance();
      var posts = 0;
      final completed = Completer<void>();
      final service = StravaService.test(
        'user',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            posts++;
            expect(request.body, contains('krvr-user-123'));
            return http.Response(jsonEncode({'id': 567}), 201);
          }
          return http.Response(jsonEncode({'activity_id': 890}), 200);
        }),
        preferences: prefs,
        initialTokens: token(
          expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        ),
        networkAvailable: () async => true,
        refreshRequest: (_) async => throw StateError('Unexpected refresh'),
        saveTokens: (_) async {},
      );
      service.addListener(() {
        if (service.uploads.isNotEmpty &&
            service.uploads.single.status == StravaUploadStatus.uploaded &&
            !completed.isCompleted) {
          completed.complete();
        }
      });
      await service.enqueue(sessionId: '123', name: 'Ski', gpx: '<gpx/>');
      await service.enqueue(sessionId: '123', name: 'Ski', gpx: '<gpx/>');
      await completed.future.timeout(const Duration(seconds: 5));
      expect(posts, 1);
      expect(service.uploads.single.activityId, '890');
      final stored = jsonDecode(prefs.getString('strava_queue_user')!) as List;
      expect(stored.single['status'], 'uploaded');
      expect(stored.single['uploadId'], '567');
      service.dispose();
    },
  );

  test(
    'temporary upload failure stays queued and manual retry succeeds',
    () async {
      final prefs = await SharedPreferences.getInstance();
      var posts = 0;
      final pending = Completer<void>();
      final completed = Completer<void>();
      final service = StravaService.test(
        'user',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            posts++;
            return posts == 1
                ? http.Response('unavailable', 503)
                : http.Response(jsonEncode({'id': 567}), 201);
          }
          return http.Response(jsonEncode({'activity_id': 890}), 200);
        }),
        preferences: prefs,
        initialTokens: token(
          expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        ),
        networkAvailable: () async => true,
        refreshRequest: (_) async => throw StateError('Unexpected refresh'),
        saveTokens: (_) async {},
      );
      service.addListener(() {
        if (service.uploads.isEmpty) return;
        final item = service.uploads.single;
        if (item.status == StravaUploadStatus.pending &&
            item.error != null &&
            !pending.isCompleted) {
          pending.complete();
        }
        if (item.status == StravaUploadStatus.uploaded &&
            !completed.isCompleted) {
          completed.complete();
        }
      });
      await service.enqueue(sessionId: '123', name: 'Ski', gpx: '<gpx/>');
      await pending.future.timeout(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      await service.retry('123');
      await completed.future.timeout(const Duration(seconds: 5));
      expect(posts, 2);
      service.dispose();
    },
  );

  test('a lost upload response requires confirmation instead of automatic resubmission', () async {
    final prefs = await SharedPreferences.getInstance();
    var posts = 0;
    final failed = Completer<void>();
    final service = StravaService.test(
      'user',
      client: MockClient((request) async {
        posts++;
        throw http.ClientException('connection lost');
      }),
      preferences: prefs,
      initialTokens: token(
        expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      ),
      networkAvailable: () async => true,
      refreshRequest: (_) async => throw StateError('Unexpected refresh'),
      saveTokens: (_) async {},
    );
    service.addListener(() {
      if (service.uploads.isNotEmpty &&
          service.uploads.single.status == StravaUploadStatus.failed &&
          !failed.isCompleted) {
        failed.complete();
      }
    });
    await service.enqueue(sessionId: '123', name: 'Ski', gpx: '<gpx/>');
    await failed.future.timeout(const Duration(seconds: 5));
    expect(
      service.uploads.single.error,
      contains('Check Strava before retrying'),
    );
    await service.processQueue();
    expect(posts, 1);
    service.dispose();
  });
}
