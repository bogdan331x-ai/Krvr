import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_application_ski/services/friend_camera_follow.dart';
import 'package:flutter_application_ski/services/friend_photo_cache.dart';
import 'package:flutter_application_ski/services/map_interaction_gate.dart';
import 'package:flutter_application_ski/theme/space_theme.dart';
import 'package:flutter_application_ski/ui/liquid_glass.dart';
import 'package:flutter_application_ski/widgets/live_friend_map.dart';

import 'helpers/space_test_fonts.dart';

void main() {
  setUpAll(loadSpaceTestFonts);
  test(
    'follows only fresh updates for the selected friend without zooming',
    () {
      final follow = FriendCameraFollow();
      final first = DateTime.utc(2026, 1, 1);
      final next = first.add(const Duration(seconds: 5));
      const position = LatLng(45.35, 25.55);
      const moved = LatLng(45.351, 25.551);

      follow.select('alice', position, first);
      expect(follow.update('bob', moved, next), isFalse);
      expect(follow.update('alice', position, first), isFalse);
      expect(follow.update('alice', position, next), isFalse);
      expect(
        follow.update('alice', const LatLng(45.35001, 25.55), next),
        isFalse,
      );
      expect(
        follow.update('alice', const LatLng(45.35002, 25.55), next),
        isFalse,
      );
      expect(
        follow.update('alice', const LatLng(45.35003, 25.55), next),
        isTrue,
      );
      expect(follow.update('alice', moved, next), isTrue);
      expect(follow.update('alice', position, first), isFalse);
      final options = friendFollowCameraOptions(moved);
      expect(options.center!.coordinates.lat, moved.latitude);
      expect(options.center!.coordinates.lng, moved.longitude);
      expect(options.zoom, isNull);
      expect(options.bearing, isNull);
      expect(options.pitch, isNull);

      follow.select('bob', position, first);
      expect(follow.update('alice', moved, next), isFalse);
      expect(follow.update('bob', moved, next), isTrue);
      follow.clear();
      expect(follow.update('bob', position, next), isFalse);
    },
  );

  test('friend prediction is recent, bounded, and camera-only', () {
    final follow = FriendCameraFollow();
    const distance = Distance(roundResult: false);
    const start = LatLng(46, 10);
    final time = DateTime.utc(2026, 12, 30, 12);
    final current = distance.offset(start, 100, 0);
    follow.select('alice', start, time);
    expect(
      follow.update(
        'alice',
        current,
        time.add(const Duration(seconds: 5)),
        now: time.add(const Duration(seconds: 5)),
      ),
      isTrue,
    );
    final predicted = follow.cameraTarget!;
    expect(predicted.latitude, greaterThan(current.latitude));
    expect(
      distance.as(LengthUnit.Meter, current, predicted),
      closeTo(FriendCameraFollow.maxPredictionMeters, 0.1),
    );
    expect(current, distance.offset(start, 100, 0));
    follow.clear();
    expect(follow.cameraTarget, isNull);
    expect(follow.update('alice', current, time), isFalse);
  });

  test('friend prediction rejects stale, implausible and invalid timing', () {
    const distance = Distance(roundResult: false);
    const start = LatLng(46, 10);
    final time = DateTime.utc(2026, 12, 30, 12);
    for (final (elapsed, age, meters) in [
      (const Duration(milliseconds: 500), Duration.zero, 10.0),
      (const Duration(seconds: 31), Duration.zero, 100.0),
      (const Duration(seconds: 2), Duration.zero, 100.0),
      (const Duration(seconds: 5), const Duration(seconds: 11), 50.0),
      (const Duration(seconds: 5), const Duration(seconds: -1), 50.0),
      (Duration.zero, Duration.zero, 50.0),
    ]) {
      final follow = FriendCameraFollow()..select('alice', start, time);
      final point = distance.offset(start, meters, 0);
      final timestamp = time.add(elapsed);
      expect(
        follow.update('alice', point, timestamp, now: timestamp.add(age)),
        isTrue,
      );
      expect(follow.cameraTarget, point);
    }
  });

  testWidgets('interaction gate waits for all gestures and inertia to stop', (
    tester,
  ) async {
    var settled = 0;
    var nowMicros = 0;
    final gate = MapInteractionGate(
      onSettled: () => settled++,
      nowMicros: () => nowMicros,
    );
    Future<void> advance(Duration duration) {
      nowMicros += duration.inMicroseconds;
      return tester.pump(duration);
    }

    expect(gate.begin('pan'), isTrue);
    expect(gate.begin('zoom'), isFalse);
    gate.moved();
    gate.end('pan');
    await advance(const Duration(seconds: 1));
    expect(settled, 0);
    expect(gate.busy, isTrue);
    gate.end('zoom');
    var idle = false;
    gate.waitUntilIdle().then((_) => idle = true);
    await advance(const Duration(milliseconds: 200));
    gate.moved();
    await advance(const Duration(milliseconds: 150));
    expect(settled, 0);
    expect(idle, isFalse);
    await advance(const Duration(milliseconds: 199));
    expect(settled, 0);
    await advance(const Duration(milliseconds: 1));
    expect(settled, 1);
    expect(idle, isTrue);
    expect(gate.busy, isFalse);
    gate.begin('pan');
    var resetWaiterCompleted = false;
    gate.waitUntilIdle().then((_) => resetWaiterCompleted = true);
    gate.reset();
    await tester.pump();
    expect(resetWaiterCompleted, isTrue);
    gate.dispose();
  });

  testWidgets('camera requests coalesce and cancel without overlapping', (
    tester,
  ) async {
    final firstMove = Completer<void>();
    final moves = <LatLng>[];
    final queue = FriendCameraQueue(
      move: (target) {
        moves.add(target);
        return moves.length == 1 ? firstMove.future : Future<void>.value();
      },
      onError: (error, stack) => fail('$error\n$stack'),
    );
    const first = LatLng(45, 10);
    const second = LatLng(45.01, 10);
    const latest = LatLng(45.02, 10);
    queue.request(first);
    queue.request(first);
    queue.request(second);
    queue.request(latest);
    expect(moves, [first]);
    firstMove.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 449));
    expect(moves, [first]);
    await tester.pump(const Duration(milliseconds: 1));
    expect(moves, [first, latest]);
    queue.request(second);
    queue.cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(moves, [first, latest]);
    queue.request(second);
    expect(moves, [first, latest, second]);
    queue.dispose();
    await tester.pump();
  });

  testWidgets('camera waits for an in-flight call even after the interval', (
    tester,
  ) async {
    final firstMove = Completer<void>();
    final moves = <LatLng>[];
    final queue = FriendCameraQueue(
      move: (target) {
        moves.add(target);
        return moves.length == 1 ? firstMove.future : Future<void>.value();
      },
      onError: (error, stack) => fail('$error\n$stack'),
    );
    const first = LatLng(45, 10);
    const latest = LatLng(45.02, 10);
    queue.request(first);
    queue.request(latest);
    await tester.pump(const Duration(seconds: 1));
    expect(moves, [first]);
    firstMove.complete();
    await tester.pump();
    expect(moves, [first, latest]);
    queue.dispose();
    await tester.pump();
  });

  testWidgets('cancelling an in-flight follow drops its queued targets', (
    tester,
  ) async {
    final firstMove = Completer<void>();
    final moves = <LatLng>[];
    final queue = FriendCameraQueue(
      move: (target) {
        moves.add(target);
        return moves.length == 1 ? firstMove.future : Future<void>.value();
      },
      onError: (error, stack) => fail('$error\n$stack'),
    );
    const first = LatLng(45, 10);
    const discarded = LatLng(45.01, 10);
    const newFriend = LatLng(46, 11);
    queue.request(first);
    queue.request(discarded);
    queue.cancel();
    queue.request(newFriend);
    expect(moves, [first]);
    firstMove.complete();
    await tester.pump();
    expect(moves, [first, newFriend]);
    queue.dispose();
    await tester.pump();
  });

  test('friend photos are decoded only when their source changes', () {
    var decodes = 0;
    final cache = FriendPhotoCache((source) {
      decodes++;
      return Uint8List.fromList(source.codeUnits);
    });
    expect(cache.update('alice', 'photo'), isTrue);
    final original = cache.bytes('alice');
    final originalVersion = cache.version('alice');
    expect(cache.update('alice', 'photo'), isFalse);
    expect(identical(cache.bytes('alice'), original), isTrue);
    expect(decodes, 1);
    expect(cache.update('alice', null), isTrue);
    expect(cache.bytes('alice'), isNull);
    cache.remove('alice');
    expect(cache.update('alice', 'new photo'), isTrue);
    expect(cache.version('alice'), greaterThan(originalVersion));
    expect(decodes, 2);
  });

  test(
    'Mapbox friend marker has no name label and hides beneath its overlay',
    () {
      final feature = liveFriendMapFeature(
        uid: 'friend-1',
        position: const LatLng(45.35, 25.55),
        avatarId: 'avatar-1',
        hasOverlay: true,
      );
      expect(feature['properties'], {
        'kind': 'friend',
        'uid': 'friend-1',
        'avatar': 'avatar-1',
        'overlay': true,
      });
      expect(feature['geometry'], {
        'type': 'Point',
        'coordinates': [25.55, 45.35],
      });
      expect(
        liveFriendMarkerFilter,
        contains(
          equals([
            '!=',
            ['get', 'overlay'],
            true,
          ]),
        ),
      );
      final visibleDuringPan = liveFriendAllowedMarkerFilter([
        'friend-1',
      ], showOverlay: true);
      expect(
        visibleDuringPan,
        isNot(
          contains(
            equals([
              '!=',
              ['get', 'overlay'],
              true,
            ]),
          ),
        ),
      );
      expect(visibleDuringPan.last, [
        'in',
        ['get', 'uid'],
        [
          'literal',
          ['friend-1'],
        ],
      ]);
      expect(
        liveFriendAllowedMarkerFilter([], showOverlay: false),
        contains(
          equals([
            '!=',
            ['get', 'overlay'],
            true,
          ]),
        ),
      );
      expect(liveFriendMarkerStyle.toJson(), isNot(contains('text-field')));
    },
  );

  testWidgets('friend pins lock, switch and clear on a blank map tap', (
    tester,
  ) async {
    const center = LatLng(45.35, 25.55);
    const alice = LatLng(45.35, 25.55);
    const bob = LatLng(45.35, 25.552);
    final controller = MapController();
    final follow = FriendCameraFollow();
    final lastSeen = DateTime.utc(2026);
    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              height: 400,
              child: StatefulBuilder(
                builder: (context, update) => Stack(
                  children: [
                    FlutterMap(
                      mapController: controller,
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 15,
                        onTap: (_, _) => update(() {
                          selected = null;
                          follow.clear();
                        }),
                        onMapEvent: (event) {
                          if (isManualLiveFriendPan(event)) {
                            update(() {
                              selected = null;
                              follow.clear();
                            });
                          }
                        },
                      ),
                      children: [
                        MarkerLayer(
                          markers: [
                            for (final (name, position) in [
                              ('Alice', alice),
                              ('Bob', bob),
                            ])
                              Marker(
                                key: ValueKey('marker-$name'),
                                point: position,
                                width: liveFriendPinExtent,
                                height: liveFriendPinExtent,
                                alignment: Alignment.topCenter,
                                rotate: true,
                                child: LiveFriendMapPin(
                                  key: ValueKey('pin-$name'),
                                  username: name,
                                  avatar: const ColoredBox(color: Colors.blue),
                                  isLive: true,
                                  selected: selected == name,
                                  onTap: () => update(() {
                                    selected = name;
                                    follow.select(name, position, lastSeen);
                                  }),
                                ),
                              ),
                          ],
                        ),
                        if (selected != null)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: LiveFriendSelectionCard(
                              username: selected!,
                              lastSeenAt: lastSeen,
                              avatar: const SizedBox(width: 36, height: 36),
                              watchRequestFailed: false,
                              onNavigate: () {},
                              onRefresh: () {},
                              onClose: () => update(() {
                                selected = null;
                                follow.clear();
                              }),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Finder pin(String name) => find.byKey(ValueKey('pin-$name'));
    double scale(String name) => tester
        .widget<Transform>(
          find.descendant(
            of: pin(name),
            matching: find.byKey(const ValueKey('live-friend-pin-scale')),
          ),
        )
        .transform
        .storage[0];
    final mapOrigin = tester.getTopLeft(find.byType(FlutterMap));
    for (final (bearing, zoom) in [(0.0, 15.0), (65.0, 16.0), (180.0, 14.0)]) {
      controller.move(center, zoom);
      controller.rotate(bearing);
      await tester.pump();
      final point = controller.camera.latLngToScreenPoint(alice);
      final pinRect = tester.getRect(pin('Alice'));
      expect(pinRect.center.dx, closeTo(mapOrigin.dx + point.x, 0.1));
      expect(pinRect.bottom, closeTo(mapOrigin.dy + point.y, 0.1));
    }
    controller.move(center, 15);
    controller.rotate(0);
    await tester.pump();
    expect(find.text('Alice'), findsNothing);
    expect(find.text('Bob'), findsNothing);
    expect(find.byType(LiveFriendSelectionCard), findsNothing);

    final press = await tester.startGesture(tester.getCenter(pin('Alice')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(scale('Alice'), closeTo(0.86, 0.001));
    await press.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    expect(selected, 'Alice');
    expect(find.byType(LiveFriendSelectionCard), findsOneWidget);
    expect(scale('Alice'), greaterThan(1.14));
    await tester.pump(const Duration(milliseconds: 200));
    expect(scale('Alice'), closeTo(1.14, 0.001));

    await tester.tap(pin('Bob'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(selected, 'Bob');
    expect(scale('Alice'), closeTo(1, 0.001));
    expect(scale('Bob'), closeTo(1.14, 0.001));

    final zoom = controller.camera.zoom;
    const nextPosition = LatLng(45.351, 25.553);
    if (follow.update(
      'Bob',
      nextPosition,
      lastSeen.add(const Duration(seconds: 1)),
    )) {
      controller.move(nextPosition, controller.camera.zoom);
    }
    await tester.pump();
    expect(controller.camera.center, nextPosition);
    expect(controller.camera.zoom, zoom);
    expect(selected, 'Bob');

    await tester.dragFrom(
      mapOrigin + const Offset(30, 30),
      const Offset(60, 0),
    );
    await tester.pump();
    expect(selected, isNull);
    expect(find.byType(LiveFriendSelectionCard), findsNothing);
    expect(
      follow.update('Bob', bob, lastSeen.add(const Duration(seconds: 2))),
      isFalse,
    );

    controller.move(center, zoom);
    await tester.pump();
    expect(scale('Bob'), closeTo(1, 0.001));
    await tester.tap(pin('Alice'));
    await tester.pump();
    expect(selected, 'Alice');
    await tester.tapAt(mapOrigin + const Offset(30, 30));
    await tester.pump(const Duration(milliseconds: 350));
    expect(selected, isNull);
    expect(scale('Alice'), closeTo(1, 0.001));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('selected card refreshes its age and closes without distance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lastSeen = DateTime.now().subtract(const Duration(seconds: 12));
    var open = true;
    var navigated = false;
    var refreshed = false;
    var avatarBuilds = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, update) => open
                    ? LiveFriendSelectionCard(
                        username: 'optimus331b',
                        lastSeenAt: lastSeen,
                        avatar: Builder(
                          builder: (context) {
                            avatarBuilds++;
                            return const SizedBox(
                              width: 36,
                              height: 36,
                              child: ColoredBox(color: Colors.blue),
                            );
                          },
                        ),
                        watchRequestFailed: false,
                        onNavigate: () => navigated = true,
                        onRefresh: () => refreshed = true,
                        onClose: () => update(() => open = false),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('optimus331b'), findsOneWidget);
    expect(find.textContaining('km'), findsNothing);
    expect(find.textContaining('m away'), findsNothing);
    final label = find.textContaining('Last updated ·');
    final before = tester.widget<Text>(label).data;
    final buildsBeforeTimer = avatarBuilds;
    final labelText = tester.widget<Text>(label);
    final labelContext = tester.element(label);
    final painter = TextPainter(
      text: TextSpan(
        text: labelText.data,
        style: DefaultTextStyle.of(labelContext).style.merge(labelText.style),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: tester.getSize(label).width);
    expect(painter.didExceedMaxLines, isFalse);
    painter.dispose();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Text>(label).data, isNot(before));
    expect(avatarBuilds, buildsBeforeTimer);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final pausedLabel = tester.widget<Text>(label).data;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<Text>(label).data, pausedLabel);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.widget<Text>(label).data, isNot(pausedLabel));
    await tester.tap(find.byTooltip('Navigate to friend'));
    await tester.tap(find.byTooltip('Refresh friend location'));
    expect(navigated, isTrue);
    expect(refreshed, isTrue);
    await tester.tap(find.byTooltip('Close friend card'));
    await tester.pump();
    expect(find.text('optimus331b'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected card pauses age updates when its tab is hidden', (
    tester,
  ) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSpaceTheme(),
        home: ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (context, active, child) =>
              TickerMode(enabled: active, child: child!),
          child: Center(
            child: LiveFriendSelectionCard(
              username: 'Alice',
              lastSeenAt: DateTime.now(),
              avatar: const SizedBox(width: 36, height: 36),
              watchRequestFailed: false,
              onNavigate: () {},
              onRefresh: () {},
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    // The action buttons must not stack their own glass on the card's blur.
    expect(find.byType(KrvrLiquidGlassSurface), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    final label = find.textContaining('Last updated');
    visible.value = false;
    await tester.pump();
    final paused = tester.widget<Text>(label);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<Text>(label), same(paused));

    visible.value = true;
    await tester.pump();
    final resumed = tester.widget<Text>(label);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Text>(label), isNot(same(resumed)));
  });
}
