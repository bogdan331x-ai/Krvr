import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_application_ski/models/history_models.dart';
import 'package:flutter_application_ski/services/ski_recording_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('persists points and elapsed time across database reopen', () async {
    final directory = await Directory.systemTemp.createTemp('krvr-recording-');
    addTearDown(() => directory.delete(recursive: true));
    final file = path.join(directory.path, 'recordings.db');
    Future<SkiRecordingStore> open() =>
        SkiRecordingStore.open(factory: databaseFactoryFfi, databasePath: file);
    final started = DateTime.utc(2026, 1, 1);
    final id = started.microsecondsSinceEpoch.toString();
    final point = HistoryPoint(
      position: const LatLng(45.4, 25.5),
      time: started.add(const Duration(seconds: 5)),
      altitude: 1900,
      speed: 80,
    );
    var store = await open();
    await store.start('skier', started);
    await store.append(id, point, 5);
    await store.append(id, point, 5);
    await store.checkpoint(id, 12);
    await store.close();

    store = await open();
    final restored = await store.load('skier');
    expect(restored, hasLength(1));
    expect(restored.single.elapsedSeconds, 12);
    expect(restored.single.completedData, isNull);
    expect(restored.single.points, hasLength(1));
    expect(restored.single.points.single.speed, 80);
    expect(await store.load('another-skier'), isEmpty);
    await store.complete(id, restored.single.points, 12, {'name': 'Ski'});
    await store.close();

    store = await open();
    final finished = (await store.load(
      'skier',
      includeCompletedPoints: true,
    )).single;
    expect(finished.completedData?['name'], 'Ski');
    expect(finished.points, hasLength(1));
    final additionalPoint = HistoryPoint(
      position: const LatLng(45.41, 25.5),
      time: started.add(const Duration(seconds: 10)),
    );
    await expectLater(
      store.complete(id, [additionalPoint], 20, {'name': 'duplicate'}),
      throwsStateError,
    );
    final afterFailedComplete = (await store.load(
      'skier',
      includeCompletedPoints: true,
    )).single;
    expect(afterFailedComplete.points, hasLength(1));
    await store.clearAccount('skier');
    expect(await store.load('skier'), isEmpty);
    await store.close();
  });

  test('only one unfinished recording is allowed per account', () async {
    final store = await SkiRecordingStore.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(store.close);
    await store.start('skier', DateTime.utc(2026));
    await expectLater(
      store.start('skier', DateTime.utc(2026, 1, 2)),
      throwsA(isA<DatabaseException>()),
    );
    expect(await store.load('skier'), hasLength(1));
  });
}
