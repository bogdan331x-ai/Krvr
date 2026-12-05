import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperature,
    required this.humidity,
    required this.windSpeed,
    required this.snowDepth,
    required this.code,
  });

  final double? temperature;
  final double? humidity;
  final double? windSpeed;
  final double? snowDepth;
  final int? code;

  String get condition {
    final value = code;
    if (value == null) return 'Unavailable';
    if (value == 0) return 'Clear';
    if (value >= 1 && value <= 3) return 'Cloudy';
    if (value == 45 || value == 48) return 'Fog';
    if ((value >= 71 && value <= 77) || value == 85 || value == 86) {
      return 'Snow';
    }
    if (value >= 95 && value <= 99) return 'Thunderstorm';
    if ((value >= 51 && value <= 67) || (value >= 80 && value <= 82)) {
      return 'Rain';
    }
    return 'Unavailable';
  }

  Map<String, Object?> toJson() => {
    'temperature': temperature,
    'humidity': humidity,
    'windSpeed': windSpeed,
    'snowDepth': snowDepth,
    'code': code,
  };

  static WeatherSnapshot? fromJson(Object? value) {
    if (value is! Map) return null;
    double? number(Object? value) =>
        value is num && value.isFinite ? value.toDouble() : null;
    return WeatherSnapshot(
      temperature: number(value['temperature']),
      humidity: number(value['humidity']),
      windSpeed: number(value['windSpeed']),
      snowDepth: number(value['snowDepth']),
      code: value['code'] is num ? (value['code'] as num).toInt() : null,
    );
  }
}

class WeatherService {
  const WeatherService();

  Future<WeatherSnapshot> fetch(double latitude, double longitude) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '$latitude',
      'longitude': '$longitude',
      'current': 'temperature_2m,relative_humidity_2m,wind_speed_10m,snow_depth,weather_code',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Weather service returned HTTP ${response.statusCode}.');
    }
    final json = jsonDecode(response.body);
    if (json is! Map || json['current'] is! Map) {
      throw const FormatException('Invalid weather response.');
    }
    final current = json['current'] as Map;
    return WeatherSnapshot.fromJson({
      'temperature': current['temperature_2m'],
      'humidity': current['relative_humidity_2m'],
      'windSpeed': current['wind_speed_10m'],
      'snowDepth': current['snow_depth'],
      'code': current['weather_code'],
    })!;
  }
}
