import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ski_map_data.dart';
import 'resort_index.dart';

class ResortDataService {
  ResortDataService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, Future<SkiMapDataset>> _loading = {};
  Future<void> _cacheWrites = Future.value();
  static const _cacheListKey = 'resort-detail-cache-v2';
  static const _cachePrefix = 'resort-detail-v2-';
  static const _cacheLimit = 12;

  Future<SkiMapDataset> load(Resort resort) {
    return _loading.putIfAbsent(resort.id, () async {
      try {
        return await _load(resort);
      } finally {
        _loading.remove(resort.id);
      }
    });
  }

  Future<SkiMapDataset> _load(Resort resort) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } on Object catch (error, stackTrace) {
      debugPrint('Resort cache unavailable: $error\n$stackTrace');
    }
    final key = '$_cachePrefix${resort.id}';
    final cached = prefs?.getString(key);
    if (cached != null) {
      try {
        final parsed = await _parseResortDetail(cached, resort.id);
        debugPrint(
          'Resort detail source=cache key=$key resort=${resort.id} '
          'bytes=${cached.length}',
        );
        _logTargetSegments(parsed, resort.id, 'cache');
        return parsed;
      } on FormatException catch (error) {
        debugPrint('Invalid cached resort ${resort.id}: $error');
        await prefs!.remove(key);
      }
    }
    final uri = Uri.https(
      'raw.githubusercontent.com',
      '/bogdan331x-ai/krvr-resorts-data/refs/heads/main/output/resorts/${resort.id}.json',
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError('Resort data request failed (${response.statusCode})');
    }
    final raw = utf8.decode(response.bodyBytes);
    final parsed = await _parseResortDetail(raw, resort.id);
    debugPrint(
      'Resort detail source=remote url=$uri resort=${resort.id} '
      'bytes=${raw.length} status=${response.statusCode}',
    );
    _logTargetSegments(parsed, resort.id, 'remote');
    if (prefs != null) {
      final cachePrefs = prefs;
      _cacheWrites = _cacheWrites
          .then((_) async {
            final ids = cachePrefs.getStringList(_cacheListKey) ?? <String>[];
            ids.remove(resort.id);
            ids.add(resort.id);
            while (ids.length > _cacheLimit) {
              await cachePrefs.remove('$_cachePrefix${ids.removeAt(0)}');
            }
            if (!await cachePrefs.setString(key, raw) ||
                !await cachePrefs.setStringList(_cacheListKey, ids)) {
              throw StateError('Cache write failed');
            }
          })
          .catchError((Object error, StackTrace stackTrace) {
            debugPrint(
              'Could not cache resort ${resort.id}: $error\n$stackTrace',
            );
          });
      await _cacheWrites;
    }
    return parsed;
  }

  void dispose() => _client.close();
}

Future<SkiMapDataset> _parseResortDetail(String raw, String resortId) =>
    Isolate.run(() => parseSkiMapGeoJson(resortDetailAsGeoJson(raw, resortId)));

void _logTargetSegments(SkiMapDataset dataset, String resortId, String source) {
  for (final feature in dataset.features) {
    final name = '${feature.name ?? ''} ${feature.ref ?? ''}'.toLowerCase();
    if (!name.contains('valea soarelui') &&
        !name.contains('vale a soarelui') &&
        !name.contains('variant')) {
      continue;
    }
    final segments = feature.segments
        .map((segment) {
          if (segment.isEmpty) return 'empty';
          return '${segment.length} points, start=${segment.first.latitude},'
              '${segment.first.longitude}; end=${segment.last.latitude},'
              '${segment.last.longitude}';
        })
        .join(' | ');
    debugPrint(
      'Sinaia target source=$source resort=$resortId featureId=${feature.id} '
      'name=${feature.name ?? ""} ref=${feature.ref ?? feature.pisteRef ?? ""} '
      'pisteType=${feature.pisteType ?? "unknown"} $segments',
    );
  }
}

String resortDetailAsGeoJson(String raw, String resortId) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map ||
      decoded['id'] != resortId ||
      decoded['runs'] is! List ||
      decoded['lifts'] is! List) {
    throw const FormatException('Invalid resort detail');
  }
  final features = <Map<String, Object?>>[];
  for (final kind in ['runs', 'lifts']) {
    final entries = decoded[kind] as List;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry is! Map || entry['coords'] is! List) continue;
      final coords = (entry['coords'] as List)
          .where(
            (point) =>
                point is List &&
                point.length >= 2 &&
                point[0] is num &&
                point[1] is num,
          )
          .toList();
      if (coords.length < 2) continue;
      final name = entry['name']?.toString() ?? '';
      final nameLower = name.toLowerCase();
      if (nameLower.contains('valea soarelui') ||
          nameLower.contains('variant')) {
        debugPrint(
          'Resort JSON target $kind ID=$resortId-$kind-$i name=$name '
          'difficulty=${entry['difficulty'] ?? ""} '
          'start=${coords.first} end=${coords.last} points=${coords.length}',
        );
      }
      features.add({
        'type': 'Feature',
        'id': '$resortId-$kind-$i',
        'properties': {
          'name': entry['name'],
          if (kind == 'runs') ...{
            'piste:type': entry['pisteType'] ??
                entry['piste_type'] ??
                entry['type'] ??
                'downhill',
            'piste:difficulty': entry['difficulty'],
            if (entry['ref'] != null) 'piste:ref': entry['ref'],
          } else ...{
            'aerialway': entry['type'] ?? 'lift',
            if (entry['ref'] != null) 'ref': entry['ref'],
          },
        },
        'geometry': {'type': 'LineString', 'coordinates': coords},
      });
    }
  }
  return jsonEncode({'type': 'FeatureCollection', 'features': features});
}
