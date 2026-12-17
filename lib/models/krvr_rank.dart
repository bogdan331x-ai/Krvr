/// Minimum quality for a Krvr activity to count toward ranking.
const rankMinDuration = Duration(hours: 1);
const rankMinDistanceKm = 5.0;

enum KrvrRank {
  tier1(tier: 1, title: 'Rookie', requiredActivities: 0),
  tier2(tier: 2, title: 'Carver', requiredActivities: 10),
  tier3(tier: 3, title: 'Summit', requiredActivities: 25);

  const KrvrRank({
    required this.tier,
    required this.title,
    required this.requiredActivities,
  });

  final int tier;
  final String title;
  final int requiredActivities;

  String get label => 'Tier $tier · $title';

  KrvrRank? get next => tier < values.length ? values[tier] : null;

  static KrvrRank forCount(int qualifyingActivities) {
    var result = KrvrRank.tier1;
    for (final rank in values) {
      if (qualifyingActivities >= rank.requiredActivities) result = rank;
    }
    return result;
  }

  static KrvrRank fromTier(int? tier) =>
      values.firstWhere((rank) => rank.tier == tier, orElse: () => tier1);
}

bool isQualifyingActivity({
  required int durationSeconds,
  required double distanceKm,
}) =>
    durationSeconds >= rankMinDuration.inSeconds &&
    distanceKm >= rankMinDistanceKm;
