import 'package:material_ui/material_ui.dart';

import '../models/krvr_rank.dart';
import '../theme/space_theme.dart';

Future<void> showRankInfoDialog(BuildContext context, int qualifying) {
  final current = KrvrRank.forCount(qualifying);
  final next = current.next;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: SpacePalette.surface,
      title: const Text(
        'Krvr ranks',
        style: TextStyle(color: SpacePalette.text),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your rank: ${current.label}',
              style: const TextStyle(
                color: SpacePalette.orange,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              next == null
                  ? '$qualifying qualifying activities · top tier reached.'
                  : '$qualifying qualifying activities · '
                        '${next.requiredActivities - qualifying} more to reach '
                        '${next.label}.',
              style: const TextStyle(color: SpacePalette.muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            for (final rank in KrvrRank.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      rank.tier <= current.tier
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      size: 18,
                      color: rank.tier <= current.tier
                          ? SpacePalette.orange
                          : SpacePalette.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        rank.requiredActivities == 0
                            ? '${rank.label} · starting tier'
                            : '${rank.label} · ${rank.requiredActivities} '
                                  'qualifying activities',
                        style: const TextStyle(color: SpacePalette.text),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'A Krvr activity qualifies when it lasts at least '
              '${rankMinDuration.inHours} hour and covers at least '
              '${rankMinDistanceKm.toStringAsFixed(rankMinDistanceKm % 1 == 0 ? 0 : 1)} km.',
              style: const TextStyle(color: SpacePalette.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

Future<void> showRankUnlockedDialog(BuildContext context, KrvrRank rank) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: SpacePalette.surface,
      icon: const Icon(
        Icons.emoji_events_outlined,
        color: SpacePalette.orange,
        size: 40,
      ),
      title: const Text(
        'Rank unlocked!',
        textAlign: TextAlign.center,
        style: TextStyle(color: SpacePalette.text),
      ),
      content: Text(
        'You reached ${rank.label} with ${rank.requiredActivities} '
        'qualifying activities.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: SpacePalette.muted),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Nice'),
        ),
      ],
    ),
  );
}
