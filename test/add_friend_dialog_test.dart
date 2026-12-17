import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/firebase_ski_repository.dart';
import 'package:flutter_application_ski/widgets/add_friend_dialog.dart';

void main() {
  const rider = FriendSearchResult(
    uid: 'rider-id',
    username: 'Rider',
    avatarIndex: 2,
    activityCount: 12,
  );

  Widget app({
    required Future<FriendSearchResult?> Function(String) search,
    required Future<void> Function(FriendSearchResult) send,
  }) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<bool>(
            context: context,
            builder: (context) => AddFriendDialog(
              onSearch: search,
              onSendInvite: send,
              avatarBuilder: (context, result) =>
                  Text('Avatar ${result.avatarIndex}'),
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    ),
  );

  testWidgets('search previews the account before an explicit invite', (
    tester,
  ) async {
    final pending = Completer<void>();
    final searched = <String>[];
    final sent = <FriendSearchResult>[];
    await tester.pumpWidget(
      app(
        search: (name) async {
          searched.add(name);
          return rider;
        },
        send: (result) {
          sent.add(result);
          return pending.future;
        },
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Rider');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(searched, ['Rider']);
    expect(sent, isEmpty);
    expect(find.text('Rider'), findsWidgets);
    expect(find.text('Avatar 2'), findsOneWidget);
    expect(find.text('12 activities'), findsOneWidget);
    await tester.tap(find.text('Send invite'));
    await tester.pump();
    expect(sent, [same(rider)]);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AddFriendDialog), findsNothing);
  });

  testWidgets('editing after search clears the previous recipient', (
    tester,
  ) async {
    var sent = 0;
    await tester.pumpWidget(
      app(search: (_) async => rider, send: (_) async => sent++),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Rider');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Someone else');
    await tester.pump();
    expect(find.text('Send invite'), findsNothing);
    expect(find.text('Search'), findsOneWidget);
    expect(sent, 0);
  });

  testWidgets('search and invite errors remain visible in the dialog', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      app(
        search: (_) async {
          attempts++;
          if (attempts == 1) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'unavailable',
            );
          }
          return rider;
        },
        send: (_) async => throw StateError('Already friends.'),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Rider');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not search'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send invite'));
    await tester.pumpAndSettle();
    expect(find.text('Already friends.'), findsOneWidget);
    expect(find.byType(AddFriendDialog), findsOneWidget);
  });

  testWidgets('older accounts show an unavailable count, not zero', (
    tester,
  ) async {
    const legacy = FriendSearchResult(
      uid: 'old',
      username: 'Legacy',
      avatarIndex: 0,
      activityCount: null,
    );
    await tester.pumpWidget(
      app(search: (_) async => legacy, send: (_) async {}),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Legacy');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Activities unavailable'), findsOneWidget);
    expect(find.text('0 activities'), findsNothing);
  });

  testWidgets('search preview fits a compact display with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      app(search: (_) async => rider, send: (_) async {}),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Rider');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('12 activities'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
