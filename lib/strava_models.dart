enum StravaUploadStatus { pending, uploading, uploaded, failed }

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
