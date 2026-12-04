import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_ski/firebase_ski_repository.dart';

void main() {
  test('sanitizes non-finite numbers before JSON or Firestore writes', () {
    final sanitized = sanitizeAccountData({
      'todayStats': {'distance': double.nan, 'speed': double.infinity},
      'sessions': [
        {'distance': double.negativeInfinity},
      ],
    });

    expect(sanitized['todayStats'], {'distance': null, 'speed': null});
    expect((sanitized['sessions'] as List).single, {'distance': null});
    expect(() => jsonEncode(sanitized), returnsNormally);
  });

  test('reports unsupported Firestore value types with their field path', () {
    expect(
      () => sanitizeAccountData({
        'profile': {'custom': Object()},
      }),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          contains('account.profile.custom'),
        ),
      ),
    );
  });

  test('encodes nested list and iterable fields as JSON strings', () {
    final sanitized = sanitizeAccountData({
      'sessions': [
        {
          'trackPoints': [
            [47.0, 10.0],
            [46.9, 10.1],
          ],
          'segments': [
            Iterable<double>.generate(2, (index) => index.toDouble()),
          ],
        },
      ],
    });
    final session = (sanitized['sessions'] as List).single as Map;
    final trackPoints = session['trackPoints'] as String;
    final segments = session['segments'] as String;

    expect(jsonDecode(trackPoints), [
      [47.0, 10.0],
      [46.9, 10.1],
    ]);
    expect(jsonDecode(segments), [
      [0.0, 1.0],
    ]);
    expect(() => jsonEncode(sanitized), returnsNormally);
  });

  test('preserves coordinate points as Firestore-safe maps', () {
    final sanitized = sanitizeAccountData({
      'trackPoints': [
        {'lat': 47.0, 'lng': 10.0},
        {'lat': 46.9, 'lng': 10.1},
      ],
    });

    expect(sanitized['trackPoints'], [
      {'lat': 47.0, 'lng': 10.0},
      {'lat': 46.9, 'lng': 10.1},
    ]);
  });

  test('friend invites safely fall back to their document id and email', () {
    final invite = FriendInvite.fromDocument('sender-uid', {
      'status': 'pending',
      'senderName': ' ',
      'senderEmail': ' skier@example.com ',
    });

    expect(invite.senderUid, 'sender-uid');
    expect(invite.senderName, isNull);
    expect(invite.senderEmail, 'skier@example.com');
    expect(invite.displayName, 'skier@example.com');
    expect(invite.status, 'pending');
  });
}
