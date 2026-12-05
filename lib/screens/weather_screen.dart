import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final double latitude;
  final double longitude;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  late Future<WeatherSnapshot> _weather;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WeatherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      _load();
    }
  }

  void _load() {
    _weather = const WeatherService().fetch(widget.latitude, widget.longitude);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WeatherSnapshot>(
    future: _weather,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Weather unavailable. Check your connection.'),
              TextButton(
                onPressed: () => setState(_load),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      }
      final weather = snapshot.data!;
      String format(double? value, String unit) =>
          value == null ? 'Unavailable' : '${value.toStringAsFixed(1)} $unit';
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 112),
        children: [
          Text(
            'Weather · ${widget.name}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          Text(
            weather.condition,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          for (final entry in {
            'Temperature': format(weather.temperature, '°C'),
            'Snow depth': format(
              weather.snowDepth == null ? null : weather.snowDepth! * 100,
              'cm',
            ),
            'Wind': format(weather.windSpeed, 'km/h'),
            'Humidity': format(weather.humidity, '%'),
          }.entries)
            Card(
              child: ListTile(
                title: Text(entry.key),
                trailing: Text(entry.value),
              ),
            ),
          const Text(
            'Weather data: Open-Meteo',
            style: TextStyle(color: Colors.white70),
          ),
          TextButton(
            onPressed: () => setState(_load),
            child: const Text('Refresh'),
          ),
        ],
      );
    },
  );
}
