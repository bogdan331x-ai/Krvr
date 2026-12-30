import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../ski_map_data.dart';
import '../theme/space_theme.dart';

final _internalLabelPatterns = [
  RegExp(r'\b[lp]-[a-z0-9._-]+', caseSensitive: false),
  RegExp(
    r'\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b',
    caseSensitive: false,
  ),
  RegExp(r'\b[0-9a-f]{12,}\b', caseSensitive: false),
  RegExp(
    r'\b(?=[a-z0-9]{16,}\b)(?=[a-z0-9]*\d)[a-z0-9]+\b',
    caseSensitive: false,
  ),
  RegExp(
    r'\b(?:lift|lifts|piste|pistes|run|runs)[-_:][a-z0-9_-]+\b',
    caseSensitive: false,
  ),
  RegExp(
    r'\b[a-z0-9_-]*-(?:lifts?|pistes?|runs?)-[a-z0-9_-]+\b',
    caseSensitive: false,
  ),
  RegExp(r'\b(?:way|node|relation)[/:]\d+\b', caseSensitive: false),
  RegExp(r'\b(?:uuid|hash|id)\b', caseSensitive: false),
];
final _shortReference = RegExp(
  r'^(?:\d+[a-z]?|[a-z]{1,2}\d+[a-z]?)$',
  caseSensitive: false,
);

String? _cleanLabel(String? value, {String? featureId}) {
  if (value == null) return null;
  var result = value;
  for (final pattern in _internalLabelPatterns) {
    result = result.replaceAll(pattern, ' ');
  }
  if (featureId != null && featureId.length >= 4) {
    result = result.replaceAll(
      RegExp(RegExp.escape(featureId), caseSensitive: false),
      ' ',
    );
  }
  result = result
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s:;,.\-_/|]+|[\s:;,.\-_/|]+$'), '')
      .trim();
  return result.isEmpty ? null : result;
}

String skiMapCalloutTitle(SkiMapFeature feature) {
  final name =
      feature.name?.trim().toLowerCase() == feature.id.trim().toLowerCase()
      ? null
      : _cleanLabel(feature.name, featureId: feature.id);
  String? reference;
  for (final candidate
      in feature.isLift ? [feature.ref] : [feature.pisteRef, feature.ref]) {
    final trimmed = candidate?.trim();
    if (trimmed != null &&
        trimmed.length <= 6 &&
        trimmed.toLowerCase() != feature.id.trim().toLowerCase() &&
        _shortReference.hasMatch(trimmed)) {
      reference = trimmed;
      break;
    }
  }
  if (name == null) return reference ?? (feature.isLift ? 'Lift' : 'Piste');
  if (reference == null || name.toLowerCase() == reference.toLowerCase()) {
    return name;
  }
  return '$name · $reference';
}

class SkiMapFeatureCallout extends StatelessWidget {
  const SkiMapFeatureCallout({
    super.key,
    required this.feature,
    required this.region,
    required this.typeLabel,
    required this.color,
    required this.onClose,
  });

  final SkiMapFeature feature;
  final String region;
  final String typeLabel;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    const distance = Distance();
    var lengthMeters = 0.0;
    for (final segment in feature.segments) {
      for (var index = 1; index < segment.length; index++) {
        lengthMeters += distance(segment[index - 1], segment[index]);
      }
    }
    final cleanRegion = _cleanLabel(region, featureId: feature.id);
    final cleanType =
        _cleanLabel(typeLabel, featureId: feature.id) ??
        (feature.isLift ? 'Lift' : 'Piste');
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 7, 10),
      decoration: BoxDecoration(
        color: SpacePalette.background.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SpacePalette.orange.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: SpacePalette.background.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            feature.isLift ? Icons.cable : Icons.downhill_skiing,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  skiMapCalloutTitle(feature),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SpacePalette.orange,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (cleanRegion != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    cleanRegion,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: SpacePalette.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  cleanType,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SpacePalette.muted,
                    fontSize: 10,
                  ),
                ),
                if (lengthMeters > 0)
                  Text(
                    lengthMeters >= 1000
                        ? '${(lengthMeters / 1000).toStringAsFixed(2)} km'
                        : '${lengthMeters.round()} m',
                    style: const TextStyle(
                      color: SpacePalette.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Clear selection',
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: const Icon(Icons.close, color: SpacePalette.muted, size: 18),
          ),
        ],
      ),
    );
  }
}
