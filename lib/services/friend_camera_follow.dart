import 'package:latlong2/latlong.dart' show LatLng;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

class FriendCameraFollow {
  ({String uid, LatLng position, DateTime lastSeenAt})? _friend;

  String? get selectedUid => _friend?.uid;

  void select(String uid, LatLng position, DateTime lastSeenAt) {
    _friend = (uid: uid, position: position, lastSeenAt: lastSeenAt);
  }

  bool update(String uid, LatLng position, DateTime lastSeenAt) {
    final friend = _friend;
    if (friend == null || friend.uid != uid) return false;
    final changed =
        friend.position != position ||
        !lastSeenAt.isAtSameMomentAs(friend.lastSeenAt);
    _friend = (uid: uid, position: position, lastSeenAt: lastSeenAt);
    return changed;
  }

  void clear() {
    _friend = null;
  }
}

mapbox.CameraOptions friendFollowCameraOptions(LatLng position) =>
    mapbox.CameraOptions(
      center: mapbox.Point(
        coordinates: mapbox.Position(position.longitude, position.latitude),
      ),
    );
