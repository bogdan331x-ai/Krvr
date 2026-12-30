import 'dart:async';

import 'package:latlong2/latlong.dart' show Distance, LatLng, LengthUnit;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

class FriendCameraFollow {
  ({String uid, LatLng position, DateTime lastSeenAt})? _friend;
  LatLng? _lastCameraTarget;
  LatLng? _cameraTarget;
  static const minMovementMeters = 3.0;
  static const maxPredictionMeters = 6.0;

  String? get selectedUid => _friend?.uid;
  LatLng? get cameraTarget => _cameraTarget;

  void select(String uid, LatLng position, DateTime lastSeenAt) {
    _friend = (uid: uid, position: position, lastSeenAt: lastSeenAt);
    _lastCameraTarget = position;
    _cameraTarget = position;
  }

  bool update(
    String uid,
    LatLng position,
    DateTime lastSeenAt, {
    DateTime? now,
  }) {
    final friend = _friend;
    if (friend == null || friend.uid != uid) return false;
    if (lastSeenAt.isBefore(friend.lastSeenAt)) return false;
    _friend = (uid: uid, position: position, lastSeenAt: lastSeenAt);
    final previous = _lastCameraTarget;
    if (previous != null &&
        const Distance().as(LengthUnit.Meter, previous, position) <
            minMovementMeters) {
      return false;
    }
    _lastCameraTarget = position;
    _cameraTarget = _predict(
      friend,
      position,
      lastSeenAt,
      now ?? DateTime.now(),
    );
    return true;
  }

  LatLng _predict(
    ({String uid, LatLng position, DateTime lastSeenAt}) previous,
    LatLng position,
    DateTime lastSeenAt,
    DateTime now,
  ) {
    final age = now.difference(lastSeenAt);
    final elapsed = lastSeenAt.difference(previous.lastSeenAt);
    if (age.isNegative ||
        age > const Duration(seconds: 10) ||
        elapsed < const Duration(seconds: 1) ||
        elapsed > const Duration(seconds: 30)) {
      return position;
    }
    const distance = Distance(roundResult: false);
    final meters = distance.as(LengthUnit.Meter, previous.position, position);
    final speed = meters / (elapsed.inMilliseconds / 1000);
    if (!meters.isFinite || meters < minMovementMeters || speed > 45) {
      return position;
    }
    final projected = (speed * 0.35).clamp(0.0, maxPredictionMeters);
    return distance.offset(
      position,
      projected,
      distance.bearing(previous.position, position),
    );
  }

  void clear() {
    _friend = null;
    _lastCameraTarget = null;
    _cameraTarget = null;
  }
}

class FriendCameraQueue {
  FriendCameraQueue({
    required this.move,
    required this.onError,
    this.interval = const Duration(milliseconds: 450),
  });

  final Future<void> Function(LatLng) move;
  final void Function(Object, StackTrace) onError;
  final Duration interval;
  Timer? _timer;
  LatLng? _pending;
  LatLng? _active;
  bool _inFlight = false;
  bool _disposed = false;

  void request(LatLng target) {
    if (_disposed) return;
    if (target == _pending || (_pending == null && target == _active)) return;
    _pending = target;
    _dispatch();
  }

  void _dispatch() {
    if (_disposed || _inFlight || _timer != null || _pending == null) return;
    final target = _pending!;
    _pending = null;
    _active = target;
    _inFlight = true;
    _timer = Timer(interval, () {
      _timer = null;
      if (!_inFlight) _active = null;
      _dispatch();
    });
    Future<void>.sync(() => move(target))
        .then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            onError(error, stackTrace);
          },
        )
        .whenComplete(() {
          _inFlight = false;
          if (_timer == null) _active = null;
          _dispatch();
        });
  }

  void cancel() {
    _pending = null;
    _active = null;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    cancel();
  }
}

mapbox.CameraOptions friendFollowCameraOptions(LatLng position) =>
    mapbox.CameraOptions(
      center: mapbox.Point(
        coordinates: mapbox.Position(position.longitude, position.latitude),
      ),
    );
