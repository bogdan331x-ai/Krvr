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
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        throw UnsupportedError(
          'Dart Firebase options are configured for Android only; iOS uses its native plist.',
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
}
