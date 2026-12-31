import 'package:flutter/services.dart';

class RecordingNotificationPermission {
  const RecordingNotificationPermission([
    this._channel = const MethodChannel(
      'krvr/recording_notification_permission',
    ),
  ]);

  final MethodChannel _channel;

  /// Whether Android exempts the app from battery optimization, which Samsung
  /// calls "Unrestricted".
  Future<bool> isBatteryUnrestricted() async =>
      await _channel.invokeMethod<bool>('isBatteryUnrestricted') ?? true;

  Future<bool> request() async {
    final granted = await _channel.invokeMethod<bool>('requestPermission');
    if (granted == null) {
      throw StateError(
        'Android did not return notification permission status.',
      );
    }
    return granted;
  }
}
