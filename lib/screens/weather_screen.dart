import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';
import '../services/resort_index.dart';
import '../theme/space_theme.dart';
import '../widgets/resort_search.dart';

const _weatherInk = SpacePalette.background;
const _weatherCard = Color(0xB8141B2D);
const _weatherGold = SpacePalette.orange;
const _weatherBlue = SpacePalette.blue;
const _weatherMuted = SpacePalette.muted;
const _weatherText = SpacePalette.text;

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    required this.name,
    required this.location,
    required this.latitude,
    required this.longitude,
    required this.elevationM,
    this.resortIndex,
    this.resortIndexError,
    this.weatherLoader,
    this.initialResort,
    this.onResortSelected,
    this.homeResortId,
    this.onToggleHome,
    this.homePinEnabled = true,
  });

  final String name;
  final String location;
  final double latitude;
  final double longitude;
  final int? elevationM;
  final ResortIndex? resortIndex;
  final String? resortIndexError;
  final Resort? initialResort;
  final ValueChanged<Resort>? onResortSelected;
  final String? homeResortId;
  final void Function(Resort resort, Future<WeatherSnapshot> weather)?
  onToggleHome;
  final bool homePinEnabled;
  final Future<WeatherSnapshot> Function(
    double latitude,
    double longitude, {
    int? elevationM,
  })?
  weatherLoader;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  late Future<WeatherSnapshot> _weather;
  Resort? _selectedResort;

  double get _latitude => _selectedResort?.position.latitude ?? widget.latitude;
  double get _longitude =>
      _selectedResort?.position.longitude ?? widget.longitude;
  String get _name => _selectedResort?.name ?? widget.name;
  String get _location => _selectedResort?.country ?? widget.location;

  @override
  void initState() {
    super.initState();
    _selectedResort = widget.initialResort;
    _load();
  }

  @override
  void didUpdateWidget(covariant WeatherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initial = widget.initialResort;
    final initialChanged =
        oldWidget.initialResort?.id != initial?.id ||
        oldWidget.initialResort?.position != initial?.position;
    if (initialChanged &&
        initial != null &&
        (_selectedResort?.id != initial.id ||
            _selectedResort?.position != initial.position)) {
      _selectedResort = initial;
      _load();
    } else if (initial == null &&
        (initialChanged ||
            oldWidget.latitude != widget.latitude ||
            oldWidget.longitude != widget.longitude ||
            oldWidget.elevationM != widget.elevationM)) {
      _selectedResort = null;
      _load();
    }
  }

  void _load() {
    _weather = (widget.weatherLoader ?? const WeatherService().fetch)(
      _latitude,
      _longitude,
      elevationM: _selectedResort == null ? widget.elevationM : null,
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: ResortSearch(
          index: widget.resortIndex,
          error: widget.resortIndexError,
          onSelected: (resort) {
            setState(() {
              _selectedResort = resort;
              _load();
            });
            widget.onResortSelected?.call(resort);
          },
        ),
      ),
      if (_selectedResort case final resort?)
        if (widget.onToggleHome != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: widget.homePinEnabled
                    ? () => widget.onToggleHome!(resort, _weather)
                    : null,
                icon: Icon(
                  widget.homeResortId == resort.id
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                  size: 18,
                ),
                label: Text(
                  widget.homeResortId == resort.id
                      ? 'Remove from Home'
                      : widget.homeResortId == null
                      ? 'Add to Home'
                      : 'Replace Home location',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _weatherGold,
                  side: BorderSide(color: _weatherGold.withValues(alpha: 0.55)),
                ),
              ),
            ),
          ),
      Expanded(
        child: FutureBuilder<WeatherSnapshot>(
          future: _weather,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: _weatherGold),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, color: _weatherMuted),
                    const SizedBox(height: 8),
                    const Text(
                      'Weather unavailable. Check your connection.',
                      style: TextStyle(color: _weatherText),
                    ),
                    TextButton(
                      onPressed: () => setState(_load),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }
            return _buildWeather(snapshot.data!);
          },
        ),
      ),
    ],
  );

  Widget _buildWeather(WeatherSnapshot weather) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
    children: [
      _buildCurrentWeather(weather),
      const SizedBox(height: 12),
      _buildHourlyCard(weather),
      const SizedBox(height: 12),
      _buildDailyCard(weather),
      const SizedBox(height: 12),
      _buildSnowAndMapCard(weather),
      const SizedBox(height: 12),
      WeatherMetrics(weather: weather),
      const SizedBox(height: 10),
      _SunCard(
        sunrise: weather.sunrise,
        sunset: weather.sunset,
        date: weather.sunrise ?? DateTime.now(),
      ),
      const SizedBox(height: 12),
      const Center(
        child: Text(
          'Live mountain forecast · Open-Meteo',
          style: TextStyle(color: _weatherMuted, fontSize: 11),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => setState(_load),
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh forecast'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _weatherGold,
          side: BorderSide(color: _weatherGold.withValues(alpha: 0.55)),
        ),
      ),
    ],
  );

  Widget _buildCurrentWeather(WeatherSnapshot weather) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xE0263E6C),
          Color(0xD914203B),
          Color(0xDE101525),
          Color(0xE0241720),
        ],
        stops: [0, 0.35, 0.72, 1],
      ),
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      boxShadow: [
        BoxShadow(
          color: _weatherBlue.withValues(alpha: 0.08),
          blurRadius: 28,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.terrain, color: _weatherGold, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _weatherText,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            const Icon(
              Icons.location_on_outlined,
              color: _weatherMuted,
              size: 16,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 27),
          child: Text(
            _location,
            style: const TextStyle(color: _weatherMuted, fontSize: 12),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                _format(weather.temperature, '°'),
                style: const TextStyle(
                  color: _weatherText,
                  fontSize: 68,
                  height: 0.95,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -3,
                ),
              ),
            ),
            Icon(_weatherIcon(weather.code), color: _weatherGold, size: 56),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          weather.condition,
          style: const TextStyle(
            color: _weatherText,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _InlineWeatherValue(
              icon: Icons.arrow_upward,
              label: _format(weather.temperatureMax, '°'),
              color: _weatherGold,
            ),
            _InlineWeatherValue(
              icon: Icons.arrow_downward,
              label: _format(weather.temperatureMin, '°'),
              color: _weatherBlue,
            ),
            _InlineWeatherValue(
              icon: Icons.device_thermostat,
              label: 'Feels like ${_format(weather.feelsLike, '°')}',
              color: _weatherMuted,
            ),
          ],
        ),
      ],
    ),
  );

  Widget _buildHourlyCard(WeatherSnapshot weather) {
    final now = DateTime.now();
    final hours = weather.hourly
        .where(
          (item) => item.time.isAfter(now.subtract(const Duration(hours: 1))),
        )
        .take(24)
        .toList();
    final temperatures = hours
        .map((item) => item.temperature)
        .whereType<double>()
        .toList();
    return _WeatherPanel(
      title: 'HOURLY FORECAST',
      subtitle: hours.isEmpty ? 'Forecast by the hour' : _hourlySummary(hours),
      trailing: const Icon(Icons.chevron_right, color: _weatherMuted, size: 18),
      child: hours.isEmpty
          ? const _UnavailableValue(label: 'Hourly forecast unavailable')
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CustomPaint(
                    size: Size(hours.length * 64.0, 45),
                    painter: _TemperatureLinePainter(temperatures),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final hour in hours)
                        SizedBox(
                          width: 64,
                          child: Column(
                            children: [
                              Text(
                                hour.time.hour == now.hour
                                    ? 'Now'
                                    : _hourLabel(hour.time),
                                style: const TextStyle(
                                  color: _weatherMuted,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Icon(
                                _weatherIcon(hour.code),
                                color: _weatherGold,
                                size: 20,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                _format(hour.temperature, '°'),
                                style: const TextStyle(
                                  color: _weatherText,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if ((hour.precipitationProbability ?? 0) > 0)
                                Text(
                                  '${hour.precipitationProbability!.round()}%',
                                  style: const TextStyle(
                                    color: _weatherBlue,
                                    fontSize: 10,
                                  ),
                                )
                              else
                                const SizedBox(height: 12),
                              Text(
                                '${(hour.precipitation ?? 0).toStringAsFixed(1)} mm',
                                style: const TextStyle(
                                  color: _weatherMuted,
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDailyCard(WeatherSnapshot weather) {
    final now = DateTime.now();
    final days = weather.daily;
    return _WeatherPanel(
      title: 'DAILY FORECAST',
      subtitle: 'Yesterday · Today · 7-day outlook',
      child: days.isEmpty
          ? const _UnavailableValue(label: 'Daily forecast unavailable')
          : Column(
              children: [
                for (var index = 0; index < days.length; index++)
                  _DailyWeatherRow(
                    weather: days[index],
                    label: _dayLabel(days[index].date, now),
                    isLast: index == days.length - 1,
                  ),
              ],
            ),
    );
  }

  Widget _buildSnowAndMapCard(WeatherSnapshot weather) => Column(
    children: [
      _WeatherPanel(
        title: 'SNOW & PISTE CONDITIONS',
        subtitle: 'At $_location',
        leading: const Icon(Icons.ac_unit, color: _weatherBlue, size: 19),
        child: Row(
          children: [
            Expanded(child: _SnowDepthValue(depthM: weather.snowDepth)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ConditionLine(
                    icon: Icons.cloud_outlined,
                    label: weather.condition,
                  ),
                  const SizedBox(height: 10),
                  _ConditionLine(
                    icon: Icons.air,
                    label:
                        '${_format(weather.windSpeed, 'km/h')} · ${_compass(weather.windDirection)}',
                  ),
                  const SizedBox(height: 10),
                  _ConditionLine(
                    icon: Icons.water_outlined,
                    label: '${_format(weather.precipitation, 'mm')} precip.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      _WeatherPanel(
        title: 'RADAR & PISTE MAP',
        subtitle: 'Live conditions at the mountain point',
        leading: const Icon(Icons.radar, color: _weatherGold, size: 19),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 185,
            child: FlutterMap(
              key: ValueKey('$_latitude,$_longitude'),
              options: MapOptions(
                initialCenter: LatLng(_latitude, _longitude),
                initialZoom: 10,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.flutter_application_ski',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(_latitude, _longitude),
                      width: 46,
                      height: 46,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: _weatherGold,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black54, blurRadius: 10),
                          ],
                        ),
                        child: Icon(
                          Icons.downhill_skiing,
                          color: _weatherInk,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  String _hourlySummary(List<HourlyWeather> hours) {
    final precipitation = hours
        .map((item) => item.precipitationProbability ?? 0)
        .fold<double>(0, math.max);
    if (precipitation >= 50) {
      return 'Snow or rain likely · up to ${precipitation.round()}%';
    }
    final temperatures = hours
        .map((item) => item.temperature)
        .whereType<double>();
    if (temperatures.isEmpty) return 'Next 24 hours';
    final values = temperatures.toList();
    return 'Next hours · ${values.reduce(math.min).round()}° to ${values.reduce(math.max).round()}°';
  }
}

class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({
    required this.title,
    required this.child,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _weatherCard,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ?leading,
            if (leading != null) const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _weatherGold,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                  if (subtitle case final subtitle?) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _weatherMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class WeatherMetrics extends StatelessWidget {
  const WeatherMetrics({super.key, required this.weather});

  final WeatherSnapshot weather;

  @override
  Widget build(BuildContext context) {
    final pairs = <List<Widget>>[
      [
        _MetricCard(
          icon: Icons.wb_sunny_outlined,
          label: 'UV INDEX',
          value: _format(weather.uvIndex, ''),
          detail: _uvDescription(weather.uvIndex),
          color: _weatherGold,
        ),
        _MetricCard(
          icon: Icons.water_drop_outlined,
          label: 'HUMIDITY',
          value: _format(weather.humidity, '%', decimals: 0),
          detail: 'Relative humidity',
          color: _weatherBlue,
        ),
      ],
      [_WindCard(weather: weather), _PressureCard(pressure: weather.pressure)],
      [
        _MetricCard(
          icon: Icons.visibility_outlined,
          label: 'VISIBILITY',
          value: weather.visibility == null
              ? '—'
              : '${(weather.visibility! / 1000).toStringAsFixed(1)} km',
          detail: 'Mountain visibility',
          color: _weatherBlue,
        ),
        _MetricCard(
          icon: Icons.grain,
          label: 'PRECIPITATION',
          value: _format(weather.precipitation, ' mm'),
          detail: 'Current hour',
          color: _weatherGold,
        ),
      ],
    ];
    return Column(
      children: [
        for (final pair in pairs) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: pair[0]),
                const SizedBox(width: 12),
                Expanded(child: pair[1]),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 142),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _weatherCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _weatherMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.65,
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              color: _weatherText,
              fontSize: 23,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _weatherMuted, fontSize: 10),
        ),
      ],
    ),
  );
}

class _WindCard extends StatelessWidget {
  const _WindCard({required this.weather});

  final WeatherSnapshot weather;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 142),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _weatherCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.air, size: 17, color: _weatherBlue),
            SizedBox(width: 7),
            Expanded(
              child: Text(
                'WIND',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _weatherMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.65,
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        Row(
          children: [
            Transform.rotate(
              angle: (weather.windDirection ?? 0) * math.pi / 180,
              child: const Icon(
                Icons.navigation,
                size: 29,
                color: _weatherGold,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _format(weather.windSpeed, 'km/h'),
                      style: const TextStyle(
                        color: _weatherText,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${_compass(weather.windDirection)} direction',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _weatherMuted, fontSize: 10),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Spacer(),
      ],
    ),
  );
}

class _PressureCard extends StatelessWidget {
  const _PressureCard({required this.pressure});

  final double? pressure;

  @override
  Widget build(BuildContext context) {
    final pressureValue = pressure;
    return Container(
      constraints: const BoxConstraints(minHeight: 142),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _weatherCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.speed, size: 17, color: _weatherGold),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'PRESSURE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _weatherMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.65,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 60,
                height: 60,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: pressureValue == null
                          ? null
                          : ((pressureValue - 900) / 150)
                                .clamp(0, 1)
                                .toDouble(),
                      strokeWidth: 5,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      valueColor: const AlwaysStoppedAnimation(_weatherGold),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          pressureValue == null
                              ? '—'
                              : pressureValue.round().toString(),
                          maxLines: 1,
                          style: const TextStyle(
                            color: _weatherText,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          const Center(
            child: Text(
              'hPa · sea-level',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _weatherMuted, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyWeatherRow extends StatelessWidget {
  const _DailyWeatherRow({
    required this.weather,
    required this.label,
    required this.isLast,
  });

  final DailyWeather weather;
  final String label;
  final bool isLast;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: BoxDecoration(
      border: isLast
          ? null
          : Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
            ),
    ),
    child: Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: const TextStyle(
              color: _weatherText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if ((weather.precipitationProbability ?? 0) > 0)
          Expanded(
            flex: 2,
            child: Row(
              children: [
                const Icon(Icons.water_drop, color: _weatherBlue, size: 12),
                const SizedBox(width: 3),
                Text(
                  '${weather.precipitationProbability!.round()}%',
                  style: const TextStyle(color: _weatherBlue, fontSize: 10),
                ),
              ],
            ),
          )
        else
          const Spacer(flex: 2),
        Icon(_weatherIcon(weather.code), color: _weatherGold, size: 19),
        const SizedBox(width: 10),
        SizedBox(
          width: 30,
          child: Text(
            _format(weather.temperatureMax, '°'),
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _weatherText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 9),
        SizedBox(
          width: 30,
          child: Text(
            _format(weather.temperatureMin, '°'),
            textAlign: TextAlign.end,
            style: const TextStyle(color: _weatherMuted, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

class _SnowDepthValue extends StatelessWidget {
  const _SnowDepthValue({required this.depthM});

  final double? depthM;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'SNOW DEPTH',
        style: TextStyle(
          color: _weatherMuted,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
        ),
      ),
      const SizedBox(height: 7),
      Text(
        depthM == null ? '—' : '${(depthM! * 100).round()} cm',
        style: const TextStyle(
          color: _weatherText,
          fontSize: 26,
          fontWeight: FontWeight.w600,
        ),
      ),
      const Text(
        'at ski elevation',
        style: TextStyle(color: _weatherMuted, fontSize: 10),
      ),
    ],
  );
}

class _ConditionLine extends StatelessWidget {
  const _ConditionLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: _weatherBlue, size: 15),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _weatherText, fontSize: 11),
        ),
      ),
    ],
  );
}

class _InlineWeatherValue extends StatelessWidget {
  const _InlineWeatherValue({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 3),
      Text(label, style: const TextStyle(color: _weatherText, fontSize: 11)),
    ],
  );
}

class _SunCard extends StatelessWidget {
  const _SunCard({
    required this.sunrise,
    required this.sunset,
    required this.date,
  });

  final DateTime? sunrise;
  final DateTime? sunset;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final moon = _moonPhase(date);
    return _WeatherPanel(
      title: 'SUNRISE / SUNSET',
      subtitle: 'Sun & moon',
      leading: const Icon(Icons.wb_twilight, color: _weatherGold, size: 19),
      child: Column(
        children: [
          SizedBox(
            height: 78,
            width: double.infinity,
            child: CustomPaint(painter: _SunArcPainter()),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _SunTime(label: 'SUNRISE', time: sunrise),
              Row(
                children: [
                  const Icon(
                    Icons.nightlight_round,
                    color: _weatherGold,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    moon,
                    style: const TextStyle(color: _weatherMuted, fontSize: 10),
                  ),
                ],
              ),
              _SunTime(label: 'SUNSET', time: sunset),
            ],
          ),
        ],
      ),
    );
  }
}

class _SunTime extends StatelessWidget {
  const _SunTime({required this.label, required this.time});

  final String label;
  final DateTime? time;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: _weatherMuted,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        time == null ? '—' : _hourLabel(time!),
        style: const TextStyle(
          color: _weatherText,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _TemperatureLinePainter extends CustomPainter {
  const _TemperatureLinePainter(this.values);

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final range = math.max(maxValue - minValue, 1);
    final points = <Offset>[
      for (var index = 0; index < values.length; index++)
        Offset(
          index * size.width / (values.length - 1),
          size.height -
              ((values[index] - minValue) / range * (size.height - 8)) -
              4,
        ),
    ];
    final path = ui.Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = _weatherGold
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 2.5, Paint()..color = _weatherGold);
    }
  }

  @override
  bool shouldRepaint(covariant _TemperatureLinePainter oldDelegate) =>
      oldDelegate.values != values;
}

class _SunArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final arcRect = Rect.fromLTWH(16, 8, size.width - 32, size.height * 1.8);
    final path = ui.Path()..addArc(arcRect, math.pi, math.pi);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final sunX = size.width / 2;
    canvas.drawCircle(
      Offset(sunX, size.height * 0.7),
      9,
      Paint()
        ..shader =
            const RadialGradient(colors: [_weatherGold, Color(0x00FF7A1A)])
                .createShader(
                  Rect.fromCircle(
                    center: Offset(sunX, size.height * 0.7),
                    radius: 20,
                  ),
                ),
    );
    canvas.drawLine(
      Offset(size.width * 0.12, size.height * 0.82),
      Offset(size.width * 0.88, size.height * 0.82),
      Paint()
        ..color = _weatherGold.withValues(alpha: 0.4)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _UnavailableValue extends StatelessWidget {
  const _UnavailableValue({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(label, style: const TextStyle(color: _weatherMuted)),
  );
}

String _format(double? value, String unit, {int decimals = 1}) =>
    value == null ? '—' : '${value.toStringAsFixed(decimals)}$unit';

String _hourLabel(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:00';

String _dayLabel(DateTime date, DateTime now) {
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    return 'Today';
  }
  final yesterday = now.subtract(const Duration(days: 1));
  if (date.year == yesterday.year &&
      date.month == yesterday.month &&
      date.day == yesterday.day) {
    return 'Yesterday';
  }
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return days[date.weekday - 1];
}

String _compass(double? direction) {
  if (direction == null) return '—';
  const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  return directions[((direction % 360) / 45).round() % directions.length];
}

String _uvDescription(double? value) {
  if (value == null) return 'UV unavailable';
  if (value < 3) return 'Low';
  if (value < 6) return 'Moderate';
  if (value < 8) return 'High';
  if (value < 11) return 'Very high';
  return 'Extreme';
}

String _moonPhase(DateTime date) {
  final knownNewMoon = DateTime.utc(2000, 1, 6, 18, 14);
  final phase =
      ((date.toUtc().difference(knownNewMoon).inDays % 29.53059) / 29.53059 +
          1) %
      1;
  if (phase < 0.04 || phase > 0.96) return 'New moon';
  if ((phase - 0.25).abs() < 0.04) return 'First quarter';
  if ((phase - 0.5).abs() < 0.04) return 'Full moon';
  if ((phase - 0.75).abs() < 0.04) return 'Last quarter';
  return phase < 0.5 ? 'Waxing moon' : 'Waning moon';
}

IconData _weatherIcon(int? code) {
  if (code == null) return Icons.cloud_off_outlined;
  if (code == 0) return Icons.wb_sunny_outlined;
  if (code <= 2) return Icons.wb_cloudy_outlined;
  if (code == 45 || code == 48) return Icons.foggy;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return Icons.ac_unit;
  }
  if (code >= 95) return Icons.thunderstorm_outlined;
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
    return Icons.grain;
  }
  return Icons.cloud_outlined;
}
