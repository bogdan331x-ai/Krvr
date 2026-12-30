part of '../main.dart';

class _SkiZone {
  final String id;
  final String name;
  final String region;
  final String description;
  final LatLng center;
  final double zoom;
  final LatLng weatherPoint;
  final int? weatherElevationM;
  final String weatherLocation;
  final String? geoJsonAsset;

  const _SkiZone({
    required this.id,
    required this.name,
    required this.region,
    required this.description,
    required this.center,
    required this.zoom,
    required this.weatherPoint,
    required this.weatherElevationM,
    required this.weatherLocation,
    this.geoJsonAsset,
  });
}

class _SkiSession {
  final DateTime completedAt;
  final DateTime? startedAt;
  final String resortId;
  final String zoneName;
  final int durationSeconds;
  final double averageSpeedKmh;
  final double maxSpeedKmh;
  final int verticalDropM;
  final int liftsTaken;
  final double downhillDistanceKm;
  final List<LatLng> trackPoints;
  final double? totalDistanceKm;
  final List<HistoryPoint> historyPoints;
  final List<List<LatLng>> simplifiedRouteSegments;
  final int? runs;
  final int? downhillSeconds;
  final int? movingSeconds;
  final WeatherSnapshot? weather;
  final List<SkiActivitySegment> activitySegments;

  const _SkiSession({
    required this.completedAt,
    required this.resortId,
    required this.zoneName,
    required this.durationSeconds,
    required this.averageSpeedKmh,
    required this.maxSpeedKmh,
    required this.verticalDropM,
    required this.liftsTaken,
    required this.downhillDistanceKm,
    required this.trackPoints,
    this.startedAt,
    this.totalDistanceKm,
    this.historyPoints = const [],
    this.simplifiedRouteSegments = const [],
    this.runs,
    this.downhillSeconds,
    this.movingSeconds,
    this.weather,
    this.activitySegments = const [],
  });

  _SkiSession withResort(Resort resort) => _SkiSession(
    completedAt: completedAt,
    startedAt: startedAt,
    resortId: resort.id,
    zoneName: resort.name,
    durationSeconds: durationSeconds,
    averageSpeedKmh: averageSpeedKmh,
    maxSpeedKmh: maxSpeedKmh,
    verticalDropM: verticalDropM,
    liftsTaken: liftsTaken,
    downhillDistanceKm: downhillDistanceKm,
    trackPoints: trackPoints,
    totalDistanceKm: totalDistanceKm,
    historyPoints: historyPoints,
    simplifiedRouteSegments: simplifiedRouteSegments,
    runs: runs,
    downhillSeconds: downhillSeconds,
    movingSeconds: movingSeconds,
    weather: weather,
    activitySegments: activitySegments,
  );

  Map<String, Object?> toJson() {
    final segments = historyPoints.isNotEmpty
        ? historyRouteSegments(historyPoints)
        : trackPoints.isEmpty
        ? <List<LatLng>>[]
        : [trackPoints];
    return {
    'completedAt': completedAt.toIso8601String(),
    if (startedAt != null) 'startedAt': startedAt!.toIso8601String(),
    'resortId': resortId,
    'zoneName': zoneName,
    'durationSeconds': durationSeconds,
    'averageSpeedKmh': averageSpeedKmh,
    'maxSpeedKmh': maxSpeedKmh,
    'verticalDropM': verticalDropM,
    'liftsTaken': liftsTaken,
    'downhillDistanceKm': downhillDistanceKm,
    if (totalDistanceKm != null) 'totalDistanceKm': totalDistanceKm,
    if (runs != null) 'runs': runs,
    if (downhillSeconds != null) 'downhillSeconds': downhillSeconds,
    if (movingSeconds != null) 'movingSeconds': movingSeconds,
    if (weather != null) 'weather': weather!.toJson(),
    if (activitySegments.isNotEmpty)
      'activitySegments': activitySegments
          .map((segment) => segment.toJson())
          .toList(growable: false),
    if (historyPoints.isNotEmpty)
      'historyPointsGzip': encodeHistoryPoints(historyPoints),
    if (segments.isNotEmpty) ...encodeSkiRoutePolylines(segments),
    'trackPoints': trackPoints
        .map((point) => {'lat': point.latitude, 'lng': point.longitude})
        .toList(growable: false),
    };
  }

  static _SkiSession? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final timestamp = value['completedAt'];
    if (timestamp is! String) return null;
    final completedAt = DateTime.tryParse(timestamp);
    if (completedAt == null) return null;
    return _SkiSession(
      completedAt: completedAt,
      startedAt: value['startedAt'] is String
          ? DateTime.tryParse(value['startedAt'] as String)
          : null,
      resortId: value['resortId'] is String
          ? value['resortId'] as String
          : 'ischgl',
      zoneName: value['zoneName'] is String
          ? value['zoneName'] as String
          : 'Ischgl // Silvretta',
      durationSeconds: _jsonInt(value['durationSeconds']),
      averageSpeedKmh: _jsonDouble(value['averageSpeedKmh']),
      maxSpeedKmh: _jsonDouble(value['maxSpeedKmh']),
      verticalDropM: _jsonInt(value['verticalDropM']),
      liftsTaken: _jsonInt(value['liftsTaken']),
      downhillDistanceKm: _jsonDouble(value['downhillDistanceKm']),
      trackPoints: _decodeTrackPoints(value['trackPoints']),
      totalDistanceKm: value['totalDistanceKm'] is num
          ? (value['totalDistanceKm'] as num).toDouble()
          : null,
      historyPoints: value['historyPointsGzip'] is String
          ? decodeHistoryPoints(value['historyPointsGzip'] as String)
          : const [],
      simplifiedRouteSegments: decodeSkiRoutePolylines(
        value['simplifiedTrackPolylines'],
      ),
      runs: value['runs'] is num ? (value['runs'] as num).toInt() : null,
      downhillSeconds: value['downhillSeconds'] is num
          ? (value['downhillSeconds'] as num).toInt()
          : null,
      movingSeconds: value['movingSeconds'] is num
          ? (value['movingSeconds'] as num).toInt()
          : null,
      weather: WeatherSnapshot.fromJson(value['weather']),
      activitySegments: value['activitySegments'] is List
          ? (value['activitySegments'] as List)
                .map(SkiActivitySegment.fromJson)
                .whereType<SkiActivitySegment>()
                .toList()
          : const [],
    );
  }
}

class _Friend {
  final String uid;
  final String username;
  final int avatarIndex;
  final Uint8List? photoBytes;
  final int photoVersion;
  final LatLng position;
  final DateTime lastSeenAt;
  final bool isLive;
  final double speedKmh;
  final String piste;
  final int altitudeM;
  final double downhillDistanceKm;
  final int verticalDropM;
  final double maxSpeedKmh;

  const _Friend({
    required this.uid,
    required this.username,
    required this.avatarIndex,
    required this.photoBytes,
    required this.photoVersion,
    required this.position,
    required this.lastSeenAt,
    required this.isLive,
    required this.speedKmh,
    required this.piste,
    required this.altitudeM,
    required this.downhillDistanceKm,
    required this.verticalDropM,
    required this.maxSpeedKmh,
  });
}

class _AccountProfile {
  final String username;
  final int avatarIndex;
  final Uint8List? photoBytes;
  final DateTime? birthDate;

  const _AccountProfile({
    required this.username,
    required this.avatarIndex,
    required this.photoBytes,
    required this.birthDate,
  });
}

class _DailyStats {
  final String dateKey;
  final double downhillDistanceKm;
  final int verticalDropM;
  final double maxSpeedKmh;

  const _DailyStats({
    required this.dateKey,
    required this.downhillDistanceKm,
    required this.verticalDropM,
    required this.maxSpeedKmh,
  });

  static _DailyStats emptyFor(DateTime date) => _DailyStats(
    dateKey: _dateKey(date),
    downhillDistanceKm: 0,
    verticalDropM: 0,
    maxSpeedKmh: 0,
  );

  Map<String, Object?> toJson() => {
    'dateKey': dateKey,
    'downhillDistanceKm': downhillDistanceKm,
    'verticalDropM': verticalDropM,
    'maxSpeedKmh': maxSpeedKmh,
  };

  static _DailyStats? fromJson(Object? value) {
    if (value is! Map<String, dynamic> || value['dateKey'] is! String) {
      return null;
    }
    return _DailyStats(
      dateKey: value['dateKey'] as String,
      downhillDistanceKm: _jsonDouble(value['downhillDistanceKm']),
      verticalDropM: _jsonInt(value['verticalDropM']),
      maxSpeedKmh: _jsonDouble(value['maxSpeedKmh']),
    );
  }
}

class _PersonalRecords {
  final double bestAverageSpeedKmh;
  final double bestMaxSpeedKmh;
  final double longestRunDistanceKm;
  final int greatestVerticalDropM;
  final int mostLiftsTaken;
  final double longestDownhillDistanceKm;

  const _PersonalRecords({
    required this.bestAverageSpeedKmh,
    required this.bestMaxSpeedKmh,
    required this.longestRunDistanceKm,
    required this.greatestVerticalDropM,
    required this.mostLiftsTaken,
    required this.longestDownhillDistanceKm,
  });

  static const empty = _PersonalRecords(
    bestAverageSpeedKmh: 0,
    bestMaxSpeedKmh: 0,
    longestRunDistanceKm: 0,
    greatestVerticalDropM: 0,
    mostLiftsTaken: 0,
    longestDownhillDistanceKm: 0,
  );

  _PersonalRecords include(_SkiSession session) {
    final downhillSegments = session.activitySegments.where(
      (segment) => segment.type == SkiActivityType.downhill,
    );
    final longestSessionRun = downhillSegments.isEmpty
        ? session.downhillDistanceKm
        : downhillSegments
              .map((segment) => segment.distanceKm)
              .fold<double>(0, math.max);
    return _PersonalRecords(
      bestAverageSpeedKmh: math
          .max(bestAverageSpeedKmh, session.averageSpeedKmh)
          .toDouble(),
      bestMaxSpeedKmh: math
          .max(bestMaxSpeedKmh, session.maxSpeedKmh)
          .toDouble(),
      longestRunDistanceKm: math
          .max(longestRunDistanceKm, longestSessionRun)
          .toDouble(),
      greatestVerticalDropM: math.max(
        greatestVerticalDropM,
        session.verticalDropM,
      ),
      mostLiftsTaken: math.max(mostLiftsTaken, session.liftsTaken),
      longestDownhillDistanceKm: math
          .max(longestDownhillDistanceKm, session.downhillDistanceKm)
          .toDouble(),
    );
  }

  _PersonalRecords includeVerticalDay(int verticalMeters) => _PersonalRecords(
    bestAverageSpeedKmh: bestAverageSpeedKmh,
    bestMaxSpeedKmh: bestMaxSpeedKmh,
    longestRunDistanceKm: longestRunDistanceKm,
    greatestVerticalDropM: math.max(greatestVerticalDropM, verticalMeters),
    mostLiftsTaken: mostLiftsTaken,
    longestDownhillDistanceKm: longestDownhillDistanceKm,
  );

  Map<String, Object?> toJson() => {
    'bestAverageSpeedKmh': bestAverageSpeedKmh,
    'bestMaxSpeedKmh': bestMaxSpeedKmh,
    'longestRunDistanceKm': longestRunDistanceKm,
    'greatestVerticalDropM': greatestVerticalDropM,
    'mostLiftsTaken': mostLiftsTaken,
    'longestDownhillDistanceKm': longestDownhillDistanceKm,
  };

  static _PersonalRecords fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return empty;
    return _PersonalRecords(
      bestAverageSpeedKmh: _jsonDouble(value['bestAverageSpeedKmh']),
      bestMaxSpeedKmh: _jsonDouble(value['bestMaxSpeedKmh']),
      longestRunDistanceKm: value['longestRunDistanceKm'] is num
          ? _jsonDouble(value['longestRunDistanceKm'])
          : _jsonDouble(value['longestDownhillDistanceKm']),
      greatestVerticalDropM: _jsonInt(value['greatestVerticalDropM']),
      mostLiftsTaken: _jsonInt(value['mostLiftsTaken']),
      longestDownhillDistanceKm: _jsonDouble(
        value['longestDownhillDistanceKm'],
      ),
    );
  }
}

class _LiveMapSnapshot {
  final LatLng? position;
  final double? accuracyM;
  final List<List<LatLng>> trackSegments;
  final List<List<LatLng>> telemetryTrackSegments;
  final int trackRevision;
  final String locationStatus;
  final bool hasRealGpsFix;

  const _LiveMapSnapshot({
    required this.position,
    required this.accuracyM,
    required this.trackSegments,
    required this.telemetryTrackSegments,
    required this.trackRevision,
    required this.locationStatus,
    required this.hasRealGpsFix,
  });
}

class _FeatureApproach {
  final _MapFeature feature;
  final LatLng point;
  final double distanceMeters;

  const _FeatureApproach({
    required this.feature,
    required this.point,
    required this.distanceMeters,
  });
}

class _NavigationStep {
  final String title;
  final String detail;
  final IconData icon;

  const _NavigationStep({
    required this.title,
    required this.detail,
    required this.icon,
  });
}

class _NavigationPlan {
  final String destinationName;
  final double distanceMeters;
  final List<_NavigationStep> steps;
  final List<Polyline> polylines;
  final List<Marker> markers;

  const _NavigationPlan({
    required this.destinationName,
    required this.distanceMeters,
    required this.steps,
    required this.polylines,
    required this.markers,
  });
}

class _PillNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _PillNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

enum _CloudSyncStatus { checking, syncing, synced, issue }
