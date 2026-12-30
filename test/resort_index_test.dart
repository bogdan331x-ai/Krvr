import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_ski/screens/weather_screen.dart';
import 'package:flutter_application_ski/services/resort_data_service.dart';
import 'package:flutter_application_ski/services/resort_index.dart';
import 'package:flutter_application_ski/services/resort_map_selection.dart';
import 'package:flutter_application_ski/services/telemetry_resort_selection.dart';
import 'package:flutter_application_ski/services/weather_service.dart';
import 'package:flutter_application_ski/ski_map_data.dart';

const resortId = '1234567890123456789012345678901234567890';
const otherId = 'abcdefabcdefabcdefabcdefabcdefabcdefabcd';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'telemetry follows GPS and preserves a manual selection until a move',
    () {
      const first = Resort(
        id: resortId,
        name: 'First',
        country: 'A',
        position: LatLng(46, 10),
      );
      const second = Resort(
        id: otherId,
        name: 'Second',
        country: 'B',
        position: LatLng(45, 25),
      );
      final selection = TelemetryResortSelection();
      expect(selection.active, isNull);
      selection.observeGps(null);
      expect(selection.active, isNull);
      selection.observeGps(first);
      expect(selection.active, first);
      selection.select(second);
      selection.observeGps(first);
      selection.observeGps(null);
      expect(selection.active, second);
      expect(selection.manuallySelected, isTrue);
      selection.observeGps(first);
      expect(selection.active, second);
      expect(selection.manuallySelected, isTrue);
      selection.observeGps(second);
      expect(selection.active, second);
      expect(selection.manuallySelected, isFalse);
      selection.observeGps(null);
      expect(selection.active, isNull);
    },
  );

  test('first GPS fix does not override an earlier manual selection', () {
    const selected = Resort(
      id: resortId,
      name: 'Selected',
      country: 'A',
      position: LatLng(46, 10),
    );
    const nearby = Resort(
      id: otherId,
      name: 'Nearby',
      country: 'B',
      position: LatLng(45, 25),
    );
    final selection = TelemetryResortSelection()..select(selected);
    selection.observeGps(nearby);
    expect(selection.active, selected);
    expect(selection.manuallySelected, isTrue);
    selection.followGps(nearby);
    expect(selection.active, nearby);
    expect(selection.manuallySelected, isFalse);
  });

  test('bundled index searches and matches the existing resorts', () async {
    final index = await ResortIndex.load();
    expect(index.resorts.length, greaterThan(5000));
    final sinaia = index.search('sinaia romania').single;
    expect(sinaia.id, '249b71bbd0b0e12a38288b69152091243ea65f00');
    expect(index.nearest(const LatLng(45.359, 25.495))?.id, sinaia.id);
    final ischgl = index.search('ischgl austria').first;
    expect(index.nearest(const LatLng(46.974, 10.279))?.id, ischgl.id);
    expect(index.nearest(const LatLng(0, 0)), isNull);
  });

  test('search folds accents in names, countries, and queries', () {
    const resort = Resort(
      id: resortId,
      name: 'Sölden Groß',
      country: 'Österreich',
      position: LatLng(46, 10),
    );
    final index = ResortIndex([resort]);

    expect(index.search('solden gross osterreich'), [resort]);
    expect(index.search('SÖLDEN'), [resort]);
    expect(index.search('So\u0308lden'), [resort]);
    expect(index.search('solden').single.name, 'Sölden Groß');
    expect(index.search('   '), isEmpty);
  });

  test('normalization covers the requested accent variants', () {
    expect(
      normalizeSearchText('öòóôõ äàáâãåă üùúû ëèéê ïìíî șş țţ ñ ç ß'),
      'ooooo aaaaaaa uuuu eeee iiii ss tt n c ss',
    );
    expect(normalizeSearchText('ŁÓDŹ'), 'lodz');
    expect(normalizeSearchText('STRAẞE'), 'strasse');
  });

  test('track matching chooses the resort covering most sampled points', () {
    final index = ResortIndex([
      const Resort(
        id: resortId,
        name: 'First',
        country: 'A',
        position: LatLng(46, 10),
      ),
      const Resort(
        id: otherId,
        name: 'Second',
        country: 'B',
        position: LatLng(47, 11),
      ),
    ]);
    expect(
      index.matchTrack(const [
        LatLng(46, 10),
        LatLng(47, 11),
        LatLng(47.01, 11),
      ])?.id,
      otherId,
    );
    expect(index.matchTrack(const [LatLng(0, 0)]), isNull);
    final thresholdIndex = ResortIndex([
      const Resort(
        id: resortId,
        name: 'Origin',
        country: 'A',
        position: LatLng(0, 0),
      ),
    ]);
    expect(thresholdIndex.nearest(const LatLng(0.179, 0)), isNotNull);
    expect(thresholdIndex.nearest(const LatLng(0.181, 0)), isNull);
  });

  test('viewport loading starts at zoom 11.5 and excludes distant resorts', () {
    final index = ResortIndex([
      const Resort(
        id: resortId,
        name: 'Nearby',
        country: 'A',
        position: LatLng(46.08, 10),
      ),
      const Resort(
        id: otherId,
        name: 'Far',
        country: 'A',
        position: LatLng(46.4, 10),
      ),
    ]);
    List<Resort> atZoom(double zoom) => index.forViewport(
      zoom: zoom,
      center: const LatLng(46, 10),
      south: 45.99,
      north: 46.01,
      west: 9.99,
      east: 10.01,
    );
    expect(atZoom(11.49), isEmpty);
    expect(atZoom(11.5), isEmpty);
  });

  test(
    'GPS locks the resort until a manual pan leaves its perimeter',
    () async {
      final index = await ResortIndex.load();
      final selection = ResortMapSelection();
      const solden = '78e5f98d8527df7216b08962f372659abcd4f711';
      const ischgl = '7c2f2690d339d9df6f820e7c6e596a9b0ba3dce5';
      selection.observeGps(index, const LatLng(46.95, 10.97));
      expect(selection.active?.id, solden);
      selection.moveManually(index, const LatLng(46.93, 10.95));
      expect(selection.active?.id, solden);
      selection.observeGps(index, const LatLng(46.97, 10.32));
      expect(selection.active?.id, solden);
      selection.moveManually(index, const LatLng(46.97, 10.32));
      expect(selection.active?.id, ischgl);
      selection.moveManually(index, const LatLng(47.2, 10.6));
      expect(selection.active, isNull);
      selection.reset();
      selection.observeGps(index, const LatLng(47.2, 10.6));
      expect(selection.active, isNull);
    },
  );

  test(
    'viewport filter includes crossing segments and excludes distant lines',
    () {
      final dataset = parseSkiMapGeoJson(
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            for (final (id, coordinates) in [
              (
                'crossing',
                [
                  [9.9, 46.0],
                  [10.1, 46.0],
                ],
              ),
              (
                'distant',
                [
                  [11.0, 47.0],
                  [11.1, 47.1],
                ],
              ),
            ])
              {
                'type': 'Feature',
                'id': id,
                'properties': {'piste:type': 'downhill', 'name': id},
                'geometry': {'type': 'LineString', 'coordinates': coordinates},
              },
          ],
        }),
      );
      const bounds = BufferedMapBounds(
        south: 45.99,
        north: 46.01,
        west: 9.99,
        east: 10.01,
      );
      expect(
        dataset.features
            .where(bounds.intersects)
            .map((feature) => feature.name),
        ['crossing'],
      );
    },
  );

  test(
    'remote details preserve piste difficulty, labels, and lift geometry',
    () {
      final raw = jsonEncode({
        'id': resortId,
        'runs': [
          {
            'name': '42',
            'difficulty': 'intermediate',
            'coords': [
              [10.0, 46.0],
              [10.01, 46.01],
            ],
          },
        ],
        'lifts': [
          {
            'name': 'Chair',
            'type': 'chair_lift',
            'coords': [
              [10.0, 46.0],
              [10.02, 46.02],
            ],
          },
        ],
      });
      final parsed = parseSkiMapGeoJson(resortDetailAsGeoJson(raw, resortId));
      expect(parsed.pisteCount, 1);
      expect(parsed.liftCount, 1);
      final piste = parsed.features.singleWhere((feature) => !feature.isLift);
      expect(piste.numberRef, '42');
      expect(piste.difficulty, 'intermediate');
      expect(piste.segments.first.first, const LatLng(46, 10));
      expect(
        parsed.features.singleWhere((feature) => feature.isLift).aerialway,
        'chair_lift',
      );
      expect(() => resortDetailAsGeoJson(raw, otherId), throwsFormatException);
    },
  );

  test(
    'resort details remain available from the local cache offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      var requests = 0;
      final raw = jsonEncode({
        'id': resortId,
        'runs': [
          {
            'name': '1',
            'difficulty': 'easy',
            'coords': [
              [10, 46],
              [10.01, 46.01],
            ],
          },
        ],
        'lifts': [],
      });
      final resort = Resort(
        id: resortId,
        name: 'First',
        country: 'A',
        position: const LatLng(46, 10),
      );
      final online = ResortDataService(
        client: MockClient((request) async {
          requests++;
          expect(request.url.path, endsWith('/$resortId.json'));
          return http.Response(raw, 200);
        }),
      );
      expect((await online.load(resort)).pisteCount, 1);
      online.dispose();
      final offline = ResortDataService(
        client: MockClient((_) async {
          throw StateError('unexpected network request');
        }),
      );
      expect((await offline.load(resort)).pisteCount, 1);
      expect(requests, 1);
      offline.dispose();
    },
  );

  test(
    'expired cache is returned before the background refresh finishes',
    () async {
      final oldRaw = jsonEncode({'id': resortId, 'runs': [], 'lifts': []});
      final newRaw = jsonEncode({
        'id': resortId,
        'runs': [
          {
            'coords': [
              [10, 46],
              [10.01, 46.01],
            ],
          },
        ],
        'lifts': [],
      });
      final key = 'resort-detail-v2-$resortId';
      SharedPreferences.setMockInitialValues({
        key: oldRaw,
        '$key-saved-at': DateTime.now()
            .subtract(const Duration(days: 8))
            .millisecondsSinceEpoch,
      });
      final response = Completer<http.Response>();
      final requestStarted = Completer<void>();
      final refreshed = Completer<SkiMapDataset>();
      var requests = 0;
      final service = ResortDataService(
        onRefreshed: (_, dataset) => refreshed.complete(dataset),
        client: MockClient((_) {
          requests++;
          requestStarted.complete();
          return response.future;
        }),
      );
      const resort = Resort(
        id: resortId,
        name: 'First',
        country: 'A',
        position: LatLng(46, 10),
      );
      expect((await service.load(resort)).pisteCount, 0);
      await requestStarted.future.timeout(const Duration(seconds: 5));
      expect(requests, 1);
      response.complete(http.Response(newRaw, 200));
      expect(
        (await refreshed.future.timeout(const Duration(seconds: 5))).pisteCount,
        1,
      );
      final prefs = await SharedPreferences.getInstance();
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (prefs.getString(key) != newRaw &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(prefs.getString(key), newRaw);
      service.dispose();
    },
  );

  test('RAM cache survives revisits and refreshes once after TTL', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 1, 1);
    final oldRaw = jsonEncode({'id': resortId, 'runs': [], 'lifts': []});
    final newRaw = jsonEncode({
      'id': resortId,
      'runs': [
        {
          'coords': [
            [10, 46],
            [10.01, 46.01],
          ],
        },
      ],
      'lifts': [],
    });
    final response = Completer<http.Response>();
    final requestStarted = Completer<void>();
    final refreshed = Completer<SkiMapDataset>();
    var requests = 0;
    final service = ResortDataService(
      clock: () => now,
      onRefreshed: (_, dataset) => refreshed.complete(dataset),
      client: MockClient((_) async {
        requests++;
        if (requests == 1) return http.Response(oldRaw, 200);
        requestStarted.complete();
        return response.future;
      }),
    );
    addTearDown(service.dispose);
    const resort = Resort(
      id: resortId,
      name: 'First',
      country: 'A',
      position: LatLng(46, 10),
    );
    final initial = await service.load(resort);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('resort-detail-v2-$resortId');
    expect(await service.load(resort), same(initial));
    expect(requests, 1);

    now = now.add(const Duration(days: 8));
    expect(await service.load(resort), same(initial));
    expect(await service.load(resort), same(initial));
    await requestStarted.future.timeout(const Duration(seconds: 5));
    expect(requests, 2);
    response.complete(http.Response(newRaw, 200));
    final updated = await refreshed.future.timeout(const Duration(seconds: 5));
    expect(updated.pisteCount, 1);
    expect(await service.load(resort), same(updated));
    expect(requests, 2);
  });

  test('unchanged expired data keeps the parsed RAM dataset', () async {
    var now = DateTime(2026, 1, 1);
    SharedPreferences.setMockInitialValues({});
    final raw = jsonEncode({'id': resortId, 'runs': [], 'lifts': []});
    final response = Completer<http.Response>();
    var requests = 0;
    var notifications = 0;
    final service = ResortDataService(
      clock: () => now,
      onRefreshed: (_, _) => notifications++,
      client: MockClient((_) async {
        requests++;
        return requests == 1 ? http.Response(raw, 200) : response.future;
      }),
    );
    addTearDown(service.dispose);
    const resort = Resort(
      id: resortId,
      name: 'First',
      country: 'A',
      position: LatLng(46, 10),
    );
    final initial = await service.load(resort);
    now = now.add(const Duration(days: 8));
    expect(await service.load(resort), same(initial));
    response.complete(http.Response(raw, 200));
    final prefs = await SharedPreferences.getInstance();
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (prefs.getInt('resort-detail-v2-$resortId-saved-at') !=
            now.millisecondsSinceEpoch &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(
      prefs.getInt('resort-detail-v2-$resortId-saved-at'),
      now.millisecondsSinceEpoch,
    );
    expect(await service.load(resort), same(initial));
    expect(notifications, 0);
    expect(requests, 2);
  });

  test('concurrent resort downloads keep the cache bounded', () async {
    SharedPreferences.setMockInitialValues({});
    final resorts = List.generate(
      13,
      (i) => Resort(
        id: i.toRadixString(16).padLeft(40, '0'),
        name: 'Resort $i',
        country: 'A',
        position: const LatLng(46, 10),
      ),
    );
    final online = ResortDataService(
      client: MockClient((request) async {
        final id = request.url.pathSegments.last.replaceAll('.json', '');
        return http.Response(
          jsonEncode({'id': id, 'runs': [], 'lifts': []}),
          200,
        );
      }),
    );
    await Future.wait(resorts.map(online.load));
    online.dispose();
    var networkRequests = 0;
    final offline = ResortDataService(
      client: MockClient((_) async {
        networkRequests++;
        return http.Response('Unavailable', 503);
      }),
    );
    var cachedCount = 0;
    for (final resort in resorts) {
      try {
        await offline.load(resort);
        cachedCount++;
      } on StateError {
        // The evicted entry requires a network request.
      }
    }
    expect(cachedCount, 12);
    expect(networkRequests, 1);
    offline.dispose();
  });

  testWidgets('weather resort search requests selected coordinates', (
    tester,
  ) async {
    final requests = <LatLng>[];
    final index = ResortIndex([
      const Resort(
        id: resortId,
        name: 'Example Peak',
        country: 'France',
        position: LatLng(46, 7),
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeatherScreen(
            name: 'Default',
            location: 'Default',
            latitude: 45,
            longitude: 6,
            elevationM: 1200,
            resortIndex: index,
            weatherLoader: (latitude, longitude, {elevationM}) {
              requests.add(LatLng(latitude, longitude));
              return Completer<WeatherSnapshot>().future;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Search resort or country'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'france');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Example Peak'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(requests, [const LatLng(45, 6), const LatLng(46, 7)]);
  });
}
