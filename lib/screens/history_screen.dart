import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:share_plus/share_plus.dart';

import '../models/history_models.dart';
import '../services/gpx_exporter.dart';
import '../theme/space_theme.dart';

export '../models/history_models.dart';

String encodeHistoryPoints(List<HistoryPoint> points) {
  final json = jsonEncode(points.map((point) => point.toJson()).toList());
  return base64Encode(GZipEncoder().encode(utf8.encode(json)));
}

List<HistoryPoint> decodeHistoryPoints(String encoded) {
  final decoded = jsonDecode(
    utf8.decode(GZipDecoder().decodeBytes(base64Decode(encoded))),
  );
  if (decoded is! List) {
    throw const FormatException('Invalid GPS sample data');
  }
  return decoded.map((value) {
    final point = HistoryPoint.fromJson(value);
    if (point == null) throw const FormatException('Invalid GPS sample');
    return point;
  }).toList();
}

String buildSessionGpx(String name, List<HistoryPoint> points) =>
    const GpxExporter().fromPoints(name: name, points: points);

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.sessions, this.tileProvider});

  final List<HistorySession> sessions;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) {
      return const Center(child: Text('No sessions yet'));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
      itemCount: sessions.length,
      itemBuilder: (context, index) {
        final session = sessions[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _HistoryDetail(
                  session: session,
                  tileProvider: tileProvider,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  title: Text(session.name),
                  subtitle: Text(session.dateLabel),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: _MetricGrid(
                    metrics: [
                      (
                        'Distance',
                        session.distanceKm == null
                            ? 'Unavailable'
                            : '${session.distanceKm!.toStringAsFixed(2)} km',
                      ),
                      ('Duration', session.durationLabel),
                      (
                        'Max speed',
                        '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                      ),
                      (
                        'Runs (est.)',
                        session.runs?.toString() ?? 'Unavailable',
                      ),
                      ('Vertical', '${session.verticalDropM} m'),
                      (
                        'Downhill',
                        '${session.downhillDistanceKm.toStringAsFixed(2)} km',
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 160,
                  child: IgnorePointer(
                    child: _RouteMap(
                      route: session.route,
                      segments: _routeSegments(session),
                      tileProvider: tileProvider,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HistoryDetail extends StatefulWidget {
  const _HistoryDetail({required this.session, this.tileProvider});
  final HistorySession session;
  final TileProvider? tileProvider;

  @override
  State<_HistoryDetail> createState() => _HistoryDetailState();
}

class _HistoryDetailState extends State<_HistoryDetail> {
  int? _selectedPoint;

  Future<void> _export() async {
    final session = widget.session;
    if (session.samples.isEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('GPS timestamps unavailable'),
          content: const Text(
            'This older session contains coordinates only. Strava requires timestamps and may reject this GPX.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Export anyway'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      final data = utf8.encode(const GpxExporter().fromSession(session));
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(data, mimeType: 'application/gpx+xml')],
          fileNameOverrides: ['ski-session-${session.id}.gpx'],
          sharePositionOrigin: origin,
        ),
      );
    } on Object catch (error, stackTrace) {
      debugPrint('GPX export failed: $error\n$stackTrace');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not export GPX: $error')));
    }
  }

  String _duration(int? seconds) {
    if (seconds == null) return 'Unavailable';
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final maxAltitude = session.samples
        .map((point) => point.altitude)
        .whereType<double>()
        .fold<double?>(
          null,
          (max, value) => max == null ? value : math.max(max, value),
        );
    final selectedPoint =
        _selectedPoint != null && _selectedPoint! < session.samples.length
        ? session.samples[_selectedPoint!]
        : null;
    final weather = session.weather;
    return Scaffold(
      appBar: AppBar(title: Text(session.name)),
      body: SpaceBackground(
        child: ListView(
          key: const ValueKey('history-detail-list'),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
          children: [
            SizedBox(
              height: 260,
              child: _RouteMap(
                key: ValueKey(session.id),
                route: session.route,
                segments: _routeSegments(session),
                selected: selectedPoint?.position,
                tileProvider: widget.tileProvider,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              session.dateLabel,
              style: const TextStyle(color: Colors.white70),
            ),
            _MetricGrid(
              metrics: [
                ('Runs (estimated)', session.runs?.toString() ?? 'Unavailable'),
                (
                  'Total distance',
                  session.distanceKm == null
                      ? 'Unavailable'
                      : '${session.distanceKm!.toStringAsFixed(2)} km',
                ),
                (
                  'Downhill distance',
                  '${session.downhillDistanceKm.toStringAsFixed(2)} km',
                ),
                ('Elapsed time', session.durationLabel),
                (
                  'Downhill time (estimated)',
                  _duration(session.downhillSeconds),
                ),
                ('Vertical drop', '${session.verticalDropM} m'),
                (
                  'Max altitude',
                  maxAltitude == null
                      ? 'Unavailable'
                      : '${maxAltitude.round()} m',
                ),
                (
                  'Average speed',
                  '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                ('Max speed', '${session.maxSpeedKmh.toStringAsFixed(1)} km/h'),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Metric('Conditions', weather?.condition ?? 'Unavailable'),
                _Metric(
                  'Temperature',
                  weather?.temperature == null
                      ? 'Unavailable'
                      : '${weather!.temperature!.toStringAsFixed(1)} °C',
                ),
                _Metric(
                  'Humidity',
                  weather?.humidity == null
                      ? 'Unavailable'
                      : '${weather!.humidity!.toStringAsFixed(0)} %',
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Chart(
              title: 'Altitude (m)',
              points: session.samples,
              value: (point) => point.altitude,
              selected: _selectedPoint,
              onSelect: (index) => setState(() => _selectedPoint = index),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Metric('Vertical', '${session.verticalDropM} m'),
                _Metric(
                  'Max elevation',
                  maxAltitude == null
                      ? 'Unavailable'
                      : '${maxAltitude.round()} m',
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Chart(
              title: 'Speed (km/h)',
              points: session.samples,
              value: (point) => point.speed,
              selected: _selectedPoint,
              onSelect: (index) => setState(() => _selectedPoint = index),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Metric(
                  'Avg speed',
                  '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _Metric(
                  'Max speed',
                  '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _Metric(
                  'Moving time (estimated)',
                  _duration(session.movingSeconds),
                ),
                _Metric('Elapsed time', session.durationLabel),
              ],
            ),
            const SizedBox(height: 16),
            if (session.samples.isEmpty)
              const Text(
                'Timed GPS data is unavailable for this session. Charts cannot be displayed.',
                style: TextStyle(color: Colors.white70),
              ),
            if (session.samples.any((point) => point.altitude == null))
              const Text(
                'Altitude was not available for some GPS points.',
                style: TextStyle(color: Colors.white70),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: session.samples.isEmpty && session.route.isEmpty
                  ? null
                  : _export,
              icon: const Icon(Icons.share),
              label: const Text('Export GPX'),
            ),
            TextButton(
              onPressed: session.onDetails,
              child: const Text('Session details / delete'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics});

  final List<(String, String)> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth - 16) / 3;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value) in metrics)
            _Metric(label, value, width: width),
        ],
      );
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.width = 150});
  final String label;
  final String value;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: SpacePalette.surface.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: SpacePalette.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({
    super.key,
    required this.route,
    this.segments,
    this.selected,
    this.tileProvider,
  });
  final List<LatLng> route;
  final List<List<LatLng>>? segments;
  final LatLng? selected;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    final routeSegments = segments ?? [route];
    final mapRoute = route.isNotEmpty
        ? route
        : routeSegments.expand((segment) => segment).toList();
    if (mapRoute.isEmpty) {
      return const ColoredBox(
        color: SpacePalette.surface,
        child: Center(child: Text('No recorded route is available')),
      );
    }
    final distinct = mapRoute.any((point) => point != mapRoute.first);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: FlutterMap(
        options: MapOptions(
          initialCenter: mapRoute.first,
          initialZoom: 15,
          initialCameraFit: distinct
              ? CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(mapRoute),
                  padding: const EdgeInsets.all(32),
                  maxZoom: 17,
                )
              : null,
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.flutter_application_ski',
            tileProvider: tileProvider,
          ),
          if (routeSegments.any((segment) => segment.length > 1))
            PolylineLayer(
              polylines: [
                for (final segment in routeSegments)
                  if (segment.length > 1)
                    Polyline(
                      points: segment,
                      color: SpacePalette.orange,
                      strokeWidth: 4,
                    ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: mapRoute.first,
                width: 32,
                height: 32,
                child: const Icon(
                  Icons.play_circle_fill,
                  color: Colors.greenAccent,
                  size: 30,
                ),
              ),
              if (mapRoute.length > 1)
                Marker(
                  point: mapRoute.last,
                  width: 32,
                  height: 32,
                  child: const Icon(
                    Icons.flag_circle,
                    color: Colors.redAccent,
                    size: 30,
                  ),
                ),
              if (selected != null)
                Marker(
                  point: selected!,
                  width: 24,
                  height: 24,
                  child: const Icon(
                    Icons.location_on,
                    color: Colors.lightBlueAccent,
                    size: 24,
                  ),
                ),
            ],
          ),
          const RichAttributionWidget(
            attributions: [TextSourceAttribution('OpenStreetMap contributors')],
          ),
        ],
      ),
    );
  }
}

List<List<LatLng>> _routeSegments(HistorySession session) {
  if (session.samples.isNotEmpty) {
    return historyRouteSegments(session.samples);
  }
  return session.route.isEmpty ? const [] : [session.route];
}

class _Chart extends StatelessWidget {
  const _Chart({
    required this.title,
    required this.points,
    required this.value,
    required this.selected,
    required this.onSelect,
  });
  final String title;
  final List<HistoryPoint> points;
  final double? Function(HistoryPoint) value;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final valid = <int>[
      for (var i = 0; i < points.length; i++)
        if (value(points[i]) != null) i,
    ];
    if (valid.isEmpty) {
      return Text(
        '$title: data unavailable',
        style: const TextStyle(color: Colors.white70),
      );
    }
    final selectedValue = selected == null || selected! >= points.length
        ? null
        : value(points[selected!]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title${selectedValue == null ? '' : ' · ${selectedValue.toStringAsFixed(1)}'}',
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            void select(Offset position) {
              final fraction = (position.dx / constraints.maxWidth).clamp(
                0.0,
                1.0,
              );
              final start = points[valid.first].time.millisecondsSinceEpoch;
              final end = points[valid.last].time.millisecondsSinceEpoch;
              final target = start + (end - start) * fraction;
              final nearest = valid.reduce(
                (a, b) =>
                    (points[a].time.millisecondsSinceEpoch - target).abs() <=
                        (points[b].time.millisecondsSinceEpoch - target).abs()
                    ? a
                    : b,
              );
              onSelect(nearest);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (event) => select(event.localPosition),
              onHorizontalDragUpdate: (event) => select(event.localPosition),
              child: SizedBox(
                height: 120,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ChartPainter(points, valid, value, selected),
                ),
              ),
            );
          },
        ),
        const Text(
          'Time → · touch or drag to inspect',
          style: TextStyle(color: Colors.white60, fontSize: 11),
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.points, this.valid, this.value, this.selected);
  final List<HistoryPoint> points;
  final List<int> valid;
  final double? Function(HistoryPoint) value;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final values = valid.map((index) => value(points[index])!).toList();
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final start = points[valid.first].time.millisecondsSinceEpoch;
    final end = points[valid.last].time.millisecondsSinceEpoch;
    Offset offset(int index) {
      final x = end == start
          ? 0.5
          : (points[index].time.millisecondsSinceEpoch - start) / (end - start);
      final y = maxValue == minValue
          ? 0.5
          : (value(points[index])! - minValue) / (maxValue - minValue);
      return Offset(x * size.width, size.height - 8 - y * (size.height - 16));
    }

    final path = Path();
    int? previousIndex;
    for (final index in valid) {
      final point = offset(index);
      if (previousIndex == null || index != previousIndex + 1) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
      previousIndex = index;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = SpacePalette.orange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (selected != null && valid.contains(selected)) {
      canvas.drawCircle(
        offset(selected!),
        5,
        Paint()..color = Colors.lightBlueAccent,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) => true;
}
