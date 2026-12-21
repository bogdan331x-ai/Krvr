enum StravaUploadStatus { pending, uploading, uploaded, failed }

class StravaActivity {
  const StravaActivity({
    required this.id,
    required this.name,
    required this.sportType,
    required this.startTime,
    required this.distanceMeters,
    required this.movingSeconds,
    required this.elapsedSeconds,
    this.elevationGainMeters,
    this.averageSpeedMetersPerSecond,
    this.maxSpeedMetersPerSecond,
  });

  final String id;
  final String name;
  final String sportType;
  final DateTime startTime;
  final double distanceMeters;
  final int movingSeconds;
  final int elapsedSeconds;
  final double? elevationGainMeters;
  final double? averageSpeedMetersPerSecond;
  final double? maxSpeedMetersPerSecond;

  double get distanceKm => distanceMeters / 1000;
  double? get averageSpeedKmh => averageSpeedMetersPerSecond == null
      ? null
      : averageSpeedMetersPerSecond! * 3.6;
  double? get maxSpeedKmh =>
      maxSpeedMetersPerSecond == null ? null : maxSpeedMetersPerSecond! * 3.6;
  bool get isSnowSport => const {
    'alpineski',
    'backcountryski',
    'nordicski',
    'snowboard',
    'snowshoe',
  }.contains(sportType.toLowerCase());

  factory StravaActivity.fromJson(Map<String, dynamic> json) {
    final id = (json['strava_activity_id'] ?? json['id'])?.toString();
    final name = json['name'];
    final sportType = json['sport_type'];
    final rawDate = json['start_date'];
    final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
    final distance = json['distance'];
    final moving = json['moving_time'];
    final elapsed = json['elapsed_time'];
    double? optionalNumber(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! num || !value.isFinite || value < 0) {
        throw FormatException('Invalid Strava activity $key.');
      }
      return value.toDouble();
    }

    if (id == null ||
        !RegExp(r'^[1-9]\d*$').hasMatch(id) ||
        name is! String ||
        sportType is! String ||
        date == null ||
        distance is! num ||
        !distance.isFinite ||
        distance < 0 ||
        moving is! int ||
        moving < 0 ||
        elapsed is! int ||
        elapsed < 0) {
      throw const FormatException('Invalid Strava activity response.');
    }
    return StravaActivity(
      id: id,
      name: name,
      sportType: sportType,
      startTime: date.toUtc(),
      distanceMeters: distance.toDouble(),
      movingSeconds: moving,
      elapsedSeconds: elapsed,
      elevationGainMeters: optionalNumber('total_elevation_gain'),
      averageSpeedMetersPerSecond: optionalNumber('average_speed'),
      maxSpeedMetersPerSecond: optionalNumber('max_speed'),
    );
  }

  Map<String, dynamic> toJson() => {
    'strava_activity_id': id,
    'name': name,
    'sport_type': sportType,
    'start_date': startTime.toUtc().toIso8601String(),
    'distance': distanceMeters,
    'moving_time': movingSeconds,
    'elapsed_time': elapsedSeconds,
    'total_elevation_gain': elevationGainMeters,
    'average_speed': averageSpeedMetersPerSecond,
    'max_speed': maxSpeedMetersPerSecond,
  };
}

const stravaUploadOutcomeUnknown =
    'Upload confirmation was lost. Check Strava before retrying to avoid duplicates.';

class StravaTokens {
  const StravaTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.athleteId,
    required this.athleteName,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String athleteId;
  final String athleteName;

  factory StravaTokens.fromJson(
    Map<String, dynamic> json, {
    StravaTokens? previous,
  }) {
    final athlete = json['athlete'];
    final id = athlete is Map ? athlete['id']?.toString() : previous?.athleteId;
    final first = athlete is Map ? athlete['firstname'] : null;
    final last = athlete is Map ? athlete['lastname'] : null;
    final name = [
      if (first is String) first,
      if (last is String) last,
    ].join(' ').trim();
    if (json['access_token'] is! String ||
        json['refresh_token'] is! String ||
        json['expires_at'] is! int ||
        id == null ||
        id.isEmpty) {
      throw const FormatException('Invalid Strava token response.');
    }
    return StravaTokens(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      expiresAt: json['expires_at'] as int,
      athleteId: id,
      athleteName: name.isNotEmpty ? name : previous?.athleteName ?? id,
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt,
    'athlete': {'id': athleteId, 'firstname': athleteName},
  };
}

class StravaUpload {
  StravaUpload({
    required this.externalId,
    required this.name,
    required this.gpx,
    required this.athleteId,
    this.status = StravaUploadStatus.pending,
    this.uploadId,
    this.activityId,
    this.error,
    this.attempts = 0,
    this.retryAt,
  });

  final String externalId;
  final String name;
  final String gpx;
  final String athleteId;
  StravaUploadStatus status;
  String? uploadId;
  String? activityId;
  String? error;
  int attempts;
  DateTime? retryAt;

  void recoverAfterRestart() {
    if (status != StravaUploadStatus.uploading) return;
    if (uploadId == null) {
      status = StravaUploadStatus.failed;
      error = stravaUploadOutcomeUnknown;
    } else {
      status = StravaUploadStatus.pending;
    }
  }

  Map<String, dynamic> toJson() => {
    'externalId': externalId,
    'name': name,
    'gpx': gpx,
    'athleteId': athleteId,
    'status': status.name,
    'uploadId': uploadId,
    'activityId': activityId,
    'error': error,
    'attempts': attempts,
    'retryAt': retryAt?.toUtc().toIso8601String(),
  };

  factory StravaUpload.fromJson(Map<String, dynamic> json) => StravaUpload(
    externalId: json['externalId'] as String,
    name: json['name'] as String,
    gpx: json['gpx'] as String,
    athleteId: json['athleteId'] as String,
    status: StravaUploadStatus.values.byName(json['status'] as String),
    uploadId: json['uploadId'] as String?,
    activityId: json['activityId'] as String?,
    error: json['error'] as String?,
    attempts: json['attempts'] as int? ?? 0,
    retryAt: json['retryAt'] is String
        ? DateTime.parse(json['retryAt'] as String)
        : null,
  );
}
