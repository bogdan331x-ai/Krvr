import 'dart:typed_data';

class FriendPhotoCache {
  FriendPhotoCache(this.decode);

  final Uint8List? Function(String) decode;
  final Map<String, ({String? source, Uint8List? bytes, int version})> _photos =
      {};
  int _revision = 0;

  bool update(String uid, Object? value) {
    final source = value is String && value.isNotEmpty ? value : null;
    if (_photos[uid]?.source == source) return false;
    _photos[uid] = (
      source: source,
      bytes: source == null ? null : decode(source),
      version: ++_revision,
    );
    return true;
  }

  Uint8List? bytes(String uid) => _photos[uid]?.bytes;

  int version(String uid) => _photos[uid]?.version ?? 0;

  void remove(String uid) => _photos.remove(uid);
}
