import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:share_plus/share_plus.dart';

import '../models/history_models.dart';
import '../services/gpx_exporter.dart';
import '../services/weather_service.dart';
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

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.sessions,
    this.tileProvider,
    this.extraCardBuilder,
  });

  final List<HistorySession> sessions;
  final TileProvider? tileProvider;
  final Widget Function(HistorySession session)? extraCardBuilder;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<HistorySession> get _filteredSessions {
    if (_normalizeHistorySearch(_query).isEmpty) return widget.sessions;
    return widget.sessions
        .where((session) => historySessionMatchesSearch(session, _query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final sessions = _filteredSessions;
    if (widget.sessions.isEmpty) {
      return const Center(child: Text('No sessions yet'));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search activities',
              hintText: 'Name, location or dd.MM.yyyy',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.clear),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        Expanded(
          child: sessions.isEmpty
              ? const Center(child: Text('No matching activities'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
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
                              tileProvider: widget.tileProvider,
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
                            if (widget.extraCardBuilder != null)
                              widget.extraCardBuilder!(session),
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
                                  segments: session.simplifiedRouteSegments.isEmpty
                                      ? _routeSegments(session)
                                      : session.simplifiedRouteSegments,
                                  tileProvider: widget.tileProvider,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _normalizeHistorySearch(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

bool historySessionMatchesSearch(HistorySession session, String query) {
  final normalizedQuery = _normalizeHistorySearch(query);
  if (normalizedQuery.isEmpty) return true;
  final date = session.dateLabel.trim().toLowerCase();
  final searchable = _normalizeHistorySearch('${session.name} $date');
  if (searchable.contains(normalizedQuery)) return true;
  final dateMatch = RegExp(r'(\d{1,2})\.(\d{1,2})\.(\d{4})').firstMatch(date);
  if (dateMatch == null) return false;
  final day = dateMatch.group(1)!;
  final month = dateMatch.group(2)!;
  final year = dateMatch.group(3)!;
  final normalizedDate =
      '${day.padLeft(2, '0')}.${month.padLeft(2, '0')}.$year';
  return normalizedDate.toLowerCase().contains(normalizedQuery);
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
  final _mapKey = GlobalKey();
  bool _sharing = false;
  late List<List<LatLng>> _segments;
  double? _maxAltitude;

  @override
  void initState() {
    super.initState();
    _prepareSession();
  }

  @override
  void didUpdateWidget(covariant _HistoryDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _selectedPoint = null;
      _prepareSession();
    }
  }

  void _prepareSession() {
    _segments = _routeSegments(widget.session);
    _maxAltitude = widget.session.samples
        .map((point) => point.altitude)
        .whereType<double>()
        .where((value) => value.isFinite)
        .fold<double?>(
          null,
          (max, value) => max == null ? value : math.max(max, value),
        );
  }

  void _selectPoint(int index) {
    if (_selectedPoint != index) setState(() => _selectedPoint = index);
  }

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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share the GPX file.')),
      );
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete session?'),
        content: const Text(
          'This session and its route will be removed from this account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.session.onDelete?.call();
    Navigator.of(context).pop();
  }

  Future<void> _shareActivity() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    ui.Image? mapImage;
    try {
      final boundary = _mapKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || boundary.debugNeedsPaint) {
        throw StateError('The route map is not ready.');
      }
      mapImage = await boundary.toImage(pixelRatio: 2);
      if (!mounted) return;
      final image = mapImage;
      await showDialog<void>(
        context: context,
        builder: (context) =>
            _ShareActivityDialog(session: widget.session, mapImage: image),
      );
    } on Object catch (error, stackTrace) {
      debugPrint('Activity sharing failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not prepare the activity image.'),
          ),
        );
      }
    } finally {
      mapImage?.dispose();
      if (mounted) setState(() => _sharing = false);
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
    final selectedPoint =
        _selectedPoint != null && _selectedPoint! < session.samples.length
        ? session.samples[_selectedPoint!]
        : null;
    final weather = session.weather;
    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      appBar: AppBar(
        title: Text(
          session.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontFamily: krvrDisplayFontFamily),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Activity options',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              switch (action) {
                case 'gpx':
                  _export();
                case 'activity':
                  _shareActivity();
                case 'delete':
                  _delete();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'gpx',
                enabled: session.samples.isNotEmpty || session.route.isNotEmpty,
                child: const Text('Share GPX'),
              ),
              PopupMenuItem(
                value: 'activity',
                enabled: !_sharing,
                child: const Text('Share activity'),
              ),
              PopupMenuItem(
                value: 'delete',
                enabled: session.onDelete != null,
                child: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: constraints.maxHeight * 0.44,
              child: RepaintBoundary(
                key: _mapKey,
                child: _RouteMap(
                  key: ValueKey(session.id),
                  route: session.route,
                  segments: _segments,
                  selected: selectedPoint?.position,
                  tileProvider: widget.tileProvider,
                  rounded: false,
                ),
              ),
            ),
            DraggableScrollableSheet(
              initialChildSize: 0.59,
              minChildSize: 0.59,
              maxChildSize: 0.94,
              builder: (context, controller) => DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xFF111827),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: ListView(
                  controller: controller,
                  key: const ValueKey('history-detail-list'),
                  padding: EdgeInsets.fromLTRB(
                    20,
                    12,
                    20,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _DetailTitle('Stats'),
                    const SizedBox(height: 4),
                    Text(
                      session.dateLabel,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    _DetailStatsGrid(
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
                    const SizedBox(height: 24),
                    const _DetailTitle('Weather'),
                    const SizedBox(height: 10),
                    _SessionWeather(weather: weather),
                    const SizedBox(height: 24),
                    const _DetailTitle('Elevation'),
                    const SizedBox(height: 12),
                    _Chart(
                      title: 'Altitude (m)',
                      points: session.samples,
                      value: (point) => point.altitude,
                      selected: _selectedPoint,
                      onSelect: _selectPoint,
                    ),
                    _DetailValue('Vertical', '${session.verticalDropM} m'),
                    _DetailValue(
                      'Max',
                      _maxAltitude == null
                          ? 'Unavailable'
                          : '${_maxAltitude!.round()} m',
                    ),
                    const SizedBox(height: 24),
                    const _DetailTitle('Speed'),
                    const SizedBox(height: 12),
                    _Chart(
                      title: 'Speed (km/h)',
                      points: session.samples,
                      value: (point) => point.speed,
                      selected: _selectedPoint,
                      onSelect: _selectPoint,
                    ),
                    _DetailValue(
                      'Avg',
                      '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                    ),
                    _DetailValue(
                      'Max',
                      '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                    ),
                    _DetailValue(
                      'Moving time (est.)',
                      _duration(session.movingSeconds),
                    ),
                    _DetailValue(
                      'Elapsed time',
                      _duration(session.elapsedSeconds),
                    ),
                    _DetailValue(
                      'Downhill time (est.)',
                      _duration(session.downhillSeconds),
                    ),
                    if (session.samples.any((point) => point.altitude == null))
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Altitude was not available for some GPS points.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    TextButton(
                      onPressed: session.onDetails,
                      child: const Text('Session splits and timeline'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailTitle extends StatelessWidget {
  const _DetailTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      color: SpacePalette.text,
      fontSize: 21,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _DetailStatsGrid extends StatelessWidget {
  const _DetailStatsGrid({required this.metrics});
  final List<(String, String)> metrics;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < 2; row++)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var col = 0; col < 3; col++)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        right: col < 2
                            ? BorderSide(color: SpacePalette.border)
                            : BorderSide.none,
                        bottom: row == 0
                            ? BorderSide(color: SpacePalette.border)
                            : BorderSide.none,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metrics[row * 3 + col].$1,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            metrics[row * 3 + col].$2,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

class _DetailValue extends StatelessWidget {
  const _DetailValue(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: Colors.white70)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

class _SessionWeather extends StatelessWidget {
  const _SessionWeather({required this.weather});
  final WeatherSnapshot? weather;

  @override
  Widget build(BuildContext context) {
    final snapshot = weather;
    final code = snapshot?.code;
    final icon = code == null
        ? Icons.cloud_off_outlined
        : code == 0
        ? Icons.wb_sunny_outlined
        : (code >= 71 && code <= 77) || code == 85 || code == 86
        ? Icons.ac_unit
        : code >= 95
        ? Icons.thunderstorm_outlined
        : Icons.cloud_outlined;
    final details = <String>[
      if (snapshot != null)
        snapshot.temperature == null
            ? 'Temperature unavailable'
            : '${snapshot.temperature!.toStringAsFixed(1)} °C',
      if (snapshot?.windSpeed != null)
        'Wind ${snapshot!.windSpeed!.toStringAsFixed(0)} km/h',
      if (snapshot?.snowDepth != null)
        'Snow depth ${(snapshot!.snowDepth! * 100).round()} cm',
      if (snapshot?.humidity != null)
        'Humidity ${snapshot!.humidity!.toStringAsFixed(0)}%',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SpacePalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SpacePalette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: SpacePalette.orange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  snapshot?.condition ?? 'Weather unavailable',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    details.join(' · '),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareActivityDialog extends StatefulWidget {
  const _ShareActivityDialog({required this.session, required this.mapImage});
  final HistorySession session;
  final ui.Image mapImage;

  @override
  State<_ShareActivityDialog> createState() => _ShareActivityDialogState();
}

class _ShareActivityDialogState extends State<_ShareActivityDialog> {
  final _cardKey = GlobalKey();
  late final ui.Image _mapImage;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _mapImage = widget.mapImage.clone();
  }

  @override
  void dispose() {
    _mapImage.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    ui.Image? image;
    try {
      final boundary = _cardKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || boundary.debugNeedsPaint) {
        throw StateError('The activity card is not ready.');
      }
      image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('The activity image could not be encoded.');
      }
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: ['krvr-activity-${widget.session.id}.png'],
          sharePositionOrigin: origin,
        ),
      );
    } on Object catch (error, stackTrace) {
      debugPrint('Activity image sharing failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share the activity image.')),
        );
      }
    } finally {
      image?.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: 340,
                padding: const EdgeInsets.all(16),
                color: const Color(0xFF090D16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'KRVR',
                      style: TextStyle(
                        color: SpacePalette.orange,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        fontFamily: krvrDisplayFontFamily,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      session.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      session.dateLabel,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    AspectRatio(
                      aspectRatio: 1.7,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: RawImage(image: _mapImage, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _DetailStatsGrid(
                      metrics: [
                        (
                          'Distance',
                          session.distanceKm == null
                              ? 'Unavailable'
                              : '${session.distanceKm!.toStringAsFixed(2)} km',
                        ),
                        ('Vertical', '${session.verticalDropM} m'),
                        (
                          'Max speed',
                          '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                        ),
                        ('Time', session.durationLabel),
                        (
                          'Runs (est.)',
                          session.runs?.toString() ?? 'Unavailable',
                        ),
                        (
                          'Downhill',
                          '${session.downhillDistanceKm.toStringAsFixed(2)} km',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share),
              label: const Text('Share activity'),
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
    this.rounded = true,
  });
  final List<LatLng> route;
  final List<List<LatLng>>? segments;
  final LatLng? selected;
  final TileProvider? tileProvider;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final routeSegments = segments ?? [route];
    final mapRoute = routeSegments.expand((segment) => segment).toList();
    if (mapRoute.isEmpty) {
      return const ColoredBox(
        color: SpacePalette.surface,
        child: Center(child: Text('No recorded route is available')),
      );
    }
    final distinct = mapRoute.any((point) => point != mapRoute.first);
    return ClipRRect(
      borderRadius: BorderRadius.circular(rounded ? 14 : 0),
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
        if (value(points[i])?.isFinite == true) i,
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

            final selectedFraction =
                selected != null && valid.contains(selected)
                ? _chartFraction(points, valid, selected!)
                : null;
            final tooltipWidth = math.min(110.0, constraints.maxWidth);
            return GestureDetector(
              key: ValueKey('history-chart-$title'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (event) => select(event.localPosition),
              onHorizontalDragStart: (event) => select(event.localPosition),
              onHorizontalDragUpdate: (event) => select(event.localPosition),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ChartPainter(points, valid, value, selected),
                      ),
                    ),
                    if (selectedFraction != null && selectedValue != null)
                      Positioned(
                        left:
                            (selectedFraction * constraints.maxWidth -
                                    tooltipWidth / 2)
                                .clamp(
                                  0.0,
                                  constraints.maxWidth - tooltipWidth,
                                ),
                        top: 0,
                        width: tooltipWidth,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF273244),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(
                                '${selectedValue.toStringAsFixed(1)} ${title.startsWith('Speed') ? 'km/h' : 'm'}',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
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

double _chartFraction(List<HistoryPoint> points, List<int> valid, int index) {
  final start = points[valid.first].time.millisecondsSinceEpoch;
  final end = points[valid.last].time.millisecondsSinceEpoch;
  if (end <= start) {
    final span = valid.last - valid.first;
    return span == 0 ? 0.5 : (index - valid.first) / span;
  }
  return ((points[index].time.millisecondsSinceEpoch - start) / (end - start))
      .clamp(0.0, 1.0);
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
    Offset offset(int index) {
      final x = _chartFraction(points, valid, index);
      final y = maxValue == minValue
          ? 0.5
          : (value(points[index])! - minValue) / (maxValue - minValue);
      return Offset(x * size.width, size.height - 8 - y * (size.height - 16));
    }

    final path = Path();
    final fill = Path();
    int? previousIndex;
    Offset? lastPoint;
    void closeFill() {
      if (lastPoint != null) {
        fill.lineTo(lastPoint.dx, size.height);
        fill.close();
      }
    }

    for (final index in valid) {
      final point = offset(index);
      if (previousIndex == null ||
          index != previousIndex + 1 ||
          points[index].startsNewSegment ||
          points[index].time.difference(points[previousIndex].time) >
              historyTrackSegmentGap ||
          points[index].time.difference(points[previousIndex].time) <=
              Duration.zero) {
        closeFill();
        path.moveTo(point.dx, point.dy);
        fill.moveTo(point.dx, size.height);
        fill.lineTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
        fill.lineTo(point.dx, point.dy);
      }
      previousIndex = index;
      lastPoint = point;
    }
    closeFill();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x80FF7A1A), Color(0x08111827)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = SpacePalette.orange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (selected != null && valid.contains(selected)) {
      final point = offset(selected!);
      canvas.drawLine(
        Offset(point.dx, 0),
        Offset(point.dx, size.height),
        Paint()
          ..color = Colors.white38
          ..strokeWidth = 1,
      );
      canvas.drawCircle(point, 5, Paint()..color = SpacePalette.orange);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) => true;
}
