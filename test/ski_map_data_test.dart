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
    final dataset = await parseSkiMapGeoJsonInIsolate(raw);
    final pistes = dataset.features.where((feature) => !feature.isLift);
    final lifts = dataset.features.where((feature) => feature.isLift);

    expect(dataset.pisteFragmentCount, 268);
    expect(dataset.liftFragmentCount, 44);
    expect(dataset.pisteCount, inInclusiveRange(80, 100));
    expect(dataset.pisteCount, lessThan(dataset.pisteFragmentCount));
    expect(pistes.any((feature) => feature.sector == 'Ischgl'), isTrue);
    expect(pistes.any((feature) => feature.sector.contains('Samnaun')), isTrue);
    expect(lifts.any((feature) => feature.sector.contains('Samnaun')), isTrue);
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
