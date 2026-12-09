import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.temperature,
    required this.precipitationProbability,
    required this.precipitation,
    required this.code,
    this.feelsLike,
    this.humidity,
    this.windSpeed,
    this.windDirection,
    this.snowDepth,
    this.dewPoint,
    this.pressure,
    this.visibility,
    this.uvIndex,
  });

  final DateTime time;
  final double? temperature;
  final double? feelsLike;
  final double? precipitationProbability;
  final double? precipitation;
  final double? humidity;
  final double? windSpeed;
  final double? windDirection;
  final double? snowDepth;
  final double? dewPoint;
  final double? pressure;
  final double? visibility;
  final double? uvIndex;
  final int? code;

  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'temperature': temperature,
    'feelsLike': feelsLike,
    'precipitationProbability': precipitationProbability,
    'precipitation': precipitation,
    'humidity': humidity,
    'windSpeed': windSpeed,
    'windDirection': windDirection,
    'snowDepth': snowDepth,
    'dewPoint': dewPoint,
    'pressure': pressure,
    'visibility': visibility,
    'uvIndex': uvIndex,
    'code': code,
  };

  static HourlyWeather? fromJson(Object? value) {
    if (value is! Map) return null;
    final time = DateTime.tryParse(value['time'] as String? ?? '');
    if (time == null) return null;
    return HourlyWeather(
      time: time,
      temperature: _weatherNumber(value['temperature']),
      feelsLike: _weatherNumber(value['feelsLike']),
      precipitationProbability: _weatherNumber(
        value['precipitationProbability'],
      ),
      precipitation: _weatherNumber(value['precipitation']),
      humidity: _weatherNumber(value['humidity']),
      windSpeed: _weatherNumber(value['windSpeed']),
      windDirection: _weatherNumber(value['windDirection']),
      snowDepth: _weatherNumber(value['snowDepth']),
      dewPoint: _weatherNumber(value['dewPoint']),
      pressure: _weatherNumber(value['pressure']),
      visibility: _weatherNumber(value['visibility']),
      uvIndex: _weatherNumber(value['uvIndex']),
      code: value['code'] is num ? (value['code'] as num).toInt() : null,
    );
  }
}

class DailyWeather {
  const DailyWeather({
    required this.date,
    required this.temperatureMax,
    required this.temperatureMin,
    required this.precipitationProbability,
    required this.code,
    required this.sunrise,
    required this.sunset,
  });

  final DateTime date;
  final double? temperatureMax;
  final double? temperatureMin;
  final double? precipitationProbability;
  final int? code;
  final DateTime? sunrise;
  final DateTime? sunset;

  Map<String, Object?> toJson() => {
    'date': date.toIso8601String(),
    'temperatureMax': temperatureMax,
    'temperatureMin': temperatureMin,
    'precipitationProbability': precipitationProbability,
    'code': code,
    'sunrise': sunrise?.toIso8601String(),
    'sunset': sunset?.toIso8601String(),
  };

  static DailyWeather? fromJson(Object? value) {
    if (value is! Map) return null;
    final date = DateTime.tryParse(value['date'] as String? ?? '');
    if (date == null) return null;
    DateTime? dateTime(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;
    return DailyWeather(
      date: date,
      temperatureMax: _weatherNumber(value['temperatureMax']),
      temperatureMin: _weatherNumber(value['temperatureMin']),
      precipitationProbability: _weatherNumber(
        value['precipitationProbability'],
      ),
      code: value['code'] is num ? (value['code'] as num).toInt() : null,
      sunrise: dateTime(value['sunrise']),
      sunset: dateTime(value['sunset']),
    );
  }
}

double? _weatherNumber(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperature,
    required this.humidity,
    required this.windSpeed,
    required this.snowDepth,
    required this.code,
    this.feelsLike,
    this.temperatureMax,
    this.temperatureMin,
    this.precipitation,
    this.windDirection,
    this.dewPoint,
    this.pressure,
    this.visibility,
    this.uvIndex,
    this.sunrise,
    this.sunset,
    this.hourly = const [],
    this.daily = const [],
  });

  final double? temperature;
  final double? feelsLike;
  final double? temperatureMax;
  final double? temperatureMin;
  final double? humidity;
  final double? windSpeed;
  final double? windDirection;
  final double? snowDepth;
  final double? precipitation;
  final double? dewPoint;
  final double? pressure;
  final double? visibility;
  final double? uvIndex;
  final int? code;
  final DateTime? sunrise;
  final DateTime? sunset;
  final List<HourlyWeather> hourly;
  final List<DailyWeather> daily;

  String get condition {
    final value = code;
    if (value == null) return 'Unavailable';
    if (value == 0) return 'Clear';
    if (value == 1) return 'Mostly clear';
    if (value == 2) return 'Partly cloudy';
    if (value == 3) return 'Cloudy';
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
    'feelsLike': feelsLike,
    'temperatureMax': temperatureMax,
    'temperatureMin': temperatureMin,
    'humidity': humidity,
    'windSpeed': windSpeed,
    'windDirection': windDirection,
    'snowDepth': snowDepth,
    'precipitation': precipitation,
    'dewPoint': dewPoint,
    'pressure': pressure,
    'visibility': visibility,
    'uvIndex': uvIndex,
    'code': code,
    'sunrise': sunrise?.toIso8601String(),
    'sunset': sunset?.toIso8601String(),
  };

  static WeatherSnapshot? fromJson(Object? value) {
    if (value is! Map) return null;
    final sunrise = value['sunrise'] is String
        ? DateTime.tryParse(value['sunrise'] as String)
        : null;
    final sunset = value['sunset'] is String
        ? DateTime.tryParse(value['sunset'] as String)
        : null;
    final hourlyValue = value['hourly'];
    final dailyValue = value['daily'];
    return WeatherSnapshot(
      temperature: _weatherNumber(value['temperature']),
      feelsLike: _weatherNumber(value['feelsLike']),
      temperatureMax: _weatherNumber(value['temperatureMax']),
      temperatureMin: _weatherNumber(value['temperatureMin']),
      humidity: _weatherNumber(value['humidity']),
      windSpeed: _weatherNumber(value['windSpeed']),
      windDirection: _weatherNumber(value['windDirection']),
      snowDepth: _weatherNumber(value['snowDepth']),
      precipitation: _weatherNumber(value['precipitation']),
      dewPoint: _weatherNumber(value['dewPoint']),
      pressure: _weatherNumber(value['pressure']),
      visibility: _weatherNumber(value['visibility']),
      uvIndex: _weatherNumber(value['uvIndex']),
      code: value['code'] is num ? (value['code'] as num).toInt() : null,
      sunrise: sunrise,
      sunset: sunset,
      hourly: hourlyValue is List
          ? hourlyValue
                .map(HourlyWeather.fromJson)
                .whereType<HourlyWeather>()
                .toList()
          : const [],
      daily: dailyValue is List
          ? dailyValue
                .map(DailyWeather.fromJson)
                .whereType<DailyWeather>()
                .toList()
          : const [],
    );
  }
}

class WeatherService {
  const WeatherService();

  Future<WeatherSnapshot> fetch(
    double latitude,
    double longitude, {
    int? elevationM,
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '$latitude',
      'longitude': '$longitude',
      if (elevationM != null) 'elevation': '$elevationM',
      'current': 'temperature_2m,apparent_temperature,relative_humidity_2m,pressure_msl,wind_speed_10m,wind_direction_10m,precipitation,weather_code',
      'hourly': 'temperature_2m,apparent_temperature,relative_humidity_2m,dew_point_2m,pressure_msl,visibility,wind_speed_10m,wind_direction_10m,snow_depth,precipitation,precipitation_probability,uv_index,weather_code',
      'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code,sunrise,sunset',
      'past_days': '1',
      'forecast_days': '8',
      'timezone': 'auto',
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
    final hourly = _readHourly(json['hourly']);
    final daily = _readDaily(json['daily']);
    final currentTime = DateTime.tryParse(current['time'] as String? ?? '');
    final currentHour = currentTime == null || hourly.isEmpty
        ? null
        : hourly.reduce(
            (first, second) =>
                first.time.difference(currentTime).inMinutes.abs() <=
                    second.time.difference(currentTime).inMinutes.abs()
                ? first
                : second,
          );
    final today = DateTime.now();
    DailyWeather? todayForecast;
    for (final item in daily) {
      if (item.date.year != today.year ||
          item.date.month != today.month ||
          item.date.day != today.day) {
        continue;
      }
      todayForecast = item;
      break;
    }

    return WeatherSnapshot(
      temperature: _weatherNumber(current['temperature_2m']),
      feelsLike:
          _weatherNumber(current['apparent_temperature']) ??
          currentHour?.feelsLike,
      temperatureMax: todayForecast?.temperatureMax,
      temperatureMin: todayForecast?.temperatureMin,
      humidity:
          _weatherNumber(current['relative_humidity_2m']) ??
          currentHour?.humidity,
      windSpeed:
          _weatherNumber(current['wind_speed_10m']) ?? currentHour?.windSpeed,
      windDirection:
          _weatherNumber(current['wind_direction_10m']) ??
          currentHour?.windDirection,
      snowDepth: currentHour?.snowDepth,
      precipitation:
          _weatherNumber(current['precipitation']) ??
          currentHour?.precipitation,
      dewPoint: currentHour?.dewPoint,
      pressure:
          _weatherNumber(current['pressure_msl']) ?? currentHour?.pressure,
      visibility: currentHour?.visibility,
      uvIndex: currentHour?.uvIndex,
      code: current['weather_code'] is num
          ? (current['weather_code'] as num).toInt()
          : null,
      sunrise: todayForecast?.sunrise,
      sunset: todayForecast?.sunset,
      hourly: hourly,
      daily: daily,
    );
  }

  List<HourlyWeather> _readHourly(Object? value) {
    if (value is! Map) return const [];
    final times = value['time'];
    if (times is! List) return const [];
    final result = <HourlyWeather>[];
    for (var index = 0; index < times.length; index++) {
      final time = DateTime.tryParse(times[index] as String? ?? '');
      if (time == null) continue;
      Object? at(String key) {
        final items = value[key];
        return items is List && index < items.length ? items[index] : null;
      }

      result.add(
        HourlyWeather(
          time: time,
          temperature: _weatherNumber(at('temperature_2m')),
          feelsLike: _weatherNumber(at('apparent_temperature')),
          precipitationProbability: _weatherNumber(
            at('precipitation_probability'),
          ),
          precipitation: _weatherNumber(at('precipitation')),
          humidity: _weatherNumber(at('relative_humidity_2m')),
          windSpeed: _weatherNumber(at('wind_speed_10m')),
          windDirection: _weatherNumber(at('wind_direction_10m')),
          snowDepth: _weatherNumber(at('snow_depth')),
          dewPoint: _weatherNumber(at('dew_point_2m')),
          pressure: _weatherNumber(at('pressure_msl')),
          visibility: _weatherNumber(at('visibility')),
          uvIndex: _weatherNumber(at('uv_index')),
          code: at('weather_code') is num
              ? (at('weather_code') as num).toInt()
              : null,
        ),
      );
    }
    return result;
  }

  List<DailyWeather> _readDaily(Object? value) {
    if (value is! Map) return const [];
    final times = value['time'];
    if (times is! List) return const [];
    final result = <DailyWeather>[];
    for (var index = 0; index < times.length; index++) {
      final date = DateTime.tryParse(times[index] as String? ?? '');
      if (date == null) continue;
      Object? at(String key) {
        final items = value[key];
        return items is List && index < items.length ? items[index] : null;
      }

      DateTime? dateTime(Object? raw) =>
          raw is String ? DateTime.tryParse(raw) : null;
      result.add(
        DailyWeather(
          date: date,
          temperatureMax: _weatherNumber(at('temperature_2m_max')),
          temperatureMin: _weatherNumber(at('temperature_2m_min')),
          precipitationProbability: _weatherNumber(
            at('precipitation_probability_max'),
          ),
          code: at('weather_code') is num
              ? (at('weather_code') as num).toInt()
              : null,
          sunrise: dateTime(at('sunrise')),
          sunset: dateTime(at('sunset')),
        ),
      );
    }
    return result;
  }
}
