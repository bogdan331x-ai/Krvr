import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'Firebase is configured for Android only in this project.',
      );
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        throw UnsupportedError(
          'Firebase is configured for Android and iOS only in this project.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAovJCcEymWnwh0-HIh0Hbq4CwODvntTUs',
    appId: '1:96461947556:android:148efa0f85481c41f61c31',
    messagingSenderId: '96461947556',
    projectId: 'flutter-application-ski',
    storageBucket: 'flutter-application-ski.firebasestorage.app',
  );

  static FirebaseOptions get ios {
    const apiKey = String.fromEnvironment('IOS_FIREBASE_API_KEY');
    const appId = String.fromEnvironment('IOS_FIREBASE_APP_ID');
    const messagingSenderId = String.fromEnvironment(
      'IOS_FIREBASE_MESSAGING_SENDER_ID',
    );
    const projectId = String.fromEnvironment('IOS_FIREBASE_PROJECT_ID');
    const storageBucket = String.fromEnvironment('IOS_FIREBASE_STORAGE_BUCKET');
    if ([
      apiKey,
      appId,
      messagingSenderId,
      projectId,
    ].any((value) => value.isEmpty)) {
      throw StateError(
        'Configure the iOS Firebase app using the IOS_FIREBASE_* Dart defines. '
        'See README.md.',
      );
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
    );
  }
}
