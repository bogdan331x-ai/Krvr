import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/history_models.dart';

class BufferedSkiRecording {
  const BufferedSkiRecording({
    required this.id,
    required this.startedAt,
    required this.elapsedSeconds,
    required this.points,
    this.completedData,
  });

  final String id;
  final DateTime startedAt;
  final int elapsedSeconds;
  final List<HistoryPoint> points;
  final Map<String, dynamic>? completedData;
}

class SkiRecordingStore {
  SkiRecordingStore._(this._database);

  final Database _database;

  static Future<SkiRecordingStore> open({
    DatabaseFactory? factory,
    String? databasePath,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final file = databasePath ??
        path.join(await dbFactory.getDatabasesPath(), 'ski_recordings.db');
    final database = await dbFactory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE recordings (
              id TEXT PRIMARY KEY,
              account_id TEXT NOT NULL,
              started_at INTEGER NOT NULL,
              elapsed_seconds INTEGER NOT NULL DEFAULT 0,
              completed_data TEXT
            )
          ''');
          await db.execute('''
            CREATE UNIQUE INDEX one_active_recording
            ON recordings(account_id) WHERE completed_data IS NULL
          ''');
          await db.execute('''
            CREATE TABLE recording_points (
              recording_id TEXT NOT NULL REFERENCES recordings(id) ON DELETE CASCADE,
              timestamp_us INTEGER NOT NULL,
              data TEXT NOT NULL,
              PRIMARY KEY(recording_id, timestamp_us)
            )
          ''');
        },
      ),
    );
    return SkiRecordingStore._(database);
  }

  Future<void> start(String accountId, DateTime startedAt) async {
    await _database.insert('recordings', {
      'id': startedAt.toUtc().microsecondsSinceEpoch.toString(),
      'account_id': accountId,
      'started_at': startedAt.toUtc().microsecondsSinceEpoch,
    });
  }

  Future<void> append(
    String id,
    HistoryPoint point,
    int elapsedSeconds,
  ) async {
    await _database.transaction((txn) async {
      await _insertPoint(txn, id, point);
      final changed = await txn.rawUpdate(
        'UPDATE recordings SET elapsed_seconds = MAX(elapsed_seconds, ?) '
        'WHERE id = ? AND completed_data IS NULL',
        [elapsedSeconds, id],
      );
      if (changed != 1) throw StateError('Active recording not found.');
    });
  }

  Future<void> checkpoint(String id, int elapsedSeconds) async {
    final changed = await _database.rawUpdate(
      'UPDATE recordings SET elapsed_seconds = MAX(elapsed_seconds, ?) '
      'WHERE id = ? AND completed_data IS NULL',
      [elapsedSeconds, id],
    );
    if (changed != 1) throw StateError('Active recording not found.');
  }

  Future<void> savePoints(
    String id,
    List<HistoryPoint> points,
    int elapsedSeconds,
  ) async {
    await _database.transaction((txn) async {
      await _insertPoints(txn, id, points);
      final changed = await txn.rawUpdate(
        'UPDATE recordings SET elapsed_seconds = MAX(elapsed_seconds, ?) '
        'WHERE id = ? AND completed_data IS NULL',
        [elapsedSeconds, id],
      );
      if (changed != 1) throw StateError('Active recording not found.');
    });
  }

  Future<void> complete(
    String id,
    List<HistoryPoint> points,
    int elapsedSeconds,
    Map<String, Object?> completedData,
  ) async {
    await _database.transaction((txn) async {
      await _insertPoints(txn, id, points);
      final changed = await txn.update(
        'recordings',
        {
          'elapsed_seconds': elapsedSeconds,
          'completed_data': jsonEncode(completedData),
        },
        where: 'id = ? AND completed_data IS NULL',
        whereArgs: [id],
      );
      if (changed != 1) throw StateError('Active recording not found.');
    });
  }

  Future<void> _insertPoint(
    DatabaseExecutor db,
    String id,
    HistoryPoint point,
  ) async {
    await db.insert('recording_points', {
      'recording_id': id,
      'timestamp_us': point.time.toUtc().microsecondsSinceEpoch,
      'data': jsonEncode(point.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> _insertPoints(
    Transaction txn,
    String id,
    List<HistoryPoint> points,
  ) async {
    final batch = txn.batch();
    for (final point in points) {
      batch.insert('recording_points', {
        'recording_id': id,
        'timestamp_us': point.time.toUtc().microsecondsSinceEpoch,
        'data': jsonEncode(point.toJson()),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  Future<List<BufferedSkiRecording>> load(
    String accountId, {
    bool includeCompletedPoints = false,
  }) async {
    final rows = await _database.query(
      'recordings',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'started_at ASC',
    );
    final result = <BufferedSkiRecording>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final completed = row['completed_data'] as String?;
      final pointRows = completed != null && !includeCompletedPoints
          ? const <Map<String, Object?>>[]
          : await _database.query(
              'recording_points',
              columns: ['data'],
              where: 'recording_id = ?',
              whereArgs: [id],
              orderBy: 'timestamp_us ASC',
            );
      final points = pointRows.map((row) {
        final point = HistoryPoint.fromJson(jsonDecode(row['data'] as String));
        if (point == null) throw const FormatException('Invalid buffered GPS point');
        return point;
      }).toList();
      final decoded = completed == null ? null : jsonDecode(completed);
      if (decoded != null && decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid buffered ski session');
      }
      result.add(
        BufferedSkiRecording(
          id: id,
          startedAt: DateTime.fromMicrosecondsSinceEpoch(
            row['started_at'] as int,
            isUtc: true,
          ),
          elapsedSeconds: row['elapsed_seconds'] as int,
          points: points,
          completedData: decoded as Map<String, dynamic>?,
        ),
      );
    }
    return result;
  }

  Future<void> delete(String id, String accountId) async {
    await _database.delete(
      'recordings',
      where: 'id = ? AND account_id = ?',
      whereArgs: [id, accountId],
    );
  }

  Future<void> clearAccount(String accountId) async {
    await _database.delete(
      'recordings',
      where: 'account_id = ?',
      whereArgs: [accountId],
    );
  }

  Future<void> close() => _database.close();
}
