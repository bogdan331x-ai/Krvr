import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

abstract final class MapConfig {
  static const _defaultMonochromeStyleUrl =
      'mapbox://styles/bogdan331x/cgczzivevrpdbztgldg8vghxb';
  static const _configuredMonochromeStyleUrl = String.fromEnvironment(
    'MAPBOX_STYLE_MONOCHROME',
  );
  static const accessToken = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');
  static const missingAccessTokenMessage =
      'MAPBOX_ACCESS_TOKEN is missing. Rebuild with '
      '--dart-define-from-file=mapbox.local.json using a public token.';
  static const _channel = MethodChannel('krvr/map_config');

  static String get monochromeStyleUrl => _configuredMonochromeStyleUrl.isEmpty
      ? _defaultMonochromeStyleUrl
      : _configuredMonochromeStyleUrl;

  @visibleForTesting
  static Future<String> resolveAccessToken() async {
    var token = accessToken;
    if (token.isEmpty &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        token = await _channel.invokeMethod<String>('getAccessToken') ?? '';
      } on PlatformException catch (error, stackTrace) {
        debugPrint('Mapbox token configuration failed: $error\n$stackTrace');
      } on MissingPluginException catch (error, stackTrace) {
        debugPrint(
          'Mapbox token configuration unavailable: $error\n$stackTrace',
        );
      }
    }
    return token;
  }

  static Future<void> configure() async {
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    final token = await resolveAccessToken();
    if (token.isEmpty) {
      debugPrint(missingAccessTokenMessage);
      return;
    }
    MapboxOptions.setAccessToken(token);
  }
}
