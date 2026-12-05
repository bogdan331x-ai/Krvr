import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_ski_repository.dart';

class SkiAccountStorage {
  Future<void> _storageWriteQueue = Future<void>.value();
  Future<void> _cloudAccountSaveQueue = Future<void>.value();
  final Map<String, String> _memoryAccountStore = {};

  Future<void> clearAccount(
    String accountKey, {
    required List<String> preferenceKeys,
  }) async {
    await _storageWriteQueue;
    await _cloudAccountSaveQueue;
    final prefs = await openPreferences();
    if (prefs == null) {
      throw StateError('Local account storage is unavailable.');
    }
    for (final key in ['account_$accountKey', ...preferenceKeys]) {
      final removed = await prefs
          .remove(key)
          .timeout(const Duration(seconds: 3));
      if (!removed) throw StateError('Could not remove local account data.');
    }
    _memoryAccountStore.remove(accountKey);
  }

  Future<SharedPreferences?> openPreferences() async {
    try {
      return await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
    } on MissingPluginException catch (error) {
      debugPrint('Account storage unavailable: $error');
    } on PlatformException catch (error) {
      debugPrint('Account storage could not be opened: $error');
    } on TimeoutException catch (error) {
      debugPrint('Account storage did not respond: $error');
    }
    return null;
  }

  Future<Map<String, dynamic>?> readAccountData(
    String accountKey, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await openPreferences();
    final raw =
        prefs?.getString('account_$accountKey') ??
        _memoryAccountStore[accountKey];
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      debugPrint('Ignoring malformed account data for "$accountKey".');
    } on FormatException catch (error) {
      debugPrint('Ignoring invalid account data for "$accountKey": $error');
    }
    return null;
  }

  Future<Map<String, dynamic>?> loadAccount({
    required String accountKey,
    required SharedPreferences? preferences,
    required Future<Map<String, dynamic>?> Function() loadFromCloud,
    required void Function(FirebaseException) onCloudError,
  }) async {
    var accountData = await readAccountData(
      accountKey,
      preferences: preferences,
    );
    try {
      final cloudData = await loadFromCloud();
      if (cloudData != null) {
        final cloudProfile = cloudData['profile'];
        final cachedProfile = accountData?['profile'];
        if (cloudProfile is Map<String, dynamic> &&
            cachedProfile is Map<String, dynamic> &&
            cloudProfile['photoBytes'] == null) {
          cloudProfile['photoBytes'] = cachedProfile['photoBytes'];
        }
        accountData = cloudData;
      }
    } on FirebaseException catch (error) {
      onCloudError(error);
    }
    return accountData;
  }

  Future<void> saveAccount({
    required String accountKey,
    required Map<String, Object?> Function() accountData,
    required Future<void> Function(Map<String, Object?>) saveToCloud,
    required void Function(Object, StackTrace) onError,
  }) async {
    late final Map<String, dynamic> safeAccount;
    late final String encoded;
    try {
      safeAccount = sanitizeAccountData(accountData());
      encoded = jsonEncode(safeAccount);
    } on Object catch (error, stackTrace) {
      onError(error, stackTrace);
      return;
    }
    _memoryAccountStore[accountKey] = encoded;
    _storageWriteQueue = _storageWriteQueue
        .then((_) async {
          final prefs = await openPreferences();
          if (prefs == null) return;
          final accountSaved = await prefs
              .setString('account_$accountKey', encoded)
              .timeout(const Duration(seconds: 3));
          if (!accountSaved) {
            debugPrint('Account storage did not confirm saving "$accountKey".');
          }
        })
        .catchError((Object error) {
          if (error is MissingPluginException ||
              error is PlatformException ||
              error is TimeoutException) {
            debugPrint('Could not persist account "$accountKey": $error');
            return;
          }
          Error.throwWithStackTrace(error, StackTrace.current);
        });
    final pendingLocalWrite = _storageWriteQueue;
    final cloudSave = _cloudAccountSaveQueue.then((_) async {
      try {
        await pendingLocalWrite;
      } on Object catch (error, stackTrace) {
        onError(error, stackTrace);
        return;
      }
      await saveToCloud(safeAccount);
    });
    _cloudAccountSaveQueue = cloudSave;
    await cloudSave;
  }
}
