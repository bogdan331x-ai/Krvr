import 'dart:async';

class PresenceWriteQueue {
  Future<void> _pending = Future<void>.value();

  Future<void> get pending => _pending;

  Future<void> dispatch(Future<void> Function() write) {
    final operation = Future<void>.sync(write);
    _pending = Future.wait<void>([_pending, operation]).then((_) {});
    return operation;
  }
}
