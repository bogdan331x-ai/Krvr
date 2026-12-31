import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_ski/services/session_recording_service.dart';
import 'package:flutter_application_ski/services/session_estimates.dart';
import 'package:flutter_application_ski/services/gps_fix_filter.dart';
import 'package:flutter_application_ski/services/ski_account_storage.dart';
import 'package:flutter_application_ski/services/weather_service.dart';
import 'package:flutter_application_ski/services/session_clock.dart';
import 'package:flutter_application_ski/models/history_models.dart';
import 'package:flutter_application_ski/services/gpx_exporter.dart';
import 'package:flutter_application_ski/services/ski_activity_analyzer.dart';
import 'package:flutter_application_ski/screens/history_screen.dart'
    show encodeHistoryPoints, decodeHistoryPoints;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('top speed celebration requires both strict thresholds', () {
    bool qualifies(double speed, double previous) => isNewTopSpeedRecord(
      sessionMaxSpeedKmh: speed,
      previousPersonalRecordSpeedKmh: previous,
    );

    expect(qualifies(49, 40), isFalse);
    expect(qualifies(50, 40), isFalse);
    expect(qualifies(50.01, 40), isTrue);
    expect(qualifies(60, 60), isFalse);
    expect(qualifies(60, 65), isFalse);
    expect(qualifies(64.2, 60), isTrue);
    expect(qualifies(double.nan, 60), isFalse);
    expect(qualifies(64, double.infinity), isFalse);
  });

  test('previous speed excludes the current and later sessions during load', () {
    final time = DateTime.utc(2026, 1, 2);
    final sessions = [
      (completedAt: time.subtract(const Duration(days: 1)), maxSpeedKmh: 55.0),
      (completedAt: time, maxSpeedKmh: 75.0),
      (completedAt: time.add(const Duration(days: 1)), maxSpeedKmh: 90.0),
    ];

    expect(
      previousMaxSpeedForSession(
        loadedRecordSpeedKmh: 60,
        completedAt: time,
        sessions: sessions,
      ),
      60,
    );
    expect(
      previousMaxSpeedForSession(
        loadedRecordSpeedKmh: 40,
        completedAt: time,
        sessions: sessions,
      ),
      55,
    );
  });

  test('recording changes the stream profile even in a high accuracy zone', () {
    final idle = locationStreamProfile(
      recording: false,
      highAccuracyWhenIdle: true,
    );
    final recording = locationStreamProfile(
      recording: true,
      highAccuracyWhenIdle: true,
    );
    expect(idle.highAccuracy, isTrue);
    expect(recording.highAccuracy, isTrue);
    expect(recording, isNot(idle));
    expect(recording.recording, isTrue);
    expect(
      locationStreamProfile(recording: false, highAccuracyWhenIdle: true),
      idle,
    );
  });

  test('recording samples densely, relaxes when paused, and never at zero', () {
    ({Duration interval, int distanceFilter}) sampling({
      required bool recording,
      bool paused = false,
    }) => locationSampling(
      locationStreamProfile(
        recording: recording,
        paused: paused,
        highAccuracyWhenIdle: false,
      ),
    );
    final active = sampling(recording: true);
    final paused = sampling(recording: true, paused: true);
    expect(active.distanceFilter, greaterThan(0));
    expect(paused.interval, greaterThan(active.interval));
    expect(paused.distanceFilter, greaterThan(active.distanceFilter));
  });

  test('a silent stop does not split the track, a jump after silence does', () {
    final start = DateTime.utc(2026);
    HistoryPoint point(int second, double meters) => HistoryPoint(
      position: LatLng(46 + meters / 111000, 10),
      time: start.add(Duration(seconds: second)),
      altitude: 1000,
      speed: 5,
    );
    final points = [point(0, 0), point(1, 3), point(300, 8), point(360, 500)];
    expect(splitHistoryTrack(points).map((segment) => segment.length), [3, 1]);
    // The five-minute stop is not counted as moving time.
    expect(SessionEstimates.fromPoints(points).movingSeconds, 1);
  });

  test('session clock follows wall time while the processor sleeps', () {
    var now = DateTime.utc(2026);
    final clock = SessionClock(now: () => now)..start();
    now = now.add(const Duration(minutes: 10));
    clock.stop();
    now = now.add(const Duration(minutes: 5));
    expect(clock.elapsed, const Duration(minutes: 10));
    clock.start();
    now = now.add(const Duration(minutes: 1));
    expect(clock.elapsed, const Duration(minutes: 11));
  });

  test('location stream retries back off and are capped at one minute', () {
    expect(locationRetryDelay(0), const Duration(seconds: 5));
    expect(locationRetryDelay(1), const Duration(seconds: 10));
    expect(locationRetryDelay(3), const Duration(seconds: 40));
    expect(locationRetryDelay(4), const Duration(minutes: 1));
  });

  test('GPS fixes reject noise, implausible speed, and poor accuracy', () {
    final time = DateTime.utc(2026, 1, 1);
    const origin = LatLng(46, 10);
    GpsFixAssessment assess({
      required double offsetMeters,
      required int seconds,
      double accuracy = 5,
    }) => assessGpsFix(
      point: LatLng(46 + offsetMeters / 111000, 10),
      timestamp: time.add(Duration(seconds: seconds)),
      accuracyMeters: accuracy,
      previousPoint: origin,
      previousTimestamp: time,
      previousFixTimestamp: time,
      previousAnchorAccuracyMeters: 5,
    );

    expect(assess(offsetMeters: 3, seconds: 1).isStationary, isTrue);
    expect(assess(offsetMeters: 100, seconds: 1).accepted, isFalse);
    expect(
      assess(offsetMeters: 10, seconds: 1, accuracy: 26).accepted,
      isFalse,
    );
    final gap = assess(offsetMeters: 800, seconds: 21);
    expect(gap.accepted, isTrue);
    expect(gap.startsNewSegment, isTrue);
    expect(gap.movementMeters, 0);
    expect(assess(offsetMeters: 3000, seconds: 21).accepted, isFalse);
    expect(assess(offsetMeters: 33, seconds: 1).accepted, isTrue);
    expect(assess(offsetMeters: 55, seconds: 1).accepted, isTrue);
    expect(assess(offsetMeters: 10, seconds: 0).accepted, isFalse);
    final moving = assess(offsetMeters: 15, seconds: 2);
    expect(moving.accepted, isTrue);
    expect(moving.isStationary, isFalse);
    expect(moving.speedKmh, inInclusiveRange(20, 35));
  });

  test('a run sampled every second counts once, even with a short stop', () {
    final start = DateTime.utc(2026);
    final estimates = SessionEstimates.fromPoints([
      for (var second = 0; second <= 30; second++)
        HistoryPoint(
          position: const LatLng(46, 10),
          time: start.add(Duration(seconds: second)),
          // 2 m per second down, with metre-level jitter and a pause halfway.
          altitude: 1000 - 2.0 * second + (second.isEven ? 1 : -1),
          speed: second == 15 ? 0 : 20,
        ),
    ]);
    expect(estimates.runs, 1);
  });

  test('GPS spikes are rejected and drift does not count as movement', () {
    final time = DateTime.utc(2026);
    GpsFixAssessment assess(
      double offsetMeters, {
      double doppler = 0,
      double speedAccuracy = 0,
      double? previousSpeed,
      int seconds = 1,
    }) => assessGpsFix(
      point: LatLng(46 + offsetMeters / 111000, 10),
      timestamp: time.add(Duration(seconds: seconds)),
      accuracyMeters: 5,
      previousPoint: const LatLng(46, 10),
      previousTimestamp: time,
      previousFixTimestamp: time,
      previousAnchorAccuracyMeters: 5,
      dopplerSpeedMps: doppler,
      speedAccuracyMps: speedAccuracy,
      previousSpeedKmh: previousSpeed,
    );

    // A 24 m jump in one second while walking is 87 km/h.
    expect(assess(24, previousSpeed: 5).accepted, isFalse);
    expect(assess(24, doppler: 1.4, speedAccuracy: 0.5).accepted, isFalse);
    // The same jump is real if the receiver measured that speed too.
    final fast = assess(24, doppler: 24, speedAccuracy: 0.5, previousSpeed: 5);
    expect(fast.accepted, isTrue);
    expect(fast.speedKmh, closeTo(86.4, 0.1));
    expect(assess(8, doppler: 0.2, speedAccuracy: 0.5).isStationary, isTrue);
    expect(assess(24, previousSpeed: 5, seconds: 4).accepted, isTrue);
  });

  test('top speed needs two consecutive samples of the same segment', () {
    final start = DateTime.utc(2026);
    HistoryPoint point(int second, double speed, {bool breaks = false}) =>
        HistoryPoint(
          position: const LatLng(46, 10),
          time: start.add(Duration(seconds: second)),
          speed: speed,
          startsNewSegment: breaks,
        );
    expect(
      confirmedMaxSpeedKmh([
        point(0, 10),
        point(1, 88),
        point(2, 12),
        point(3, 30),
        point(4, 34),
        point(30, 90),
        point(31, 90, breaks: true),
      ]),
      30,
    );
  });

  test('history samples split into separate segments after GPS gaps', () {
    final start = DateTime.utc(2026, 1, 1);
    final points = [
      for (final second in [0, 5, 26])
        HistoryPoint(
          position: LatLng(46 + second * 2 / 111000, 10),
          time: start.add(Duration(seconds: second)),
          altitude: 1000,
          speed: 10,
        ),
    ];

    final segments = splitHistoryTrack(points);

    expect(segments, hasLength(2));
    expect(segments.first, hasLength(2));
    expect(segments.last, hasLength(1));
  });

  test('records timestamped samples only for the current session', () {
    final service = SessionRecordingService();
    final start = DateTime.utc(2026, 1, 1);
    Position position(DateTime time, double speed) => Position(
      latitude: 46,
      longitude: 10,
      timestamp: time,
      accuracy: 3,
      altitude: 1234,
      altitudeAccuracy: 2,
      heading: 0,
      headingAccuracy: 0,
      speed: speed,
      speedAccuracy: 1,
    );
    service.start(start);
    service.record(
      isRecording: true,
      position: position(start.subtract(const Duration(seconds: 1)), 4),
      altitudeM: 1234,
      speedKmh: 14.4,
    );
    service.record(
      isRecording: false,
      position: position(start, 4),
      altitudeM: 1234,
      speedKmh: 14.4,
    );
    service.record(
      isRecording: true,
      position: position(start, 4),
      altitudeM: 1234,
      speedKmh: 14.4,
    );
    expect(
      service.record(
        isRecording: true,
        position: position(start, 4),
        altitudeM: 1234,
        speedKmh: 14.4,
      ),
      isNull,
    );
    service.record(
      isRecording: true,
      position: position(start.add(const Duration(seconds: 1)), -1),
      altitudeM: null,
      speedKmh: 0,
    );
    final saved = service.snapshot();
    expect(saved, hasLength(2));
    expect(saved.first.position.latitude, 46);
    expect(saved.first.position.longitude, 10);
    expect(saved.first.time, start);
    expect(saved.first.altitude, 1234);
    expect(saved.first.speed, 14.4);
    expect(saved.last.altitude, isNull);
    expect(saved.last.speed, 0);
    service.start(start.add(const Duration(hours: 1)));
    expect(service.snapshot(), isEmpty);
    expect(saved, hasLength(2));
  });

  test('pause rejects samples and resume breaks even a short track gap', () {
    final service = SessionRecordingService();
    final start = DateTime.utc(2026, 1, 1);
    Position position(int seconds, double meters, double altitude) => Position(
      latitude: 46 + meters / 111000,
      longitude: 10,
      timestamp: start.add(Duration(seconds: seconds)),
      accuracy: 3,
      altitude: altitude,
      altitudeAccuracy: 2,
      heading: 0,
      headingAccuracy: 0,
      speed: 5,
      speedAccuracy: 1,
    );
    void add(int seconds, double meters, double altitude) => service.record(
      isRecording: true,
      position: position(seconds, meters, altitude),
      altitudeM: altitude,
      speedKmh: 18,
    );

    service.start(start);
    add(0, 0, 1000);
    add(5, 15, 980);
    service.pause();
    expect(service.isPaused, isTrue);
    add(7, 100, 970);
    service.resume(start.add(const Duration(seconds: 8)));
    add(7, 100, 970);
    expect(service.needsResumeAnchor, isTrue);
    add(9, 120, 950);
    add(14, 135, 930);

    final points = service.snapshot();
    expect(points, hasLength(4));
    expect(points[2].startsNewSegment, isTrue);
    expect(service.needsResumeAnchor, isFalse);
    expect(splitHistoryTrack(points).map((segment) => segment.length), [2, 2]);
    expect(
      decodeHistoryPoints(encodeHistoryPoints(points))[2].startsNewSegment,
      isTrue,
    );
    expect(
      RegExp('<trkseg>').allMatches(
        const GpxExporter().fromPoints(name: 'Ride', points: points),
      ),
      hasLength(2),
    );
    final estimates = SessionEstimates.fromPoints(points);
    expect(estimates.runs, 2);
    expect(estimates.movingSeconds, 10);
    expect(estimates.downhillSeconds, 10);
    final activities = const SkiActivityAnalyzer().analyze(points, []);
    expect(activities, hasLength(2));
    expect(activities.every((activity) => activity.distanceKm < 0.03), isTrue);
    service.stop();
    expect(
      service.acceptsSample(start.add(const Duration(seconds: 20))),
      isFalse,
    );
  });

  test('restores buffered samples paused and starts a new segment on resume', () {
    final service = SessionRecordingService();
    final start = DateTime.utc(2026);
    final point = HistoryPoint(
      position: const LatLng(46, 10),
      time: start,
      speed: 20,
    );
    service.restorePaused(start, [point]);
    expect(service.isPaused, isTrue);
    expect(service.acceptsSample(start.add(const Duration(seconds: 1))), isFalse);
    service.resume(start.add(const Duration(seconds: 2)));
    final recorded = service.record(
      isRecording: true,
      position: Position(
        latitude: 46.0001,
        longitude: 10,
        timestamp: start.add(const Duration(seconds: 3)),
        accuracy: 3,
        altitude: 1000,
        altitudeAccuracy: 2,
        heading: 0,
        headingAccuracy: 0,
        speed: 5,
        speedAccuracy: 1,
      ),
      altitudeM: 1000,
      speedKmh: 18,
    );
    expect(recorded?.startsNewSegment, isTrue);
    expect(service.snapshot(), hasLength(2));
  });

  test('persists GPS discontinuities in the recorded samples', () {
    final service = SessionRecordingService();
    final start = DateTime.utc(2026);
    service.start(start);
    final recorded = service.record(
      isRecording: true,
      position: Position(
        latitude: 46,
        longitude: 10,
        timestamp: start,
        accuracy: 3,
        altitude: 1000,
        altitudeAccuracy: 2,
        heading: 0,
        headingAccuracy: 0,
        speed: 5,
        speedAccuracy: 1,
      ),
      altitudeM: 1000,
      speedKmh: 18,
      startsNewSegment: true,
    );
    expect(recorded?.startsNewSegment, isTrue);
    expect(
      decodeHistoryPoints(encodeHistoryPoints(service.snapshot()))
          .single
          .startsNewSegment,
      isTrue,
    );
  });

  test('estimates runs only from usable downhill GPS intervals', () {
    final start = DateTime.utc(2026);
    HistoryPoint point(int seconds, double? altitude, double? speed) =>
        HistoryPoint(
          position: const LatLng(46, 10),
          time: start.add(Duration(seconds: seconds)),
          altitude: altitude,
          speed: speed,
        );
    final estimates = SessionEstimates.fromPoints([
      point(0, 1000, 10),
      point(10, 980, 10),
      point(20, 960, 10),
      point(30, 980, 10),
      point(40, 960, 10),
      point(100, 940, 10),
    ]);
    expect(estimates.runs, 2);
    expect(estimates.downhillSeconds, 30);
    expect(estimates.movingSeconds, 40);
    final missing = SessionEstimates.fromPoints([point(0, null, null)]);
    expect(missing.runs, isNull);
    expect(missing.movingSeconds, isNull);
  });

  test('weather snapshots preserve missing fields and weather conditions', () {
    final weather = WeatherSnapshot.fromJson({
      'temperature': -3.2,
      'humidity': 80,
      'code': 75,
    })!;
    expect(weather.condition, 'Snow');
    expect(weather.snowDepth, isNull);
    final restored = WeatherSnapshot.fromJson(weather.toJson())!;
    expect(restored.temperature, -3.2);
    expect(restored.humidity, 80);
    expect(restored.condition, 'Snow');
    expect(WeatherSnapshot.fromJson(null), isNull);
  });

  test('deleting local data waits for pending saves', () async {
    SharedPreferences.setMockInitialValues({'sharing': true});
    final storage = SkiAccountStorage();
    final gate = Completer<void>();
    final started = Completer<void>();
    final save = storage.saveAccount(
      accountKey: 'skier',
      accountData: () => {'name': 'skier'},
      saveToCloud: (_) async {
        started.complete();
        await gate.future;
      },
      onError: (error, stack) => fail('$error\n$stack'),
    );
    await started.future;
    final clear = storage.clearAccount('skier', preferenceKeys: ['sharing']);
    gate.complete();
    await Future.wait([save, clear]);
    expect(await storage.readAccountData('skier'), isNull);
    expect(
      (await SharedPreferences.getInstance()).containsKey('sharing'),
      isFalse,
    );
  });

  test('preserves older sessions and serializes account saves', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = SkiAccountStorage();
    final firstCloudSave = Completer<void>();
    final cloudStarted = Completer<void>();
    final calls = <int>[];
    final legacySession = {
      'completedAt': '2025-01-01T10:00:00.000',
      'trackPoints': [
        {'lat': 46.0, 'lng': 10.0},
      ],
    };
    void onError(Object error, StackTrace stack) => fail('$error\n$stack');

    final first = storage.saveAccount(
      accountKey: 'skier',
      accountData: () => {
        'sessions': [legacySession],
        'version': 1,
      },
      saveToCloud: (data) async {
        calls.add(data['version'] as int);
        cloudStarted.complete();
        await firstCloudSave.future;
      },
      onError: onError,
    );
    await cloudStarted.future;
    final second = storage.saveAccount(
      accountKey: 'skier',
      accountData: () => {
        'sessions': [legacySession],
        'version': 2,
      },
      saveToCloud: (data) async => calls.add(data['version'] as int),
      onError: onError,
    );
    await Future<void>.delayed(Duration.zero);
    expect(calls, [1]);
    firstCloudSave.complete();
    await Future.wait([first, second]);
    expect(calls, [1, 2]);
    final restored = await storage.readAccountData('skier');
    expect(restored?['version'], 2);
    expect(restored?['sessions'], [legacySession]);
  });

  test(
    'private profile dates, favorites and saved weather survive restore',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SkiAccountStorage();
      Map<String, Object?>? cloud;
      await storage.saveAccount(
        accountKey: 'skier',
        accountData: () => {
          'profile': {
            'username': 'skier',
            'birthDate': '2000-02-29',
            'favoriteResortIds': ['sinaia', 'other'],
            'homeWeatherResortId': 'sinaia',
          },
          'sessions': <Object>[],
        },
        saveToCloud: (data) async => cloud = data,
        onError: (error, stack) => fail('$error\n$stack'),
      );
      final local = await storage.readAccountData('skier');
      expect(local?['profile']['birthDate'], '2000-02-29');
      expect(local?['profile']['favoriteResortIds'], ['sinaia', 'other']);
      expect(local?['profile']['homeWeatherResortId'], 'sinaia');
      final restored = await storage.loadAccount(
        accountKey: 'skier',
        preferences: await storage.openPreferences(),
        loadFromCloud: () async => Map<String, dynamic>.from(cloud!),
        onCloudError: (error) => fail('$error'),
      );
      expect(restored?['profile']['birthDate'], '2000-02-29');
      expect(restored?['profile']['favoriteResortIds'], ['sinaia', 'other']);
      expect(restored?['profile']['homeWeatherResortId'], 'sinaia');
    },
  );

  test(
    'restores cloud data while preserving a locally cached profile photo',
    () async {
      SharedPreferences.setMockInitialValues({
        'account_skier': jsonEncode({
          'profile': {'photoBytes': 'cached-photo'},
          'sessions': [
            {'completedAt': '2025-01-01T10:00:00.000'},
          ],
        }),
      });
      final storage = SkiAccountStorage();
      final cloudSessions = [
        {'completedAt': '2025-02-01T10:00:00.000'},
      ];
      final data = await storage.loadAccount(
        accountKey: 'skier',
        preferences: await storage.openPreferences(),
        loadFromCloud: () async => {
          'profile': <String, dynamic>{'username': 'skier'},
          'sessions': cloudSessions,
        },
        onCloudError: (error) => fail('$error'),
      );
      expect(data?['sessions'], cloudSessions);
      expect((data?['profile'] as Map)['photoBytes'], 'cached-photo');

      FirebaseException? reported;
      final fallback = await storage.loadAccount(
        accountKey: 'skier',
        preferences: await storage.openPreferences(),
        loadFromCloud: () async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        ),
        onCloudError: (error) => reported = error,
      );
      expect(reported?.code, 'unavailable');
      expect(
        (fallback?['sessions'] as List).single['completedAt'],
        '2025-01-01T10:00:00.000',
      );
    },
  );
}
