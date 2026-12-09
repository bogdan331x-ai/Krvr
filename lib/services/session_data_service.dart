part of '../main.dart';

class _SessionDataService {
  static List<_SkiSession> decodeSessions(Object? raw) {
    if (raw is! List) return [];
    return raw.map(_SkiSession.fromJson).whereType<_SkiSession>().toList();
  }

  static _DailyStats calculateDailyStats(
    List<_SkiSession> sessions,
    DateTime date,
  ) {
    final todaySessions = sessions.where((session) {
      final completedAt = session.completedAt.toLocal();
      return completedAt.year == date.year &&
          completedAt.month == date.month &&
          completedAt.day == date.day;
    });
    var distance = 0.0;
    var verticalDrop = 0;
    var maxSpeed = 0.0;
    for (final session in todaySessions) {
      distance += session.downhillDistanceKm;
      verticalDrop += session.verticalDropM;
      maxSpeed = math.max(maxSpeed, session.maxSpeedKmh).toDouble();
    }
    return _DailyStats(
      dateKey: _dateKey(date),
      downhillDistanceKm: distance,
      verticalDropM: verticalDrop,
      maxSpeedKmh: maxSpeed,
    );
  }

  static _PersonalRecords calculatePersonalRecords(
    List<_SkiSession> sessions,
    _PersonalRecords initialRecords,
  ) {
    var records = initialRecords;
    final verticalByDay = <String, int>{};
    for (final session in sessions) {
      records = records.include(session);
      final completedAt = session.completedAt.toLocal();
      final key = _dateKey(completedAt);
      verticalByDay.update(
        key,
        (vertical) => vertical + session.verticalDropM,
        ifAbsent: () => session.verticalDropM,
      );
    }
    for (final verticalMeters in verticalByDay.values) {
      records = records.includeVerticalDay(verticalMeters);
    }
    return records;
  }
}
