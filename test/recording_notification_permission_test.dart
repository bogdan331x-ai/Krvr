import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_ski/services/recording_notification_permission.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('krvr/recording_notification_permission');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const permission = RecordingNotificationPermission();

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('returns the notification permission decision', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'requestPermission');
      return false;
    });
    expect(await permission.request(), isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async => true);
    expect(await permission.request(), isTrue);
  });

  test('reports an invalid or failed native response', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    await expectLater(permission.request(), throwsStateError);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'request_failed');
    });
    await expectLater(permission.request(), throwsA(isA<PlatformException>()));
  });
}
