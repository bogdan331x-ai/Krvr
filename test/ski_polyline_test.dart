import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_application_ski/firebase_ski_repository.dart';
import 'package:flutter_application_ski/services/ski_polyline.dart';

void main() {
  test('encodes the standard polyline example and round trips', () {
    final points = [
      const LatLng(38.5, -120.2),
      const LatLng(40.7, -120.95),
      const LatLng(43.252, -126.453),
    ];
    const encoded = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
    expect(encodeSkiPolyline(points), encoded);
    expect(decodeSkiPolyline(encoded), points);
    expect(decodeSkiPolyline(''), isEmpty);
    expect(() => decodeSkiPolyline('_'), throwsFormatException);
  });

  test('simplifies noise while retaining turns and endpoints', () {
    final points = [
      const LatLng(45, 25),
      const LatLng(45.0001, 25.0001),
      const LatLng(45.0002, 25.0002),
      const LatLng(45.0003, 25.0001),
      const LatLng(45.0004, 25),
    ];
    final simplified = simplifySkiPolyline(points, toleranceMeters: 5);
    expect(simplified.first, points.first);
    expect(simplified.last, points.last);
    expect(simplified, contains(points[2]));
    expect(simplified.length, lessThan(points.length));
    expect(decodeSkiPolyline(encodeSkiPolyline(simplified)), simplified);
    expect(simplifySkiPolyline(points, toleranceMeters: 0), points);
    expect(
      () => simplifySkiPolyline(points, toleranceMeters: -1),
      throwsArgumentError,
    );
  });

  test('preserves segment boundaries in Firestore route fields', () {
    final segments = [
      [const LatLng(45, 25), const LatLng(45.001, 25.001)],
      [const LatLng(46, 26), const LatLng(46.001, 26.001)],
    ];
    final encoded = encodeSkiRoutePolylines(segments);
    expect(decodeSkiRoutePolylines(encoded['trackPolylines']), segments);
    expect(
      decodeSkiRoutePolylines(encoded['simplifiedTrackPolylines']),
      segments,
    );
    final account = sanitizeAccountData({
      'sessions': [encoded],
    });
    final session = (account['sessions'] as List).single as Map;
    expect(decodeSkiRoutePolylines(session['trackPolylines']), segments);
    expect(
      decodeSkiRoutePolylines(session['simplifiedTrackPolylines']),
      segments,
    );
    expect(decodeSkiRoutePolylines(null), isEmpty);
    expect(() => decodeSkiRoutePolylines([3]), throwsFormatException);
  });
}
