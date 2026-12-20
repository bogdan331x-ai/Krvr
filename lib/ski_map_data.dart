import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const double _samnaunLongitudeBoundary = 10.34;
const double _fragmentConnectionLimitMeters = 25;
const int _segmentDecimationThreshold = 120;
const int _segmentDecimationInterval = 3;
const double _silvrettaConnectionMeters = 50;
const double _silvrettaSampleMeters = 20;
const double _latitudeMeters = 111320;
const double _longitudeMeters = 76000;
const LatLng _idalp = LatLng(46.9818, 10.3178);
final _silvrettaRefPattern = RegExp(
  r'^([1-9][0-9]?)[abc]?$',
  caseSensitive: false,
);
final _outsideSilvrettaArea = RegExp(
  r'\b(mathon|galtür|galtur|kappl|see)\b',
  caseSensitive: false,
);

class SkiMapDataset {
  const SkiMapDataset({
    required this.pisteCount,
    required this.liftCount,
    required this.pisteFragmentCount,
    required this.liftFragmentCount,
    required this.features,
  });

  final int pisteCount;
  final int liftCount;
  final int pisteFragmentCount;
  final int liftFragmentCount;
  final List<SkiMapFeature> features;
}

String? _mapFeatureNumberRef({
  required bool isLift,
  required String? ref,
  required String? pisteRef,
  required String? name,
}) {
  final candidates = isLift ? [ref] : [pisteRef, ref];
  for (final candidate in candidates) {
    final normalized = candidate?.trim();
    if (normalized != null && normalized.isNotEmpty) return normalized;
  }
  if (!isLift) {
    final namedNumber = name?.trim();
    if (namedNumber != null &&
        RegExp(r'^\d+[a-zA-Z]?(?:-\d+[a-zA-Z]?)?$').hasMatch(namedNumber)) {
      return namedNumber;
    }
  }
  return null;
}

SkiMapDataset parseSkiMapGeoJson(String raw, {bool silvrettaOnly = false}) {
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  final rawFeatures = decoded['features'];
  final features = rawFeatures is List ? rawFeatures : const <dynamic>[];
  final fragments = <SkiMapFragment>[];

  for (var index = 0; index < features.length; index++) {
    final item = features[index];
    if (item is! Map<String, dynamic>) continue;
    final properties = item['properties'];
    if (properties is! Map<String, dynamic>) continue;

    final hasPiste =
        properties['piste:type'] != null ||
        properties['route'] == 'ski' ||
        properties['sport'] == 'skiing' ||
        properties['site'] == 'piste' ||
        properties['piste'] != null;
    final hasLift = properties['aerialway'] != null;
    if (!hasPiste && !hasLift) continue;

    final geometry = item['geometry'];
    final segments = _extractLineSegments(
      geometry is Map<String, dynamic> ? geometry : null,
      decimate: !silvrettaOnly,
    );
    if (segments.isEmpty) continue;

    String? stringProperty(String key) => properties[key]?.toString();

    fragments.add(
      SkiMapFragment(
        id: item['id']?.toString() ?? '${index + 1}',
        name: stringProperty('name'),
        ref: stringProperty('ref'),
        pisteRef: stringProperty('piste:ref'),
        pisteType: stringProperty('piste:type'),
        difficulty: stringProperty('piste:difficulty'),
        aerialway: stringProperty('aerialway'),
        status: stringProperty('status'),
        sector: stringProperty('sector'),
        isLift: hasLift,
        segments: segments,
      ),
    );
  }

  final network = silvrettaOnly ? _silvrettaNetwork(fragments) : fragments;
  final retained = silvrettaOnly
      ? network.where((fragment) {
          if (fragment.isLift) return true;
          return fragment.pisteType?.trim().toLowerCase() == 'downhill' &&
              _officialSilvrettaRef(fragment) != null;
        }).toList()
      : network;
  final groupedFeatures = groupSkiMapFragments(
    retained,
    stitchSegments: silvrettaOnly,
  );
  return SkiMapDataset(
    pisteCount: groupedFeatures.where((feature) => !feature.isLift).length,
    liftCount: groupedFeatures.where((feature) => feature.isLift).length,
    pisteFragmentCount: retained.where((fragment) => !fragment.isLift).length,
    liftFragmentCount: retained.where((fragment) => fragment.isLift).length,
    features: groupedFeatures,
  );
}

Future<SkiMapDataset> parseSkiMapGeoJsonInIsolate(
  String raw, {
  bool silvrettaOnly = false,
}) => Isolate.run(() => parseSkiMapGeoJson(raw, silvrettaOnly: silvrettaOnly));

List<List<LatLng>> _extractLineSegments(
  Map<String, dynamic>? geometry, {
  required bool decimate,
}) {
  if (geometry == null) return [];
  final type = geometry['type'] as String?;
  final coordinates = geometry['coordinates'];
  if (coordinates is! List) return [];

  List<LatLng> extractPoints(List<dynamic> rawPoints) {
    final points = <LatLng>[];
    for (final coordinate in rawPoints) {
      if (coordinate is! List || coordinate.length < 2) continue;
      final longitude = (coordinate[0] as num?)?.toDouble();
      final latitude = (coordinate[1] as num?)?.toDouble();
      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        continue;
      }
      points.add(LatLng(latitude, longitude));
    }
    return decimate ? _decimateSegment(points) : points;
  }

  if (type == 'LineString') {
    final points = extractPoints(coordinates);
    return points.length >= 2 ? [points] : [];
  }
  if (type == 'MultiLineString') {
    final segments = <List<LatLng>>[];
    for (final line in coordinates) {
      if (line is! List) continue;
      final points = extractPoints(line);
      if (points.length >= 2) segments.add(points);
    }
    return segments;
  }
  if (type == 'Polygon') {
    final segments = <List<LatLng>>[];
    for (final ring in coordinates) {
      if (ring is! List) continue;
      final points = extractPoints(ring);
      if (points.length >= 2) segments.add(points);
    }
    return segments;
  }
  if (type == 'MultiPolygon') {
    final segments = <List<LatLng>>[];
    for (final polygon in coordinates) {
      if (polygon is! List) continue;
      for (final ring in polygon) {
        if (ring is! List) continue;
        final points = extractPoints(ring);
        if (points.length >= 2) segments.add(points);
      }
    }
    return segments;
  }
  return [];
}

List<LatLng> _decimateSegment(List<LatLng> points) {
  if (points.length <= _segmentDecimationThreshold) return points;
  final simplified = <LatLng>[];
  for (
    var index = 0;
    index < points.length - 1;
    index += _segmentDecimationInterval
  ) {
    simplified.add(points[index]);
  }
  simplified.add(points.last);
  return simplified;
}

class SkiMapFragment {
  const SkiMapFragment({
    required this.id,
    required this.name,
    required this.ref,
    required this.pisteRef,
    required this.pisteType,
    required this.difficulty,
    required this.aerialway,
    required this.status,
    this.sector,
    required this.isLift,
    required this.segments,
  });

  final String id;
  final String? name;
  final String? ref;
  final String? pisteRef;
  final String? pisteType;
  final String? difficulty;
  final String? aerialway;
  final String? status;
  final String? sector;
  final bool isLift;
  final List<List<LatLng>> segments;

  String? get numberRef => _mapFeatureNumberRef(
    isLift: isLift,
    ref: ref,
    pisteRef: pisteRef,
    name: name,
  );
}

class SkiMapFeature {
  const SkiMapFeature({
    required this.id,
    required this.name,
    required this.ref,
    required this.pisteRef,
    required this.pisteType,
    required this.difficulty,
    required this.segmentDifficulties,
    required this.aerialway,
    required this.status,
    required this.isLift,
    required this.sector,
    required this.segments,
  });

  final String id;
  final String? name;
  final String? ref;
  final String? pisteRef;
  final String? pisteType;
  final String? difficulty;
  final List<String?> segmentDifficulties;
  final String? aerialway;
  final String status;
  final bool isLift;
  final String sector;
  final List<List<LatLng>> segments;

  String? get numberRef => _mapFeatureNumberRef(
    isLift: isLift,
    ref: ref,
    pisteRef: pisteRef,
    name: name,
  );
}

class _NetworkLine {
  const _NetworkLine(this.fragmentIndex, this.points);
  final int fragmentIndex;
  final List<LatLng> points;
}

class _NetworkSample {
  const _NetworkSample(this.line, this.x, this.y);
  final int line;
  final double x;
  final double y;
}

String? _officialSilvrettaRef(SkiMapFragment fragment) {
  final pisteRef = fragment.pisteRef?.trim();
  final ref = pisteRef != null && pisteRef.isNotEmpty
      ? pisteRef
      : fragment.ref?.trim();
  if (ref == null) return null;
  final match = _silvrettaRefPattern.firstMatch(ref);
  if (match == null || int.parse(match.group(1)!) > 81) return null;
  return ref.toLowerCase();
}

List<SkiMapFragment> _silvrettaNetwork(List<SkiMapFragment> fragments) {
  final lines = <_NetworkLine>[];
  for (var index = 0; index < fragments.length; index++) {
    final fragment = fragments[index];
    if (_outsideSilvrettaArea.hasMatch(fragment.name ?? '') ||
        _outsideSilvrettaArea.hasMatch(fragment.sector ?? '')) {
      continue;
    }
    for (final segment in fragment.segments) {
      final intersectsBounds =
          segment.map((p) => p.latitude).reduce(math.min) <= 47.03 &&
          segment.map((p) => p.latitude).reduce(math.max) >= 46.92 &&
          segment.map((p) => p.longitude).reduce(math.min) <= 10.39 &&
          segment.map((p) => p.longitude).reduce(math.max) >= 10.22;
      if (!intersectsBounds || _nearMathon(segment)) continue;
      lines.add(_NetworkLine(index, segment));
    }
  }
  if (lines.isEmpty) {
    throw const FormatException('No Silvretta ski routes found.');
  }

  final parents = List<int>.generate(lines.length, (index) => index);
  int root(int index) {
    while (parents[index] != index) {
      parents[index] = parents[parents[index]];
      index = parents[index];
    }
    return index;
  }

  final grid = <(int, int), List<_NetworkSample>>{};
  var nearestAnchorDistance = double.infinity;
  var anchorLine = -1;
  final anchorX = _idalp.longitude * _longitudeMeters;
  final anchorY = _idalp.latitude * _latitudeMeters;
  final maxDistanceSquared =
      _silvrettaConnectionMeters * _silvrettaConnectionMeters;
  for (var index = 0; index < lines.length; index++) {
    final points = lines[index].points;
    for (var pointIndex = 1; pointIndex < points.length; pointIndex++) {
      final a = points[pointIndex - 1];
      final b = points[pointIndex];
      final ax = a.longitude * _longitudeMeters;
      final ay = a.latitude * _latitudeMeters;
      final dx = (b.longitude - a.longitude) * _longitudeMeters;
      final dy = (b.latitude - a.latitude) * _latitudeMeters;
      final steps = math.max(
        1,
        (math.sqrt(dx * dx + dy * dy) / _silvrettaSampleMeters).ceil(),
      );
      for (var step = 0; step <= steps; step++) {
        final x = ax + dx * step / steps;
        final y = ay + dy * step / steps;
        final anchorDistance =
            (x - anchorX) * (x - anchorX) + (y - anchorY) * (y - anchorY);
        if (anchorDistance < nearestAnchorDistance) {
          nearestAnchorDistance = anchorDistance;
          anchorLine = index;
        }
        final cellX = (x / _silvrettaConnectionMeters).floor();
        final cellY = (y / _silvrettaConnectionMeters).floor();
        for (var offsetX = -1; offsetX <= 1; offsetX++) {
          for (var offsetY = -1; offsetY <= 1; offsetY++) {
            for (final sample
                in grid[(cellX + offsetX, cellY + offsetY)] ??
                    const <_NetworkSample>[]) {
              if (sample.line == index) continue;
              final deltaX = sample.x - x;
              final deltaY = sample.y - y;
              if (deltaX * deltaX + deltaY * deltaY <= maxDistanceSquared) {
                parents[root(index)] = root(sample.line);
              }
            }
          }
        }
        grid
            .putIfAbsent((cellX, cellY), () => [])
            .add(_NetworkSample(index, x, y));
      }
    }
  }
  if (anchorLine < 0 || nearestAnchorDistance > 1000 * 1000) {
    throw const FormatException('No ski network found near Idalp.');
  }
  final anchorRoot = root(anchorLine);
  final kept = <int, List<List<LatLng>>>{};
  for (var index = 0; index < lines.length; index++) {
    if (root(index) == anchorRoot) {
      kept
          .putIfAbsent(lines[index].fragmentIndex, () => [])
          .add(lines[index].points);
    }
  }
  return [
    for (final entry in kept.entries)
      SkiMapFragment(
        id: fragments[entry.key].id,
        name: fragments[entry.key].name,
        ref: fragments[entry.key].ref,
        pisteRef: fragments[entry.key].pisteRef,
        pisteType: fragments[entry.key].pisteType,
        difficulty: fragments[entry.key].difficulty,
        aerialway: fragments[entry.key].aerialway,
        status: fragments[entry.key].status,
        sector: fragments[entry.key].sector,
        isLift: fragments[entry.key].isLift,
        segments: entry.value,
      ),
  ];
}

bool _nearMathon(List<LatLng> points) {
  const centerX = 10.2452 * _longitudeMeters;
  const centerY = 46.9888 * _latitudeMeters;
  for (var index = 1; index < points.length; index++) {
    final a = points[index - 1];
    final b = points[index];
    final ax = a.longitude * _longitudeMeters;
    final ay = a.latitude * _latitudeMeters;
    final dx = (b.longitude - a.longitude) * _longitudeMeters;
    final dy = (b.latitude - a.latitude) * _latitudeMeters;
    final lengthSquared = dx * dx + dy * dy;
    final fraction = lengthSquared == 0
        ? 0.0
        : (((centerX - ax) * dx + (centerY - ay) * dy) / lengthSquared).clamp(
            0.0,
            1.0,
          );
    final x = ax + fraction * dx - centerX;
    final y = ay + fraction * dy - centerY;
    if (x * x + y * y <= 700 * 700) return true;
  }
  return false;
}

class _PisteSegment {
  _PisteSegment(this.points, this.difficulty);
  final List<LatLng> points;
  final String? difficulty;
}

List<_PisteSegment> _stitchPisteSegments(
  List<List<LatLng>> segments,
  List<String?> difficulties,
) {
  final seenEdges = <String>{};
  final result = <_PisteSegment>[];
  String pointKey(LatLng point) => '${point.latitude},${point.longitude}';
  for (var index = 0; index < segments.length; index++) {
    final segment = segments[index];
    var pending = <LatLng>[];
    void flush() {
      if (pending.length >= 2) {
        result.add(_PisteSegment(pending, difficulties[index]));
      }
      pending = [];
    }

    for (var pointIndex = 1; pointIndex < segment.length; pointIndex++) {
      final first = segment[pointIndex - 1];
      final second = segment[pointIndex];
      final a = pointKey(first);
      final b = pointKey(second);
      if (a == b) continue;
      final edge = a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';
      if (!seenEdges.add(edge)) {
        flush();
        continue;
      }
      if (pending.isEmpty) pending.add(first);
      pending.add(second);
    }
    flush();
  }
  while (true) {
    var bestDistance = _silvrettaConnectionMeters;
    int? firstIndex;
    int? secondIndex;
    var reverseFirst = false;
    var reverseSecond = false;
    for (var i = 0; i < result.length; i++) {
      for (var j = i + 1; j < result.length; j++) {
        if (result[i].difficulty?.toLowerCase() !=
            result[j].difficulty?.toLowerCase()) {
          continue;
        }
        for (final firstReversed in [false, true]) {
          for (final secondReversed in [false, true]) {
            final first = firstReversed
                ? result[i].points.first
                : result[i].points.last;
            final second = secondReversed
                ? result[j].points.last
                : result[j].points.first;
            final distance = const Distance(roundResult: false)
                .as(LengthUnit.Meter, first, second);
            if (distance < bestDistance) {
              bestDistance = distance;
              firstIndex = i;
              secondIndex = j;
              reverseFirst = firstReversed;
              reverseSecond = secondReversed;
            }
          }
        }
      }
    }
    if (firstIndex == null || secondIndex == null) break;
    final first = result[firstIndex];
    final second = result[secondIndex];
    final a = reverseFirst ? first.points.reversed.toList() : first.points;
    final b = reverseSecond ? second.points.reversed.toList() : second.points;
    result[firstIndex] = _PisteSegment([
      ...a,
      ...b.skip(a.last == b.first ? 1 : 0),
    ], first.difficulty);
    result.removeAt(secondIndex);
  }
  final candidates = <(double, int, bool, int, bool)>[];
  final occupied = <(int, bool)>{};
  for (var i = 0; i < result.length; i++) {
    for (var j = i + 1; j < result.length; j++) {
      for (final firstEnd in [false, true]) {
        for (final secondEnd in [false, true]) {
          final first = firstEnd
              ? result[i].points.last
              : result[i].points.first;
          final second = secondEnd
              ? result[j].points.last
              : result[j].points.first;
          final distance = const Distance(roundResult: false)
              .as(LengthUnit.Meter, first, second);
          if (distance <= 1) {
            occupied.add((i, firstEnd));
            occupied.add((j, secondEnd));
          } else if (distance < _silvrettaConnectionMeters &&
              result[i].difficulty?.toLowerCase() !=
                  result[j].difficulty?.toLowerCase()) {
            candidates.add((distance, i, firstEnd, j, secondEnd));
          }
        }
      }
    }
  }
  candidates.sort((a, b) => a.$1.compareTo(b.$1));
  for (final candidate in candidates) {
    final firstEnd = (candidate.$2, candidate.$3);
    final secondEnd = (candidate.$4, candidate.$5);
    if (occupied.contains(firstEnd) || occupied.contains(secondEnd)) continue;
    occupied.add(firstEnd);
    occupied.add(secondEnd);
    final first = result[candidate.$2];
    final second = result[candidate.$4];
    result.add(
      _PisteSegment([
        candidate.$3 ? first.points.last : first.points.first,
        candidate.$5 ? second.points.last : second.points.first,
      ], first.difficulty),
    );
  }
  return result;
}

LatLng? skiMapLabelPosition(SkiMapFeature feature) {
  if (feature.segments.isEmpty) return null;
  final distance = const Distance(roundResult: false);
  List<LatLng>? longest;
  var longestLength = 0.0;
  for (final segment in feature.segments) {
    var length = 0.0;
    for (var i = 1; i < segment.length; i++) {
      length += distance.as(LengthUnit.Meter, segment[i - 1], segment[i]);
    }
    if (length > longestLength) {
      longestLength = length;
      longest = segment;
    }
  }
  if (longest == null) return feature.segments.first.first;
  var covered = 0.0;
  for (var i = 1; i < longest.length; i++) {
    final start = longest[i - 1];
    final end = longest[i];
    final length = distance.as(LengthUnit.Meter, start, end);
    if (covered + length >= longestLength / 2 && length > 0) {
      final fraction = (longestLength / 2 - covered) / length;
      return LatLng(
        start.latitude + (end.latitude - start.latitude) * fraction,
        start.longitude + (end.longitude - start.longitude) * fraction,
      );
    }
    covered += length;
  }
  return longest.last;
}

List<SkiMapFeature> sortSkiMapFeatures(Iterable<SkiMapFeature> features) {
  final sorted = List<SkiMapFeature>.of(features);
  sorted.sort(_compareSkiMapFeatures);
  return sorted;
}

int _compareSkiMapFeatures(SkiMapFeature first, SkiMapFeature second) {
  if (first.isLift != second.isLift) return first.isLift ? 1 : -1;

  final firstNumber = first.numberRef;
  final secondNumber = second.numberRef;
  if (!first.isLift) {
    final firstIsNumbered =
        firstNumber != null && RegExp(r'^\d').hasMatch(firstNumber);
    final secondIsNumbered =
        secondNumber != null && RegExp(r'^\d').hasMatch(secondNumber);
    if (firstIsNumbered != secondIsNumbered) return firstIsNumbered ? -1 : 1;
    if (firstIsNumbered && secondIsNumbered) {
      final numberOrder = _compareNatural(firstNumber, secondNumber);
      if (numberOrder != 0) return numberOrder;
    }
  } else if (firstNumber != null && secondNumber != null) {
    final numberOrder = _compareNatural(firstNumber, secondNumber);
    if (numberOrder != 0) return numberOrder;
  } else if (firstNumber != null || secondNumber != null) {
    return firstNumber != null ? -1 : 1;
  }

  final firstLabel = first.name?.trim().isNotEmpty == true
      ? first.name!
      : firstNumber ?? first.id;
  final secondLabel = second.name?.trim().isNotEmpty == true
      ? second.name!
      : secondNumber ?? second.id;
  final nameOrder = _compareNatural(firstLabel, secondLabel);
  return nameOrder != 0 ? nameOrder : first.id.compareTo(second.id);
}

int _compareNatural(String first, String second) {
  final tokenPattern = RegExp(r'\d+|\D+');
  final firstTokens = tokenPattern.allMatches(first.toLowerCase()).toList();
  final secondTokens = tokenPattern.allMatches(second.toLowerCase()).toList();
  final commonLength = firstTokens.length < secondTokens.length
      ? firstTokens.length
      : secondTokens.length;

  for (var index = 0; index < commonLength; index++) {
    final firstToken = firstTokens[index].group(0)!;
    final secondToken = secondTokens[index].group(0)!;
    final firstIsNumber = RegExp(r'^\d+$').hasMatch(firstToken);
    final secondIsNumber = RegExp(r'^\d+$').hasMatch(secondToken);
    if (firstIsNumber && secondIsNumber) {
      final numericOrder = BigInt.parse(firstToken)
          .compareTo(BigInt.parse(secondToken));
      if (numericOrder != 0) return numericOrder;
      final lengthOrder = firstToken.length.compareTo(secondToken.length);
      if (lengthOrder != 0) return lengthOrder;
    } else {
      final tokenOrder = firstToken.compareTo(secondToken);
      if (tokenOrder != 0) return tokenOrder;
    }
  }
  return firstTokens.length.compareTo(secondTokens.length);
}

String resolveAdjacentSegmentDifficulty(
  List<SkiMapFeature> features,
  String? difficulty,
  LatLng first,
  LatLng last,
) {
  final normalized = difficulty?.trim().toLowerCase();
  if (normalized != null &&
      normalized.isNotEmpty &&
      normalized != 'unknown' &&
      normalized != 'not reported') {
    if (const {'black', 'expert', 'severe', 'noir', 'xs', 'double black',
        'advanced', 'freeride', 'hard', 'difficult'}
        .contains(normalized)) {
      return 'black';
    }
    return difficulty!;
  }
  var easy = 0;
  var red = 0;
  var black = 0;
  const distance = Distance();
  for (final feature in features) {
    if (feature.isLift) continue;
    for (var segmentIndex = 0;
        segmentIndex < feature.segments.length;
        segmentIndex++) {
      final segment = feature.segments[segmentIndex];
      if (segment.isEmpty) continue;
      final touches = [
        segment.first,
        segment.last,
      ].any((point) =>
          distance(first, point) <= 25 || distance(last, point) <= 25);
      if (!touches) continue;
      if (segment.first.latitude == first.latitude &&
          segment.first.longitude == first.longitude &&
          segment.last.latitude == last.latitude &&
          segment.last.longitude == last.longitude) {
        continue;
      }
      final adjacent = segmentIndex < feature.segmentDifficulties.length
          ? feature.segmentDifficulties[segmentIndex] ?? feature.difficulty
          : feature.difficulty;
      switch (adjacent?.trim().toLowerCase()) {
        case 'easy':
        case 'novice':
        case 'beginner':
          easy++;
        case 'black':
        case 'expert':
        case 'severe':
        case 'noir':
        case 'xs':
        case 'double black':
        case 'advanced':
        case 'freeride':
        case 'hard':
        case 'difficult':
          black++;
        case 'intermediate':
          red++;
        default:
          break;
      }
    }
  }
  if (black > 0 && black >= red && black >= easy) return 'black';
  if (easy == red) return 'intermediate';
  return easy > red ? 'easy' : 'intermediate';
}

List<SkiMapFeature> groupSkiMapFragments(
  List<SkiMapFragment> fragments, {
  bool stitchSegments = false,
}) {
  final numberedPistes = <String, _SkiMapFeatureBuilder>{};
  final numberedLifts = <String, _SkiMapFeatureBuilder>{};
  final namedUnnumberedPistes = <String, _SkiMapFeatureBuilder>{};
  final unnamedPistes = <SkiMapFragment>[];

  for (final fragment in fragments) {
    final numberRef = fragment.numberRef;
    if (numberRef != null) {
      final groups = fragment.isLift ? numberedLifts : numberedPistes;
      final key = numberRef.toLowerCase();
      groups
          .putIfAbsent(
            key,
            () => _SkiMapFeatureBuilder(
              id: '${fragment.isLift ? 'lift' : 'piste'}:$key',
              isLift: fragment.isLift,
            ),
          )
          .add(fragment);
    } else if (fragment.isLift) {
      numberedLifts
          .putIfAbsent(
            fragment.id,
            () =>
                _SkiMapFeatureBuilder(id: 'lift:${fragment.id}', isLift: true),
          )
          .add(fragment);
    } else {
      final name = fragment.name?.trim();
      if (name != null && name.isNotEmpty) {
        final key = '${fragment.pisteType ?? 'piste'}:${name.toLowerCase()}';
        namedUnnumberedPistes
            .putIfAbsent(
              key,
              () => _SkiMapFeatureBuilder(id: 'piste-name:$key', isLift: false),
            )
            .add(fragment);
      } else {
        unnamedPistes.add(fragment);
      }
    }
  }

  if (stitchSegments) {
    final attachedNames = <String>[];
    for (final entry in namedUnnumberedPistes.entries) {
      final name = entry.value.fragments.first.name!.trim().toLowerCase();
      final matches = numberedPistes.values
          .where(
            (route) =>
                (route.pisteType == null ||
                    entry.value.pisteType == null ||
                    route.pisteType == entry.value.pisteType) &&
                route.fragments.any(
                  (fragment) => fragment.name?.trim().toLowerCase() == name,
                ),
          )
          .toList();
      if (matches.length == 1) {
        matches.single.addAll(entry.value.fragments);
        attachedNames.add(entry.key);
      }
    }
    for (final name in attachedNames) {
      namedUnnumberedPistes.remove(name);
    }
  }

  final connectedPisteGroups = _connectedComponents(unnamedPistes);
  final standalonePistes = <_SkiMapFeatureBuilder>[];
  for (final component in connectedPisteGroups) {
    final matchingRoutes = numberedPistes.values.where(
      (route) => _componentTouchesRoute(component, route),
    );
    final matches = matchingRoutes.toList(growable: false);
    if (matches.length == 1) {
      matches.single.addAll(component);
    } else {
      final firstId = component.first.id;
      standalonePistes.add(
        _SkiMapFeatureBuilder(id: 'piste-segment:$firstId', isLift: false)
          ..addAll(component),
      );
    }
  }

  return [
        ...numberedPistes.values,
        ...namedUnnumberedPistes.values,
        ...standalonePistes,
        ...numberedLifts.values,
      ]
      .map((builder) => builder.build(stitchSegments: stitchSegments))
      .toList(growable: false);
}

List<List<SkiMapFragment>> _connectedComponents(
  List<SkiMapFragment> fragments,
) {
  final visited = List<bool>.filled(fragments.length, false);
  final components = <List<SkiMapFragment>>[];

  for (var start = 0; start < fragments.length; start++) {
    if (visited[start]) continue;
    visited[start] = true;
    final component = <SkiMapFragment>[];
    final pending = Queue<int>()..add(start);

    while (pending.isNotEmpty) {
      final currentIndex = pending.removeFirst();
      final current = fragments[currentIndex];
      component.add(current);
      for (
        var candidateIndex = 0;
        candidateIndex < fragments.length;
        candidateIndex++
      ) {
        if (visited[candidateIndex]) continue;
        if (_fragmentsConnect(current, fragments[candidateIndex])) {
          visited[candidateIndex] = true;
          pending.add(candidateIndex);
        }
      }
    }
    components.add(component);
  }
  return components;
}

bool _fragmentsConnect(SkiMapFragment first, SkiMapFragment second) {
  if (first.pisteType != second.pisteType) return false;
  return _endpoints(first).any(
    (firstPoint) => _endpoints(second).any(
      (secondPoint) =>
          const Distance().as(LengthUnit.Meter, firstPoint, secondPoint) <=
          _fragmentConnectionLimitMeters,
    ),
  );
}

bool _componentTouchesRoute(
  List<SkiMapFragment> component,
  _SkiMapFeatureBuilder route,
) {
  for (final fragment in component) {
    if (route.pisteType != null &&
        fragment.pisteType != null &&
        fragment.pisteType != route.pisteType) {
      continue;
    }
    for (final fragmentPoint in _endpoints(fragment)) {
      for (final routePoint in route.endpoints) {
        if (const Distance().as(LengthUnit.Meter, fragmentPoint, routePoint) <=
            _fragmentConnectionLimitMeters) {
          return true;
        }
      }
    }
  }
  return false;
}

Iterable<LatLng> _endpoints(SkiMapFragment fragment) sync* {
  for (final segment in fragment.segments) {
    if (segment.isEmpty) continue;
    yield segment.first;
    if (segment.length > 1) yield segment.last;
  }
}

class _SkiMapFeatureBuilder {
  _SkiMapFeatureBuilder({required this.id, required this.isLift});

  final String id;
  final bool isLift;
  final List<SkiMapFragment> fragments = [];

  void add(SkiMapFragment fragment) => fragments.add(fragment);

  void addAll(Iterable<SkiMapFragment> values) => fragments.addAll(values);

  String? get pisteType =>
      _firstValue(fragments.map((fragment) => fragment.pisteType));

  Iterable<LatLng> get endpoints => fragments.expand(_endpoints);

  SkiMapFeature build({required bool stitchSegments}) {
    var segments = <List<LatLng>>[];
    var segmentDifficulties = <String?>[];
    for (final fragment in fragments) {
      for (final segment in fragment.segments) {
        segments.add(segment);
        segmentDifficulties.add(fragment.difficulty);
      }
    }
    if (stitchSegments && !isLift) {
      final stitched = _stitchPisteSegments(segments, segmentDifficulties);
      segments = stitched.map((segment) => segment.points).toList();
      segmentDifficulties = stitched
          .map((segment) => segment.difficulty)
          .toList();
    } else if (stitchSegments) {
      segments = segments.map(_decimateSegment).toList();
    }

    var westOfSamnaun = false;
    var eastOfIschgl = false;
    for (final point in segments.expand((segment) => segment)) {
      if (point.longitude < _samnaunLongitudeBoundary) {
        westOfSamnaun = true;
      } else {
        eastOfIschgl = true;
      }
    }
    final sector =
        _firstValue(fragments.map((fragment) => fragment.sector)) ??
        switch ((westOfSamnaun, eastOfIschgl)) {
          (true, true) => 'Ischgl–Samnaun',
          (false, true) => 'Samnaun',
          _ => 'Ischgl',
        };

    return SkiMapFeature(
      id: id,
      name: _firstValue(fragments.map((fragment) => fragment.name)),
      ref: _firstValue(fragments.map((fragment) => fragment.ref)),
      pisteRef: _firstValue(fragments.map((fragment) => fragment.pisteRef)),
      pisteType: pisteType,
      difficulty: _mostCommon(fragments.map((fragment) => fragment.difficulty)),
      segmentDifficulties: segmentDifficulties,
      aerialway: _firstValue(fragments.map((fragment) => fragment.aerialway)),
      status:
          _firstValue(fragments.map((fragment) => fragment.status)) ??
          'Not reported',
      isLift: isLift,
      sector: sector,
      segments: segments,
    );
  }

  static String? _firstValue(Iterable<String?> values) {
    for (final value in values) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  static String? _mostCommon(Iterable<String?> values) {
    final counts = <String, int>{};
    for (final value in values) {
      final normalized = value?.trim().toLowerCase();
      if (normalized != null && normalized.isNotEmpty) {
        counts.update(normalized, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((first, second) {
      return second.value > first.value ? second : first;
    }).key;
  }
}
