import 'package:flutter_map/flutter_map.dart' as fallback;
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:material_ui/material_ui.dart';

const userLocationCircleStyle = maplibre.CircleLayerProperties(
  circleRadius: 14,
  circleColor: '#FF7A1A',
  circleStrokeColor: '#FFFFFF',
  circleStrokeWidth: 2,
  circlePitchAlignment: 'viewport',
  circlePitchScale: 'viewport',
);

const userLocationLabelStyle = maplibre.SymbolLayerProperties(
  textField: ['get', 'label'],
  textFont: ['Open Sans Regular', 'Arial Unicode MS Regular'],
  textSize: 11,
  textColor: '#F6F8FB',
  textHaloColor: '#090B0F',
  textHaloWidth: 1.2,
  textAnchor: 'bottom',
  textOffset: [0, -1.6],
  textMaxWidth: 12,
  textAllowOverlap: true,
  textIgnorePlacement: true,
  textRotationAlignment: 'viewport',
  textPitchAlignment: 'viewport',
);

Map<String, dynamic> userLocationFeature(LatLng position, String username) => {
  'type': 'Feature',
  'id': 'live-user',
  'properties': {'kind': 'user', 'label': username.trim()},
  'geometry': {
    'type': 'Point',
    'coordinates': [position.longitude, position.latitude],
  },
};

fallback.Marker userLocationFallbackMarker(LatLng position, String username) =>
    fallback.Marker(
      point: position,
      width: 150,
      height: 80,
      alignment: Alignment.center,
      rotate: true,
      child: IgnorePointer(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              bottom: 58,
              left: 0,
              right: 0,
              child: Text(
                username,
                key: const ValueKey('user-location-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  shadows: [Shadow(color: Colors.black, blurRadius: 3)],
                ),
              ),
            ),
            Container(
              key: const ValueKey('user-location-circle'),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFFFF7A1A),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ],
        ),
      ),
    );
