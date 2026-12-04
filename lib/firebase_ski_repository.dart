import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

Map<String, dynamic> sanitizeAccountData(Map<String, Object?> account) {
  return _sanitizeFirestoreValue(account, 'account') as Map<String, dynamic>;
}

Object? _sanitizeFirestoreValue(
  Object? value,
  String path, {
  bool preserveNestedArraysForJson = false,
}) {
  if (value == null || value is String || value is bool || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) {
      debugPrint('Replacing non-finite number at $path with null.');
      return null;
    }
    return value;
  }
  if (value is num) {
    final finiteValue = value.toDouble();
    if (!finiteValue.isFinite) {
      debugPrint('Replacing non-finite number at $path with null.');
      return null;
    }
    return finiteValue;
  }
  if (value is DateTime) return value.toIso8601String();
  if (value is Timestamp) return value.toDate().toIso8601String();
  if (value is GeoPoint) {
    return {
      'latitude': _sanitizeFirestoreValue(value.latitude, '$path.latitude'),
      'longitude': _sanitizeFirestoreValue(value.longitude, '$path.longitude'),
    };
  }
  if (value is Uint8List) return base64Encode(value);
  if (value is Map) {
    final sanitized = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        throw ArgumentError(
          'Unsupported Firestore map key at $path: ${key.runtimeType}.',
        );
      }
      sanitized[key] = _sanitizeFirestoreValue(
        entry.value,
        '$path.$key',
        preserveNestedArraysForJson: preserveNestedArraysForJson,
      );
    }
    return sanitized;
  }
  if (value is Iterable) {
    final items = value.toList();
    final sanitizedItems = List<dynamic>.generate(
      items.length,
      (index) => _sanitizeFirestoreValue(
        items[index],
        '$path[$index]',
        preserveNestedArraysForJson: preserveNestedArraysForJson,
      ),
      growable: false,
    );
    if (!preserveNestedArraysForJson &&
        sanitizedItems.any((item) => item is Iterable)) {
      debugPrint('Encoding nested array at $path as a JSON string.');
      final jsonCompatibleValue = _sanitizeFirestoreValue(
        value,
        path,
        preserveNestedArraysForJson: true,
      );
      return jsonEncode(jsonCompatibleValue);
    }
    return sanitizedItems;
  }
  throw ArgumentError(
    'Unsupported Firestore field at $path: ${value.runtimeType}.',
  );
}

class FirebaseSkiRepository {
  FirebaseSkiRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  Future<Map<String, dynamic>?> loadAccount(String uid) async {
    final snapshot = await _users
        .doc(uid)
        .collection('private')
        .doc('account')
        .get();
    if (!snapshot.exists) return null;

    final data = snapshot.data()!;
    final sessionSnapshots = await _users
        .doc(uid)
        .collection('sessions')
        .orderBy('completedAt', descending: true)
        .get();
    return {
      'profile': data['profile'],
      'todayStats': data['todayStats'],
      'personalRecords': data['personalRecords'],
      'sessions': sessionSnapshots.docs
          .map((session) => session.data())
          .toList(growable: false),
    };
  }

  Future<String> saveAccount(
    Map<String, Object?> account, {
    required String expectedUid,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != expectedUid) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unauthenticated',
        message: 'The signed-in account changed before the ski account could be saved.',
      );
    }

    final safeAccount = sanitizeAccountData(account);
    final userDocument = _users.doc(uid);
    void ensureSignedInAsOwner() {
      if (_auth.currentUser?.uid != uid) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unauthenticated',
          message: 'The signed-in account changed during the ski account save.',
        );
      }
    }

    final profileValue = safeAccount['profile'];
    final profile = profileValue is Map<String, dynamic>
        ? Map<String, dynamic>.of(profileValue)
        : <String, dynamic>{};
    final photoBytes = profile['photoBytes'];
    if (photoBytes is String && photoBytes.length > 200000) {
      profile.remove('photoBytes');
    }
    profile.remove('hasPassword');

    final username = profile['username'] is String
        ? (profile['username'] as String).trim()
        : '';
    final todayStats = safeAccount['todayStats'];
    final personalRecords = safeAccount['personalRecords'];
    ensureSignedInAsOwner();
    await userDocument.set({
      'uid': uid,
      'username': username,
      'usernameLower': username.toLowerCase(),
      'avatarIndex': profile['avatarIndex'] ?? 0,
      'todayStats': todayStats,
      'leaderboardDate': todayStats is Map<String, dynamic>
          ? todayStats['dateKey']
          : null,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    ensureSignedInAsOwner();
    await userDocument.collection('private').doc('account').set({
      'profile': profile,
      'todayStats': todayStats,
      'personalRecords': personalRecords,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final sessionsValue = safeAccount['sessions'];
    final sessions = sessionsValue is List
        ? sessionsValue.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];
    final sessionCollection = userDocument.collection('sessions');
    ensureSignedInAsOwner();
    final existing = await sessionCollection.get();
    final retainedIds = <String>{};

    for (final session in sessions) {
      final completedAt = session['completedAt'];
      if (completedAt is! String) continue;
      final parsedDate = DateTime.tryParse(completedAt);
      if (parsedDate == null) continue;
      final id = parsedDate.toUtc().microsecondsSinceEpoch.toString();
      retainedIds.add(id);
      ensureSignedInAsOwner();
      await sessionCollection.doc(id).set(session);
    }
    for (final document in existing.docs) {
      if (!retainedIds.contains(document.id)) {
        ensureSignedInAsOwner();
        await document.reference.delete();
      }
    }
    return uid;
  }

  Stream<List<Map<String, dynamic>>> watchLeaderboard() =>
      _users.snapshots().map(
        (snapshot) => snapshot.docs
            .map((document) => {...document.data(), 'uid': document.id})
            .where(
              (user) =>
                  user['username'] is String &&
                  (user['username'] as String).isNotEmpty,
            )
            .toList(growable: false),
      );

  Future<String?> findUserId(String username) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    final snapshot = await _users
        .where('usernameLower', isEqualTo: normalized)
        .limit(1)
        .get();
    return snapshot.docs.isEmpty ? null : snapshot.docs.first.id;
  }

  Future<void> addFriend(String uid, String friendUid) => _users
      .doc(uid)
      .collection('friends')
      .doc(friendUid)
      .set({'uid': friendUid, 'addedAt': FieldValue.serverTimestamp()});

  Future<void> removeFriend(String uid, String friendUid) =>
      _users.doc(uid).collection('friends').doc(friendUid).delete();

  Stream<List<String>> watchFriendIds(String uid) => _users
      .doc(uid)
      .collection('friends')
      .snapshots()
      .map((snapshot) => snapshot.docs.map((document) => document.id).toList());

  Stream<Map<String, dynamic>?> watchPublicUser(String uid) =>
      _users.doc(uid).snapshots().map((snapshot) => snapshot.data());

  Stream<bool> watchFriendGrant(String friendUid, String viewerUid) => _users
      .doc(friendUid)
      .collection('friends')
      .doc(viewerUid)
      .snapshots()
      .map((snapshot) => snapshot.exists);

  Stream<Map<String, dynamic>?> watchPresence(String uid) => _users
      .doc(uid)
      .collection('presence')
      .doc('current')
      .snapshots()
      .map((snapshot) {
        final data = snapshot.data();
        if (data == null) return null;
        final updatedAt = data['updatedAt'];
        return {
          ...data,
          'updatedAtMillis': updatedAt is Timestamp
              ? updatedAt.millisecondsSinceEpoch
              : null,
        };
      });

  Future<void> publishLocation({
    required String uid,
    required double latitude,
    required double longitude,
    required double speedKmh,
    required int altitudeM,
    required Map<String, Object?> todayStats,
  }) async {
    final user = _users.doc(uid);
    final batch = _firestore.batch()
      ..set(user.collection('presence').doc('current'), {
        'latitude': latitude,
        'longitude': longitude,
        'speedKmh': speedKmh,
        'altitudeM': altitudeM,
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..set(user, {
        'todayStats': todayStats,
        'leaderboardDate': todayStats['dateKey'],
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> clearLocation(String uid) =>
      _users.doc(uid).collection('presence').doc('current').delete();
}
