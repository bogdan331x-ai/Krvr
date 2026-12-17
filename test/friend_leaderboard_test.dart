import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/models/friend_leaderboard.dart';

void main() {
  test('includes every friend once, ranked by today’s stats', () {
    final photo = Uint8List.fromList([1, 2]);
    final entries = buildFriendLeaderboard(
      friendIds: ['offline', 'live', 'missing', 'offline'],
      profiles: {
        'offline': {
          'username': 'Alice',
          'avatarIndex': 2,
          'todayStats': {
            'dateKey': '2026-01-02',
            'downhillDistanceKm': 2.5,
            'verticalDropM': 120,
            'maxSpeedKmh': 30,
          },
        },
        'live': {
          'username': 'Bogdan',
          'todayStats': {
            'dateKey': '2026-01-02',
            'downhillDistanceKm': 10.0,
          },
        },
      },
      publicUsers: [
        {'uid': 'not-a-friend', 'username': 'Other'},
      ],
      photos: {'offline': photo},
      today: '2026-01-02',
    );
    expect(entries.map((entry) => entry.uid), ['live', 'offline', 'missing']);
    expect(entries[1].username, 'Alice');
    expect(entries[1].photoBytes, same(photo));
    expect(entries[1].verticalDropM, 120);
    expect(entries.last.username, 'Mountain friend');
    expect(entries.last.downhillDistanceKm, 0);
  });

  test('uses available public profile and ignores earlier days', () {
    final entries = buildFriendLeaderboard(
      friendIds: ['old'],
      profiles: {},
      publicUsers: [
        {
          'uid': 'old',
          'username': 'Older',
          'todayStats': {
            'dateKey': '2026-01-01',
            'downhillDistanceKm': 50,
            'verticalDropM': 2000,
            'maxSpeedKmh': 100,
          },
        },
      ],
      photos: {},
      today: '2026-01-02',
    );
    expect(entries.single.username, 'Older');
    expect(entries.single.downhillDistanceKm, 0);
    expect(entries.single.verticalDropM, 0);
    expect(entries.single.maxSpeedKmh, 0);
  });
}
