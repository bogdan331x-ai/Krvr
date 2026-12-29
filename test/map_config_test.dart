import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/config/map_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Monochrome style can be overridden at build time', () {
    const override = String.fromEnvironment('MAPBOX_STYLE_MONOCHROME');
    expect(
      MapConfig.monochromeStyleUrl,
      override.isEmpty
          ? 'mapbox://styles/mapbox/outdoors-v12'
          : override,
    );
  });

  test('Android reads the native token when no Dart define is set', () async {
    if (MapConfig.accessToken.isNotEmpty) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('krvr/map_config');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getAccessToken');
      return 'pk.native-test-token';
    });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    expect(await MapConfig.resolveAccessToken(), 'pk.native-test-token');
  });

  test('Missing token logs the required build define', () async {
    if (MapConfig.accessToken.isNotEmpty) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('krvr/map_config');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    final messages = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
      debugPrint = previousDebugPrint;
    });

    await MapConfig.configure();

    expect(messages, hasLength(1));
    expect(messages.single, contains('MAPBOX_ACCESS_TOKEN'));
    expect(messages.single, contains('--dart-define-from-file='));
  });

  test('Missing native channel is a silent token fallback', () async {
    if (MapConfig.accessToken.isNotEmpty) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('krvr/map_config');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw MissingPluginException();
    });
    final messages = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
      debugPrint = previousDebugPrint;
    });

    expect(await MapConfig.resolveAccessToken(), isEmpty);
    expect(messages, isEmpty);
  });

  test(
    'Dart-defined token takes priority over Android configuration',
    () async {
      if (MapConfig.accessToken.isEmpty) return;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('krvr/map_config');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var requestedNativeToken = false;
      messenger.setMockMethodCallHandler(channel, (_) async {
        requestedNativeToken = true;
        return 'pk.native-test-token';
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      expect(await MapConfig.resolveAccessToken(), MapConfig.accessToken);
      expect(requestedNativeToken, isFalse);
    },
  );
}
