import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/services/presence_write_queue.dart';

void main() {
  test('dispatches stop while an offline publish is unacknowledged', () async {
    final queue = PresenceWriteQueue();
    final publishAck = Completer<void>();
    final clearAck = Completer<void>();
    final calls = <String>[];
    var pendingFinished = false;

    final publish = queue.dispatch(() {
      calls.add('publish');
      return publishAck.future;
    });
    final clear = queue.dispatch(() {
      calls.add('clear');
      return clearAck.future;
    });
    final pending = queue.pending.then((_) => pendingFinished = true);

    expect(calls, ['publish', 'clear']);
    clearAck.complete();
    await clear;
    await Future<void>.delayed(Duration.zero);
    expect(pendingFinished, isFalse);
    publishAck.complete();
    await publish;
    await pending;
    expect(pendingFinished, isTrue);
  });
}
