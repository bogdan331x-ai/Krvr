import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

Map<String, dynamic> sanitizeAccountData(Map<String, Object?> account) {
  return _sanitizeFirestoreValue(account, 'account') as Map<String, dynamic>;
}

class FriendSearchResult {
  const FriendSearchResult({
    required this.uid,
    required this.username,
    required this.avatarIndex,
    required this.activityCount,
  });

  final String uid;
  final String username;
  final int avatarIndex;
  final int? activityCount;

  factory FriendSearchResult.fromDocument(
    String uid,
    Map<String, dynamic> data,
  ) {
    final username = data['username'];
    if (uid.isEmpty || username is! String || username.trim().isEmpty) {
      throw const FormatException('Invalid friend search result');
    }
    final avatar = data['avatarIndex'];
    final count = data['activityCount'];
    return FriendSearchResult(
      uid: uid,
      username: username.trim(),
      avatarIndex: avatar is int ? avatar : 0,
      activityCount: count is int && count >= 0 ? count : null,
    );
  }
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

  void _ensureAuthenticatedAs(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unauthenticated',
        message: 'The signed-in account changed during the friend request.',
      );
    }
  }

  Future<void> deleteOwnedData(String uid) async {
    _ensureAuthenticatedAs(uid);
    final user = _users.doc(uid);
    for (final collection in [
      'sessions',
      'private',
      'friends',
      'incomingFriendInvites',
      'presence',
      'friendProfile',
      'watchRequests',
    ]) {
      final documents = await user
          .collection(collection)
          .get(const GetOptions(source: Source.server));
      for (final document in documents.docs) {
        _ensureAuthenticatedAs(uid);
        await document.reference.delete();
      }
      _ensureAuthenticatedAs(uid);
      await user.delete();
    }
  }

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
    String? friendPhoto,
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
    final friendProfileDocument = userDocument
        .collection('friendProfile')
        .doc('current');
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
    ensureSignedInAsOwner();
    await userDocument.set({
      'activityCount': retainedIds.length,
    }, SetOptions(merge: true));
    ensureSignedInAsOwner();
    await friendProfileDocument.set({
      'uid': uid,
      'username': username,
      'usernameLower': username.toLowerCase(),
      'avatarIndex': profile['avatarIndex'] ?? 0,
      'activityCount': retainedIds.length,
      'todayStats': todayStats,
      'leaderboardDate': todayStats is Map<String, dynamic>
          ? todayStats['dateKey']
          : null,
      'photoBytes': friendPhoto,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return uid;
  }

  Future<FriendSearchResult?> findUserProfile(String username) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    final snapshot = await _firestore
        .collectionGroup('friendProfile')
        .where('usernameLower', isEqualTo: normalized)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    final profile = snapshot.docs.first;
    final uid = profile.reference.parent.parent?.id;
    if (uid == null) {
      throw StateError('Friend profile is not nested under a user document.');
    }
    return FriendSearchResult.fromDocument(uid, profile.data());
  }

  Stream<List<FriendInvite>> watchIncomingFriendInvites(String uid) => _users
      .doc(uid)
      .collection('incomingFriendInvites')
      .snapshots()
      .map((snapshot) {
        final invites = <FriendInvite>[];
        for (final document in snapshot.docs) {
          final data = document.data();
          if (data['status'] != 'pending') continue;
          final storedSenderUid = data['senderUid'];
          final storedRecipientUid = data['recipientUid'];
          if (storedSenderUid is String &&
              storedSenderUid.trim().isNotEmpty &&
              storedSenderUid.trim() != document.id) {
            continue;
          }
          if (storedRecipientUid is String &&
              storedRecipientUid.trim().isNotEmpty &&
              storedRecipientUid.trim() != uid) {
            continue;
          }
          final invite = FriendInvite.fromDocument(document.id, data);
          if (invite.senderUid.isEmpty || invite.senderUid == uid) continue;
          invites.add(invite);
        }
        invites.sort(
          (first, second) => first.displayName.toLowerCase().compareTo(
            second.displayName.toLowerCase(),
          ),
        );
        return invites;
      });

  Future<void> sendFriendInvite({
    required String senderUid,
    required String recipientUid,
    required String senderName,
    String? senderEmail,
  }) async {
    _ensureAuthenticatedAs(senderUid);
    if (senderUid == recipientUid) {
      throw ArgumentError.value(
        recipientUid,
        'recipientUid',
        'Cannot invite yourself.',
      );
    }

    final invite = _users
        .doc(recipientUid)
        .collection('incomingFriendInvites')
        .doc(senderUid);
    final existingFriend = _users
        .doc(senderUid)
        .collection('friends')
        .doc(recipientUid);
    final reciprocalFriend = _users
        .doc(recipientUid)
        .collection('friends')
        .doc(senderUid);

    await _firestore.runTransaction<void>((transaction) async {
      final inviteSnapshot = await transaction.get(invite);
      final friendSnapshot = await transaction.get(existingFriend);
      final reciprocalFriendSnapshot = await transaction.get(reciprocalFriend);
      if (friendSnapshot.exists && reciprocalFriendSnapshot.exists) {
        throw StateError('That user is already on your friends list.');
      }
      if (inviteSnapshot.exists) {
        throw StateError('A friend invite to that user is already on record.');
      }

      final inviteData = <String, Object?>{
        'senderUid': senderUid,
        'recipientUid': recipientUid,
        'senderName': senderName.trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      };
      final normalizedEmail = senderEmail?.trim();
      if (normalizedEmail != null && normalizedEmail.isNotEmpty) {
        inviteData['senderEmail'] = normalizedEmail;
      }
      _ensureAuthenticatedAs(senderUid);
      transaction.set(invite, inviteData);
    });
  }

  Future<void> acceptFriendInvite({
    required String recipientUid,
    required String senderUid,
  }) async {
    _ensureAuthenticatedAs(recipientUid);
    if (recipientUid == senderUid || senderUid.trim().isEmpty) {
      throw ArgumentError.value(
        senderUid,
        'senderUid',
        'Invalid friend invite sender.',
      );
    }

    final invite = _users
        .doc(recipientUid)
        .collection('incomingFriendInvites')
        .doc(senderUid);
    final recipientFriend = _users
        .doc(recipientUid)
        .collection('friends')
        .doc(senderUid);
    final senderFriend = _users
        .doc(senderUid)
        .collection('friends')
        .doc(recipientUid);

    await _firestore.runTransaction<void>((transaction) async {
      final inviteSnapshot = await transaction.get(invite);
      final inviteData = inviteSnapshot.data();
      final storedSenderUid = inviteData?['senderUid'];
      final storedRecipientUid = inviteData?['recipientUid'];
      if (!inviteSnapshot.exists ||
          inviteData == null ||
          inviteData['status'] != 'pending' ||
          (storedSenderUid is String &&
              storedSenderUid.trim().isNotEmpty &&
              storedSenderUid.trim() != senderUid) ||
          (storedRecipientUid is String &&
              storedRecipientUid.trim().isNotEmpty &&
              storedRecipientUid.trim() != recipientUid)) {
        throw StateError('This friend invite is no longer pending.');
      }

      _ensureAuthenticatedAs(recipientUid);
      final addedAt = FieldValue.serverTimestamp();
      transaction
        ..set(recipientFriend, {'uid': senderUid, 'addedAt': addedAt})
        ..set(senderFriend, {'uid': recipientUid, 'addedAt': addedAt})
        ..update(invite, {
          'senderUid': senderUid,
          'recipientUid': recipientUid,
          'status': 'accepted',
          'respondedAt': FieldValue.serverTimestamp(),
        });
    });
  }

  Future<void> declineFriendInvite({
    required String recipientUid,
    required String senderUid,
  }) async {
    _ensureAuthenticatedAs(recipientUid);
    final invite = _users
        .doc(recipientUid)
        .collection('incomingFriendInvites')
        .doc(senderUid);
    await _firestore.runTransaction<void>((transaction) async {
      final inviteSnapshot = await transaction.get(invite);
      final inviteData = inviteSnapshot.data();
      final storedSenderUid = inviteData?['senderUid'];
      final storedRecipientUid = inviteData?['recipientUid'];
      if (!inviteSnapshot.exists ||
          inviteData == null ||
          inviteData['status'] != 'pending' ||
          (storedSenderUid is String &&
              storedSenderUid.trim().isNotEmpty &&
              storedSenderUid.trim() != senderUid) ||
          (storedRecipientUid is String &&
              storedRecipientUid.trim().isNotEmpty &&
              storedRecipientUid.trim() != recipientUid)) {
        throw StateError('This friend invite is no longer pending.');
      }
      _ensureAuthenticatedAs(recipientUid);
      transaction.delete(invite);
    });
  }

  Future<void> removeFriend(String uid, String friendUid) =>
      _users.doc(uid).collection('friends').doc(friendUid).delete();

  Stream<List<String>> watchFriendIds(String uid) => _users
      .doc(uid)
      .collection('friends')
      .snapshots()
      .map((snapshot) => snapshot.docs.map((document) => document.id).toList());

  Stream<Map<String, dynamic>?> watchPublicUser(String uid) => _users
      .doc(uid)
      .collection('friendProfile')
      .doc('current')
      .snapshots()
      .map((snapshot) => snapshot.data());

  Stream<Map<String, dynamic>?> watchFriendProfile(String uid) => _users
      .doc(uid)
      .collection('friendProfile')
      .doc('current')
      .snapshots()
      .map((snapshot) => snapshot.data());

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
        final updatedAt =
            data['lastLocationAt'] ?? data['updatedAt'] ?? data['lastSeenAt'];
        final int? updatedAtMillis;
        if (updatedAt is Timestamp) {
          updatedAtMillis = updatedAt.millisecondsSinceEpoch;
        } else if (updatedAt is DateTime) {
          updatedAtMillis = updatedAt.millisecondsSinceEpoch;
        } else if (updatedAt is int) {
          updatedAtMillis = updatedAt;
        } else if (updatedAt is String) {
          updatedAtMillis = DateTime.tryParse(updatedAt)
              ?.millisecondsSinceEpoch;
        } else {
          updatedAtMillis = null;
        }
        final isSharingLive = data['isSharingLive'] is bool
            ? data['isSharingLive'] as bool
            : data['liveLocationEnabled'] is bool
            ? data['liveLocationEnabled'] as bool
            : null;
        return {
          ...data,
          'latitude': data['latitude'] ?? data['lat'],
          'longitude': data['longitude'] ?? data['lng'],
          'speedKmh': data['speedKmh'] ?? data['speed'],
          'headingDegrees': data['headingDegrees'] ?? data['heading'],
          'altitudeM': data['altitudeM'] ?? data['altitude'],
          'isSharingLive': isSharingLive,
          'updatedAtMillis': updatedAtMillis,
        };
      });

  Stream<Map<String, DateTime>> watchLocationRequests(String uid) => _users
      .doc(uid)
      .collection('watchRequests')
      .snapshots()
      .map(
        (snapshot) => {
          for (final doc in snapshot.docs)
            if (doc.data()['expiresAt'] is Timestamp)
              doc.id: (doc.data()['expiresAt'] as Timestamp).toDate(),
        },
      );

  Future<void> requestLocationWatch(String targetUid, String viewerUid) async {
    _ensureAuthenticatedAs(viewerUid);
    await _users.doc(targetUid).collection('watchRequests').doc(viewerUid).set({
      'requestedAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(
        DateTime.now().add(const Duration(minutes: 5)),
      ),
    });
  }

  Future<void> cancelLocationWatch(String targetUid, String viewerUid) async {
    _ensureAuthenticatedAs(viewerUid);
    await _users
        .doc(targetUid)
        .collection('watchRequests')
        .doc(viewerUid)
        .delete();
  }

  Future<void> publishLocation({
    required String uid,
    required double latitude,
    required double longitude,
    required double speedKmh,
    required double headingDegrees,
    required int altitudeM,
    required Map<String, Object?> todayStats,
  }) async {
    _ensureAuthenticatedAs(uid);
    final user = _users.doc(uid);
    final friendProfile = user.collection('friendProfile').doc('current');
    final locationTimestamp = FieldValue.serverTimestamp();
    final batch = _firestore.batch()
      ..set(user.collection('presence').doc('current'), {
        'latitude': latitude,
        'longitude': longitude,
        'lat': latitude,
        'lng': longitude,
        'speedKmh': speedKmh,
        'speed': speedKmh,
        'headingDegrees': headingDegrees,
        'heading': headingDegrees,
        'altitudeM': altitudeM,
        'altitude': altitudeM,
        'isSharingLive': true,
        'liveLocationEnabled': true,
        'lastLocationAt': locationTimestamp,
        'updatedAt': locationTimestamp,
      })
      ..set(user, {
        'todayStats': todayStats,
        'leaderboardDate': todayStats['dateKey'],
        'isSharingLive': true,
        'liveLocationEnabled': true,
        'lastLocationAt': locationTimestamp,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true))
      ..set(friendProfile, {
        'todayStats': todayStats,
        'leaderboardDate': todayStats['dateKey'],
        'updatedAt': locationTimestamp,
      }, SetOptions(merge: true));
    _ensureAuthenticatedAs(uid);
    await batch.commit();
  }

  Future<void> clearLocation(String uid) async {
    _ensureAuthenticatedAs(uid);
    final user = _users.doc(uid);
    final locationTimestamp = FieldValue.serverTimestamp();
    final batch = _firestore.batch()
      ..set(user.collection('presence').doc('current'), {
        'latitude': FieldValue.delete(),
        'longitude': FieldValue.delete(),
        'lat': FieldValue.delete(),
        'lng': FieldValue.delete(),
        'speedKmh': 0,
        'speed': 0,
        'headingDegrees': FieldValue.delete(),
        'heading': FieldValue.delete(),
        'altitudeM': FieldValue.delete(),
        'altitude': FieldValue.delete(),
        'isSharingLive': false,
        'liveLocationEnabled': false,
        'lastLocationAt': locationTimestamp,
        'updatedAt': locationTimestamp,
      }, SetOptions(merge: true))
      ..set(user, {
        'isSharingLive': false,
        'liveLocationEnabled': false,
        'lastLocationAt': locationTimestamp,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    await batch.commit();
  }
}

class FriendInvite {
  const FriendInvite({
    required this.senderUid,
    required this.status,
    this.senderName,
    this.senderEmail,
  });

  final String senderUid;
  final String? senderName;
  final String? senderEmail;
  final String status;

  String get displayName {
    final name = senderName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = senderEmail?.trim();
    if (email != null && email.isNotEmpty) return email;
    return senderUid.isEmpty ? 'Unknown account' : senderUid;
  }

  factory FriendInvite.fromDocument(
    String documentId,
    Map<String, dynamic> data,
  ) {
    String? nonEmptyString(Object? value) {
      if (value is! String || value.trim().isEmpty) return null;
      return value.trim();
    }

    return FriendInvite(
      senderUid: nonEmptyString(data['senderUid']) ?? documentId,
      senderName: nonEmptyString(data['senderName']),
      senderEmail: nonEmptyString(data['senderEmail']),
      status: nonEmptyString(data['status']) ?? 'pending',
    );
  }
}
