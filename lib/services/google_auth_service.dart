import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

class GoogleAuthService {
  const GoogleAuthService._();

  static Future<void>? _initialized;

  static Future<void> _ensureInitialized() => _initialized ??= GoogleSignIn
      .instance
      .initialize()
      .catchError((Object error) {
        _initialized = null;
        throw error;
      });

  /// Returns false when the user cancels. Throws [FirebaseAuthException] for
  /// failures, with a code that the auth screen maps to a friendly message.
  static Future<bool> signIn() async {
    final auth = FirebaseAuth.instance;
    if (kIsWeb) {
      try {
        await auth.signInWithPopup(GoogleAuthProvider());
        return true;
      } on FirebaseAuthException catch (error) {
        if (error.code == 'popup-closed-by-user' ||
            error.code == 'cancelled-popup-request') {
          return false;
        }
        rethrow;
      }
    }

    try {
      await _ensureInitialized();
      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null) {
        throw FirebaseAuthException(code: 'google-missing-token');
      }
      await auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      return true;
    } on GoogleSignInException catch (error) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
        case GoogleSignInExceptionCode.uiUnavailable:
          return false;
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          debugPrint('Google Sign-In misconfigured: ${error.description}');
          throw FirebaseAuthException(code: 'google-misconfigured');
        default:
          debugPrint('Google Sign-In failed: $error');
          throw FirebaseAuthException(code: 'google-sign-in-failed');
      }
    }
  }

  /// Signs out of Google and Firebase, even if the Google step fails.
  static Future<void> signOut() async {
    try {
      if (!kIsWeb) {
        await _ensureInitialized();
        await GoogleSignIn.instance.signOut();
      }
    } on Object catch (error) {
      debugPrint('Google sign-out failed: $error');
    }
    await FirebaseAuth.instance.signOut();
  }
}
