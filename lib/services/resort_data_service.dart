import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ski_map_data.dart';
import 'resort_index.dart';

class ResortDataService {
  ResortDataService({
    http.Client? client,
    this.onRefreshed,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;
  final void Function(Resort, SkiMapDataset)? onRefreshed;
  final Map<String, Future<SkiMapDataset>> _loading = {};
  final Map<String, _CachedResort> _memory = {};
  final Set<String> _refreshing = {};
  final Map<String, DateTime> _refreshRetryAfter = {};
  Future<void> _cacheWrites = Future.value();
  static const _cacheListKey = 'resort-detail-cache-v2';
  static const _cachePrefix = 'resort-detail-v2-';
  static const _cacheLimit = 12;
  static const _cacheTtl = Duration(days: 7);

  Future<SkiMapDataset> load(Resort resort) {
    final cached = _memory[resort.id];
    if (cached != null) {
      refreshIfExpired(resort);
      return Future.value(cached.dataset);
    }
    return _loading.putIfAbsent(resort.id, () async {
      try {
        return await _load(resort);
      } finally {
        _loading.remove(resort.id);
      }
    });
  }

  void refreshIfExpired(Resort resort) {
    final cached = _memory[resort.id];
    if (cached != null &&
        (cached.savedAt == null ||
            _clock().difference(cached.savedAt!) >= _cacheTtl)) {
      _refreshInBackground(resort, cached.prefs);
    }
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
        final savedAt = prefs?.getInt('$key-saved-at');
        _memory[resort.id] = _CachedResort(
          parsed,
          cached,
          savedAt == null ? null : DateTime.fromMillisecondsSinceEpoch(savedAt),
          prefs,
        );
        refreshIfExpired(resort);
        return parsed;
      } on FormatException catch (error) {
        debugPrint('Invalid cached resort ${resort.id}: $error');
        await prefs!.remove(key);
      }
    }
    return _loadRemote(resort, prefs);
  }

  void _refreshInBackground(Resort resort, SharedPreferences? prefs) {
    final retryAfter = _refreshRetryAfter[resort.id];
    if (retryAfter != null && _clock().isBefore(retryAfter)) return;
    if (!_refreshing.add(resort.id)) return;
    final previous = _memory[resort.id]?.dataset;
    _loadRemote(resort, prefs)
        .then<void>((dataset) {
          _refreshRetryAfter.remove(resort.id);
          if (!identical(previous, dataset)) onRefreshed?.call(resort, dataset);
        })
        .catchError((Object error, StackTrace stackTrace) {
          _refreshRetryAfter[resort.id] = _clock().add(
            const Duration(seconds: 30),
          );
          debugPrint(
            'Could not refresh cached resort ${resort.id}: $error\n$stackTrace',
          );
        })
        .whenComplete(() => _refreshing.remove(resort.id));
  }

  Future<SkiMapDataset> _loadRemote(
    Resort resort,
    SharedPreferences? prefs,
  ) async {
    final key = '$_cachePrefix${resort.id}';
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
    final previous = _memory[resort.id];
    final parsed = previous != null && previous.raw == raw
        ? previous.dataset
        : await _parseResortDetail(raw, resort.id);
    final savedAt = _clock();
    _memory[resort.id] = _CachedResort(parsed, raw, savedAt, prefs);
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
              final oldKey = '$_cachePrefix${ids.removeAt(0)}';
              await cachePrefs.remove(oldKey);
              await cachePrefs.remove('$oldKey-saved-at');
            }
            if (!await cachePrefs.setString(key, raw) ||
                !await cachePrefs.setInt(
                  '$key-saved-at',
                  savedAt.millisecondsSinceEpoch,
                ) ||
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

class _CachedResort {
  const _CachedResort(this.dataset, this.raw, this.savedAt, this.prefs);

  final SkiMapDataset dataset;
  final String raw;
  final DateTime? savedAt;
  final SharedPreferences? prefs;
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
            'piste:type':
                entry['pisteType'] ??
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
