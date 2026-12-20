import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_application_ski/ski_map_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads and groups the Ischgl and Samnaun sectors', () async {
    final raw = await rootBundle.loadString(
      'assets/data/ischgl_slopes.geojson',
    );
    final dataset = await parseSkiMapGeoJsonInIsolate(raw, silvrettaOnly: true);
    final pistes = dataset.features.where((feature) => !feature.isLift);
    final lifts = dataset.features.where((feature) => feature.isLift);

    expect(dataset.pisteFragmentCount, greaterThan(dataset.pisteCount));
    expect(dataset.liftFragmentCount, greaterThanOrEqualTo(40));
    expect(dataset.pisteCount, 77);
    final refs = pistes
        .map((feature) => feature.numberRef!.toLowerCase())
        .toList();
    expect(refs.toSet(), hasLength(dataset.pisteCount));
    final validRef = RegExp(r'^([1-9][0-9]?)[abc]?$', caseSensitive: false);
    for (final feature in pistes) {
      expect(feature.pisteType, 'downhill');
      final match = validRef.firstMatch(feature.numberRef!);
      expect(match, isNotNull);
      expect(int.parse(match!.group(1)!), lessThanOrEqualTo(81));
    }
    expect(pistes.any((feature) => feature.sector == 'Ischgl'), isTrue);
    expect(pistes.any((feature) => feature.sector.contains('Samnaun')), isTrue);
    expect(lifts.any((feature) => feature.sector.contains('Samnaun')), isTrue);
    expect(
      lifts.map((feature) => feature.numberRef),
      containsAll(['A1', 'D1', 'E5', 'N6', 'L2']),
    );
    expect(pistes.any((feature) => feature.numberRef == '60'), isTrue);
    expect(
      dataset.features.any(
        (feature) =>
            (feature.name ?? '').toLowerCase().contains('mathon') ||
            feature.name == 'Edelweiss',
      ),
      isFalse,
    );
    final collection = jsonDecode(raw) as Map<String, dynamic>;
    final sourceFeatures = (collection['features'] as List).cast<Map>();
    final sourceIds = sourceFeatures.map((feature) => feature['id']).toSet();
    expect(
      sourceIds,
      containsAll([
        'way/22995152',
        'way/26385251',
        'way/245326282',
        'way/1547810965',
      ]),
    );
    final points = dataset.features.expand(
      (feature) => feature.segments.expand((segment) => segment),
    );
    expect(points.any((point) => point.latitude < 46.925), isTrue);
    expect(points.any((point) => point.latitude > 47.0), isTrue);
    expect(points.any((point) => point.longitude < 10.29), isTrue);
    expect(points.any((point) => point.longitude > 10.37), isTrue);
  });

  test(
    'Silvretta counts only unique explicitly referenced downhill pistes',
    () {
      Map<String, Object> feature(
        String id, {
        String? ref,
        String? pisteRef,
        String? name,
        String type = 'downhill',
        double latitude = 46.9818,
        String? aerialway,
      }) => {
        'id': id,
        'properties': {
          if (aerialway == null) 'piste:type': type,
          'ref': ?ref,
          'piste:ref': ?pisteRef,
          'name': ?name,
          'aerialway': ?aerialway,
        },
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [10.317, latitude],
            [10.319, latitude],
          ],
        },
      };
      final dataset = parseSkiMapGeoJson(
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            feature('way/1', ref: '1a'),
            feature('relation/1', ref: '1A'),
            feature('way/2', ref: '1'),
            feature('way/3', pisteRef: '14c'),
            feature('way/4', ref: '81'),
            feature('way/5', ref: '0'),
            feature('way/6', ref: '82'),
            feature('way/7', ref: '1d'),
            feature('way/8', ref: '01'),
            feature('way/9', ref: '1a;2'),
            feature('way/10', name: '1a', latitude: 46.9819),
            feature('way/11', ref: '8', type: 'nordic'),
            feature('way/12', ref: '14', pisteRef: '82'),
            feature('way/13', ref: '20', name: 'Kappl'),
            feature('way/14', ref: '21', name: 'See'),
            feature('way/15', ref: '22', name: 'Galtür'),
            feature('way/lift', ref: 'A1', aerialway: 'gondola'),
          ],
        }),
        silvrettaOnly: true,
      );
      final pistes = dataset.features
          .where((feature) => !feature.isLift)
          .toList();
      expect(dataset.pisteCount, 4);
      expect(
        pistes.map((feature) => feature.numberRef!.toLowerCase()).toSet(),
        {'1', '1a', '14c', '81'},
      );
      final oneA = pistes.singleWhere(
        (feature) => feature.numberRef!.toLowerCase() == '1a',
      );
      expect(oneA.segments, hasLength(1));
      expect(
        oneA.segments.single.every((point) => point.latitude == 46.9818),
        isTrue,
      );
      expect(dataset.liftCount, 1);
    },
  );

  test(
    'stitches close same-difficulty segments and removes duplicate edges',
    () {
      final grouped = groupSkiMapFragments([
        _fragment(
          id: 'way/1',
          ref: '12',
          segment: const [LatLng(46.9818, 10.317), LatLng(46.982, 10.317)],
        ),
        _fragment(
          id: 'relation/1',
          ref: '12',
          segment: const [LatLng(46.982, 10.317), LatLng(46.9818, 10.317)],
        ),
        _fragment(
          id: 'way/2',
          ref: '12',
          segment: const [LatLng(46.9824, 10.317), LatLng(46.9822, 10.317)],
        ),
        _fragment(
          id: 'way/3',
          ref: '12',
          difficulty: 'advanced',
          segment: const [LatLng(46.9824, 10.317), LatLng(46.9826, 10.317)],
        ),
        _fragment(
          id: 'way/4',
          ref: '12',
          segment: const [LatLng(46.99, 10.317), LatLng(46.991, 10.317)],
        ),
      ], stitchSegments: true);
      final route = grouped.single;
      expect(route.segments, hasLength(3));
      final intermediate =
          route.segments[route.segmentDifficulties.indexOf('intermediate')];
      expect(intermediate, hasLength(4));
      expect(intermediate.first, const LatLng(46.9818, 10.317));
      expect(intermediate.last, const LatLng(46.9824, 10.317));
      expect(route.segmentDifficulties, contains('advanced'));
      expect(skiMapLabelPosition(route), isNotNull);
    },
  );

  test('bridges nearby difficulty changes but not gaps over 50 metres', () {
    final feature = groupSkiMapFragments([
      _fragment(
        id: 'way/1',
        ref: '7',
        segment: const [LatLng(46.981, 10.317), LatLng(46.982, 10.317)],
      ),
      _fragment(
        id: 'way/2',
        ref: '7',
        difficulty: 'advanced',
        segment: const [LatLng(46.98242, 10.317), LatLng(46.9826, 10.317)],
      ),
      _fragment(
        id: 'way/3',
        ref: '7',
        difficulty: 'advanced',
        segment: const [LatLng(46.9832, 10.317), LatLng(46.9834, 10.317)],
      ),
    ], stitchSegments: true).single;
    expect(feature.segments, hasLength(4));
    final bridge = feature.segments.last;
    expect(bridge, const [LatLng(46.982, 10.317), LatLng(46.98242, 10.317)]);
    expect(feature.segmentDifficulties.last, 'intermediate');
  });

  test('joins gaps just below 50 metres but not gaps just above', () {
    const latitude = 46.982;
    final near = latitude + 49.8 / 111195;
    final nearEnd = near + 0.0001;
    final far = nearEnd + 50.2 / 111195;
    final feature = groupSkiMapFragments([
      _fragment(
        id: 'way/a',
        ref: '8',
        segment: [const LatLng(46.981, 10.317), const LatLng(latitude, 10.317)],
      ),
      _fragment(
        id: 'way/b',
        ref: '8',
        segment: [LatLng(near, 10.317), LatLng(nearEnd, 10.317)],
      ),
      _fragment(
        id: 'way/c',
        ref: '8',
        segment: [LatLng(far, 10.317), LatLng(far + 0.0001, 10.317)],
      ),
    ], stitchSegments: true).single;
    expect(feature.segments, hasLength(2));
    expect(
      feature.segments.any(
        (segment) =>
            segment.contains(LatLng(near, 10.317)) &&
            segment.contains(const LatLng(latitude, 10.317)),
      ),
      isTrue,
    );
  });

  test(
    'removes partial way and relation overlap without losing the extension',
    () {
      const a = LatLng(46.981, 10.317);
      const b = LatLng(46.9812, 10.317);
      const c = LatLng(46.9814, 10.317);
      const d = LatLng(46.9816, 10.317);
      final feature = groupSkiMapFragments([
        _fragment(id: 'way/1', ref: '1a', segment: const [a, b, c]),
        _fragment(id: 'relation/1', ref: '1a', segment: const [b, c, d]),
      ], stitchSegments: true).single;
      expect(feature.segments, [
        const [a, b, c, d],
      ]);
    },
  );

  test(
    'filters Mathon and isolated relation members from the Idalp network',
    () {
      Map<String, Object> feature(
        String id,
        String ref,
        List<List<List<double>>> lines, {
        String? name,
      }) => {
        'id': id,
        'properties': {'piste:type': 'downhill', 'ref': ref, 'name': ?name},
        'geometry': {'type': 'MultiLineString', 'coordinates': lines},
      };
      final dataset = parseSkiMapGeoJson(
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            feature('core', '1', [
              [
                [10.317, 46.9818],
                [10.319, 46.9818],
              ],
            ]),
            feature('relation', '2', [
              [
                [10.318, 46.982],
                [10.318, 46.983],
              ],
              [
                [10.36, 46.95],
                [10.361, 46.95],
              ],
            ]),
            feature('mathon', '3', [
              [
                [10.245, 46.9887],
                [10.245, 46.989],
              ],
            ], name: 'Mathon'),
            feature('outside', '4', [
              [
                [10.30, 46.90],
                [10.301, 46.90],
              ],
            ]),
          ],
        }),
        silvrettaOnly: true,
      );
      expect(
        dataset.features.map((feature) => feature.numberRef),
        containsAll(['1', '2']),
      );
      expect(dataset.features, hasLength(2));
      final relation = dataset.features.singleWhere(
        (feature) => feature.numberRef == '2',
      );
      expect(relation.segments, hasLength(1));
      expect(
        relation.segments.single.every((point) => point.longitude < 10.32),
        isTrue,
      );
    },
  );

  test('loads relation geometries for pistes and lifts', () {
    final data = parseSkiMapGeoJson(
      jsonEncode({
        'type': 'FeatureCollection',
        'features': [
          {
            'id': 'relation/1',
            'properties': {'piste:type': 'downhill', 'ref': '42'},
            'geometry': {
              'type': 'MultiLineString',
              'coordinates': [
                [
                  [10.37, 46.96],
                  [10.38, 46.97],
                ],
                [
                  [10.38, 46.97],
                  [10.39, 46.98],
                ],
              ],
            },
          },
          {
            'id': 'relation/2',
            'properties': {'aerialway': 'gondola', 'ref': 'G1'},
            'geometry': {
              'type': 'MultiLineString',
              'coordinates': [
                [
                  [10.35, 46.95],
                  [10.36, 46.96],
                ],
              ],
            },
          },
        ],
      }),
    );
    expect(data.pisteFragmentCount, 1);
    expect(data.liftFragmentCount, 1);
    expect(
      data.features.singleWhere((feature) => !feature.isLift).segments,
      hasLength(2),
    );
    expect(
      data.features.singleWhere((feature) => feature.isLift).aerialway,
      'gondola',
    );
  });

  test('accepts ski routes and polygon rings without optional metadata', () {
    final dataset = parseSkiMapGeoJson(
      jsonEncode({
        'type': 'FeatureCollection',
        'features': [
          {
            'id': 'sinaia-route',
            'properties': {'route': 'ski'},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [25.495, 45.359],
                  [25.497, 45.361],
                  [25.495, 45.359],
                ],
              ],
            },
          },
          {
            'id': 'furnica-variant',
            'properties': {
              'piste:type': 'freeride',
              'name': 'Furnica Variantă',
            },
            'geometry': {
              'type': 'MultiLineString',
              'coordinates': [
                [
                  [25.494, 45.358],
                  [25.496, 45.360],
                ],
              ],
            },
          },
        ],
      }),
    );

    expect(dataset.pisteFragmentCount, 2);
    expect(dataset.pisteCount, 2);
    expect(
      dataset.features.map((feature) => feature.name),
      contains('Furnica Variantă'),
    );
    expect(
      dataset.features
          .singleWhere((feature) => feature.segments.single.length == 3)
          .segments
          .single,
      hasLength(3),
    );
  });

  test(
    'loads mapped Sinaia pistes and lifts with correct coordinates',
    () async {
      final raw = await rootBundle.loadString(
        'assets/data/sinaia_slopes.geojson',
      );
      final dataset = await parseSkiMapGeoJsonInIsolate(raw);
      final pistes = dataset.features.where((feature) => !feature.isLift);
      final lifts = dataset.features.where((feature) => feature.isLift);
      final pisteNames = pistes.map((feature) => feature.name).toSet();
      final liftNames = lifts.map((feature) => feature.name).toSet();
      final allPoints = dataset.features.expand(
        (feature) => feature.segments.expand((segment) => segment),
      );

      expect(dataset.pisteCount, greaterThanOrEqualTo(20));
      expect(dataset.liftCount, greaterThanOrEqualTo(8));
      expect(
        dataset.features.every((feature) => feature.segments.isNotEmpty),
        isTrue,
      );
      expect(
        [
          'Valea Dorului 1',
          'Valea Dorului 2',
          'Valea Soarelui 1',
          'Valea Soarelui 2',
          'Carp',
          'Drumul de Vară',
        ].every(pisteNames.contains),
        isTrue,
      );
      expect(
        [
          'Telecabina Sinaia - Cota 1400',
          'Telegondola Sinaia',
          'Telescaun Valea Soarelui',
          'Telescaun Dorului',
        ].every(liftNames.contains),
        isTrue,
      );
      expect(
        dataset.features.every((feature) => feature.sector == 'Sinaia'),
        isTrue,
      );
      expect(
        allPoints.every((point) => point.latitude > 45 && point.latitude < 46),
        isTrue,
      );
      expect(
        allPoints.every(
          (point) => point.longitude > 25 && point.longitude < 26,
        ),
        isTrue,
      );
    },
  );

  test('groups piste fragments with the same official reference', () {
    final grouped = groupSkiMapFragments([
      _fragment(
        id: 'way/1',
        ref: '40',
        segment: const [LatLng(46.95, 10.28), LatLng(46.951, 10.281)],
      ),
      _fragment(
        id: 'way/2',
        ref: '40',
        segment: const [LatLng(46.96, 10.29), LatLng(46.961, 10.291)],
      ),
    ]);

    expect(grouped, hasLength(1));
    expect(grouped.single.ref, '40');
    expect(grouped.single.segments, hasLength(2));
    expect(grouped.single.sector, 'Ischgl');
  });

  test('sorts numbered pistes naturally before named pistes and lifts', () {
    final sorted = sortSkiMapFeatures([
      _mapFeature(id: 'lift-2', ref: 'L2', isLift: true, name: 'Lift 2'),
      _mapFeature(id: 'piste-10', ref: '10'),
      _mapFeature(id: 'piste-alpha', name: 'Alpine route'),
      _mapFeature(id: 'piste-run-10', name: 'Run 10'),
      _mapFeature(id: 'piste-run-2', name: 'Run 2'),
      _mapFeature(id: 'piste-2', ref: '2'),
      _mapFeature(id: 'piste-25', ref: '25'),
      _mapFeature(id: 'lift-1', ref: 'L1', isLift: true, name: 'Lift 1'),
      _mapFeature(id: 'piste-1', ref: '1'),
      _mapFeature(id: 'piste-7', ref: '7'),
      _mapFeature(id: 'piste-4', ref: '4'),
    ]);

    expect(sorted.map((feature) => feature.id), [
      'piste-1',
      'piste-2',
      'piste-4',
      'piste-7',
      'piste-10',
      'piste-25',
      'piste-alpha',
      'piste-run-2',
      'piste-run-10',
      'lift-1',
      'lift-2',
    ]);
  });

  test(
    'uses a numeric name to join an otherwise unreferenced piste fragment',
    () {
      final grouped = groupSkiMapFragments([
        _fragment(
          id: 'way/numbered',
          ref: '40',
          segment: const [LatLng(46.95, 10.28), LatLng(46.951, 10.281)],
        ),
        _fragment(
          id: 'way/named-number',
          name: '40',
          segment: const [LatLng(46.96, 10.29), LatLng(46.961, 10.291)],
        ),
      ]);

      expect(grouped, hasLength(1));
      expect(grouped.single.ref, '40');
      expect(grouped.single.name, '40');
    },
  );

  test(
    'attaches named unreferenced fragments only to an unambiguous route',
    () {
      final grouped = groupSkiMapFragments([
        _fragment(
          id: 'way/numbered',
          ref: '14',
          name: 'Alpine Run',
          segment: const [LatLng(46.98, 10.31), LatLng(46.981, 10.31)],
        ),
        _fragment(
          id: 'way/named',
          name: 'alpine run',
          segment: const [LatLng(46.981, 10.31), LatLng(46.982, 10.31)],
        ),
      ], stitchSegments: true);
      expect(grouped, hasLength(1));
      expect(grouped.single.numberRef, '14');
      expect(grouped.single.segments, hasLength(1));
      final ambiguous = groupSkiMapFragments([
        _fragment(
          id: 'way/numbered-1',
          ref: '14',
          name: 'Alpine Run',
          segment: const [LatLng(46.98, 10.31), LatLng(46.981, 10.31)],
        ),
        _fragment(
          id: 'way/numbered-2',
          ref: '15',
          name: 'Alpine Run',
          segment: const [LatLng(46.98, 10.32), LatLng(46.981, 10.32)],
        ),
        _fragment(
          id: 'way/named',
          name: 'Alpine Run',
          segment: const [LatLng(46.981, 10.31), LatLng(46.982, 10.31)],
        ),
      ], stitchSegments: true);
      expect(ambiguous, hasLength(3));
    },
  );

  test(
    'joins connected unnumbered fragments across the Samnaun sector edge',
    () {
      final grouped = groupSkiMapFragments([
        _fragment(
          id: 'way/3',
          segment: const [LatLng(46.95, 10.3398), LatLng(46.951, 10.34)],
        ),
        _fragment(
          id: 'way/4',
          segment: const [LatLng(46.951, 10.3401), LatLng(46.952, 10.342)],
        ),
      ]);

      expect(grouped, hasLength(1));
      expect(grouped.single.segments, hasLength(2));
      expect(grouped.single.sector, 'Ischgl–Samnaun');
    },
  );

  test('labels Samnaun lifts and keeps disconnected routes separate', () {
    final grouped = groupSkiMapFragments([
      _fragment(
        id: 'way/5',
        isLift: true,
        ref: 'D1',
        aerialway: 'chair_lift',
        segment: const [LatLng(46.95, 10.35), LatLng(46.96, 10.36)],
      ),
      _fragment(
        id: 'way/6',
        segment: const [LatLng(46.95, 10.30), LatLng(46.951, 10.301)],
      ),
      _fragment(
        id: 'way/7',
        segment: const [LatLng(46.97, 10.31), LatLng(46.971, 10.311)],
      ),
    ]);

    expect(grouped, hasLength(3));
    expect(grouped.first.isLift, isFalse);
    expect(grouped.first.sector, 'Ischgl');
    final lift = grouped.singleWhere((feature) => feature.isLift);
    expect(lift.ref, 'D1');
    expect(lift.sector, 'Samnaun');
  });
}

SkiMapFeature _mapFeature({
  required String id,
  String? ref,
  String? name,
  bool isLift = false,
}) {
  return SkiMapFeature(
    id: id,
    name: name,
    ref: ref,
    pisteRef: null,
    pisteType: isLift ? null : 'downhill',
    difficulty: null,
    segmentDifficulties: const [],
    aerialway: isLift ? 'chair_lift' : null,
    status: 'open',
    isLift: isLift,
    sector: 'Ischgl',
    segments: const [],
  );
}

SkiMapFragment _fragment({
  required String id,
  String? ref,
  String? pisteRef,
  String? name,
  String? pisteType = 'downhill',
  String? difficulty = 'intermediate',
  String? aerialway,
  bool isLift = false,
  required List<LatLng> segment,
}) {
  return SkiMapFragment(
    id: id,
    name: name,
    ref: ref,
    pisteRef: pisteRef,
    pisteType: pisteType,
    difficulty: difficulty,
    aerialway: aerialway,
    status: 'open',
    isLift: isLift,
    segments: [segment],
  );
}
