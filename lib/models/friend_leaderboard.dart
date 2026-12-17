import 'dart:typed_data';

class FriendLeaderboardEntry {
  const FriendLeaderboardEntry({
    required this.uid,
    required this.username,
    required this.avatarIndex,
    required this.photoBytes,
    required this.downhillDistanceKm,
    required this.verticalDropM,
    required this.maxSpeedKmh,
  });

  final String uid;
  final String username;
  final int avatarIndex;
  final Uint8List? photoBytes;
  final double downhillDistanceKm;
  final int verticalDropM;
  final double maxSpeedKmh;
}

double _number(Object? value) =>
    value is num && value.toDouble().isFinite ? value.toDouble() : 0;

List<FriendLeaderboardEntry> buildFriendLeaderboard({
  required Iterable<String> friendIds,
  required Map<String, Map<String, dynamic>?> profiles,
  required Iterable<Map<String, dynamic>> publicUsers,
  required Map<String, Uint8List?> photos,
  required String today,
}) {
  final usersById = <String, Map<String, dynamic>>{
    for (final user in publicUsers)
      if (user['uid'] is String) user['uid'] as String: user,
  };
  final entries = <FriendLeaderboardEntry>[];
  for (final uid in friendIds.toSet()) {
    final profile = profiles[uid] ?? usersById[uid];
    final rawName = profile?['username'];
    final stats = profile?['todayStats'];
    final todayStats = stats is Map && stats['dateKey'] == today ? stats : null;
    entries.add(
      FriendLeaderboardEntry(
        uid: uid,
        username: rawName is String && rawName.trim().isNotEmpty
            ? rawName.trim()
            : 'Mountain friend',
        avatarIndex: _number(profile?['avatarIndex']).toInt(),
        photoBytes: photos[uid],
        downhillDistanceKm: _number(todayStats?['downhillDistanceKm']),
        verticalDropM: _number(todayStats?['verticalDropM']).toInt(),
        maxSpeedKmh: _number(todayStats?['maxSpeedKmh']),
      ),
    );
  }
  entries.sort((first, second) {
    final distance = second.downhillDistanceKm.compareTo(first.downhillDistanceKm);
    if (distance != 0) return distance;
    final name = first.username.toLowerCase().compareTo(second.username.toLowerCase());
    return name != 0 ? name : first.uid.compareTo(second.uid);
  });
  return entries;
}
