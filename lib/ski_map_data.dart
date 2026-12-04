import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'package:latlong2/latlong.dart';

const double _samnaunLongitudeBoundary = 10.34;
const double _fragmentConnectionLimitMeters = 25;
const int _segmentDecimationThreshold = 120;
const int _segmentDecimationInterval = 3;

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

SkiMapDataset parseSkiMapGeoJson(String raw) {
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  final rawFeatures = decoded['features'];
  final features = rawFeatures is List ? rawFeatures : const <dynamic>[];
  final fragments = <SkiMapFragment>[];
  var pisteFragmentCount = 0;
  var liftFragmentCount = 0;

  for (var index = 0; index < features.length; index++) {
    final item = features[index];
    if (item is! Map<String, dynamic>) continue;
    final properties = item['properties'];
    if (properties is! Map<String, dynamic>) continue;

    final hasPiste = properties['piste:type'] != null;
    final hasLift = properties['aerialway'] != null;
    if (!hasPiste && !hasLift) continue;

    final geometry = item['geometry'];
    final segments = _extractLineSegments(
      geometry is Map<String, dynamic> ? geometry : null,
    );
    if (segments.isEmpty) continue;

    if (hasPiste) pisteFragmentCount++;
    if (hasLift) liftFragmentCount++;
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

  final groupedFeatures = groupSkiMapFragments(fragments);
  return SkiMapDataset(
    pisteCount: groupedFeatures.where((feature) => !feature.isLift).length,
    liftCount: groupedFeatures.where((feature) => feature.isLift).length,
    pisteFragmentCount: pisteFragmentCount,
    liftFragmentCount: liftFragmentCount,
    features: groupedFeatures,
  );
}

Future<SkiMapDataset> parseSkiMapGeoJsonInIsolate(String raw) =>
    Isolate.run(() => parseSkiMapGeoJson(raw));

List<List<LatLng>> _extractLineSegments(Map<String, dynamic>? geometry) {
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
    return _decimateSegment(points);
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
    final firstIsNumbered = firstNumber != null && RegExp(r'^\d').hasMatch(firstNumber);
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
      final numericOrder = BigInt.parse(firstToken).compareTo(
        BigInt.parse(secondToken),
      );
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

List<SkiMapFeature> groupSkiMapFragments(List<SkiMapFragment> fragments) {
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
  ].map((builder) => builder.build()).toList(growable: false);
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

  SkiMapFeature build() {
    final segments = <List<LatLng>>[];
    final segmentDifficulties = <String?>[];
    for (final fragment in fragments) {
      for (final segment in fragment.segments) {
        segments.add(segment);
        segmentDifficulties.add(fragment.difficulty);
      }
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
