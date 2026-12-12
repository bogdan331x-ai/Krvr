import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/firebase_options.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  const iosAppId = String.fromEnvironment('IOS_FIREBASE_APP_ID');

  test('iOS Firebase configuration is validated and loaded', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    if (iosAppId.isEmpty) {
      expect(
        () => DefaultFirebaseOptions.currentPlatform,
        throwsA(isA<StateError>()),
      );
    } else {
      final options = DefaultFirebaseOptions.currentPlatform;
      expect(options.appId, iosAppId);
      expect(
        options.apiKey,
        const String.fromEnvironment('IOS_FIREBASE_API_KEY'),
      );
      expect(
        options.projectId,
        const String.fromEnvironment('IOS_FIREBASE_PROJECT_ID'),
      );
      expect(
        options.messagingSenderId,
        const String.fromEnvironment('IOS_FIREBASE_MESSAGING_SENDER_ID'),
      );
    }
  });

  test('Android Firebase configuration remains available', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(
      DefaultFirebaseOptions.currentPlatform,
      DefaultFirebaseOptions.android,
    );
  });
}
