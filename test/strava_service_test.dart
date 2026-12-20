import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_ski/strava_models.dart';
import 'package:flutter_application_ski/strava_service.dart';

StravaTokens token({required int expiresAt}) => StravaTokens(
  accessToken: 'access',
  refreshToken: 'refresh-old',
  expiresAt: expiresAt,
  athleteId: '42',
  athleteName: 'Skier',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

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
