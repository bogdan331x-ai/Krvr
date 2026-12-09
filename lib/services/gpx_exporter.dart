import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../models/history_models.dart';

class GpxExporter {
  const GpxExporter();

  String fromSession(HistorySession session) => session.samples.isNotEmpty
      ? fromPoints(name: session.name, points: session.samples)
      : fromRoute(name: session.name, route: session.route);

  String fromRoute({required String name, required List<LatLng> route}) {
    if (route.isEmpty) throw ArgumentError('At least one point is required.');
    final xml = _start(name);
    xml.write('<trkseg>\n');
    for (final position in route) {
      _writePoint(xml, position);
    }
    xml.write('</trkseg>\n');
    return _finish(xml);
  }

  String fromPoints({
    required String name,
    required List<HistoryPoint> points,
  }) {
    if (points.isEmpty) {
      throw ArgumentError.value(
        points,
        'points',
        'At least one point is required.',
      );
    }
    final xml = _start(name);
    for (final segment in splitHistoryTrack(points)) {
      xml.write('<trkseg>\n');
      for (final point in segment) {
        _writePoint(
          xml,
          point.position,
          altitude: point.altitude,
          time: point.time,
        );
      }
      xml.write('</trkseg>\n');
    }
    return _finish(xml);
  }
}

StringBuffer _start(String name) {
  _validateXmlText(name);
  return StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<gpx version="1.1" creator="Krvr" '
    'xmlns="http://www.topografix.com/GPX/1/1">\n'
    '<trk><name>${const HtmlEscape().convert(name)}</name>\n',
  );
}

String _finish(StringBuffer xml) {
  xml.write('</trk></gpx>\n');
  return xml.toString();
}

void _writePoint(
  StringBuffer xml,
  LatLng position, {
  double? altitude,
  DateTime? time,
}) {
  final latitude = position.latitude;
  final longitude = position.longitude;
  if (!latitude.isFinite ||
      latitude < -90 ||
      latitude > 90 ||
      !longitude.isFinite ||
      longitude < -180 ||
      longitude > 180) {
    throw ArgumentError('Invalid GPS coordinates.');
  }
  if (altitude != null && !altitude.isFinite) {
    throw ArgumentError('Invalid GPS altitude.');
  }
  final utc = time?.toUtc();
  if (utc != null && (utc.year < 1 || utc.year > 9999)) {
    throw ArgumentError('GPS timestamp is outside the supported range.');
  }
  xml.write(
    '<trkpt lat="${_decimal(latitude)}" '
    'lon="${_decimal(longitude == 180 ? -180 : longitude)}">',
  );
  if (altitude != null) xml.write('<ele>${_decimal(altitude)}</ele>');
  if (utc != null) xml.write('<time>${utc.toIso8601String()}</time>');
  xml.write('</trkpt>\n');
}

String _decimal(double value) {
  final text = value.toString().toLowerCase();
  final exponentIndex = text.indexOf('e');
  if (exponentIndex < 0) return text;
  final exponent = int.parse(text.substring(exponentIndex + 1));
  var mantissa = text.substring(0, exponentIndex);
  final negative = mantissa.startsWith('-');
  if (negative) mantissa = mantissa.substring(1);
  final dot = mantissa.indexOf('.');
  final decimalPosition = (dot < 0 ? mantissa.length : dot) + exponent;
  final digits = mantissa.replaceAll('.', '');
  final String expanded;
  if (decimalPosition <= 0) {
    expanded = '0.${'0' * -decimalPosition}$digits';
  } else if (decimalPosition >= digits.length) {
    expanded = '$digits${'0' * (decimalPosition - digits.length)}';
  } else {
    expanded =
        '${digits.substring(0, decimalPosition)}.${digits.substring(decimalPosition)}';
  }
  return negative ? '-$expanded' : expanded;
}

void _validateXmlText(String value) {
  for (var index = 0; index < value.length; index++) {
    var codePoint = value.codeUnitAt(index);
    if (codePoint >= 0xd800 && codePoint <= 0xdbff) {
      if (index + 1 >= value.length) {
        throw const FormatException('Session name contains invalid XML text.');
      }
      final low = value.codeUnitAt(++index);
      if (low < 0xdc00 || low > 0xdfff) {
        throw const FormatException('Session name contains invalid XML text.');
      }
      codePoint = 0x10000 + ((codePoint - 0xd800) << 10) + low - 0xdc00;
    }
    if (!(codePoint == 0x09 ||
        codePoint == 0x0a ||
        codePoint == 0x0d ||
        (codePoint >= 0x20 && codePoint <= 0xd7ff) ||
        (codePoint >= 0xe000 && codePoint <= 0xfffd) ||
        (codePoint >= 0x10000 && codePoint <= 0x10ffff))) {
      throw const FormatException('Session name contains invalid XML text.');
    }
  }
}
