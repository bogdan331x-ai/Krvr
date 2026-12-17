import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../firebase_ski_repository.dart';
import '../theme/space_theme.dart';

class AddFriendDialog extends StatefulWidget {
  const AddFriendDialog({
    super.key,
    required this.onSearch,
    required this.onSendInvite,
    required this.avatarBuilder,
  });

  final Future<FriendSearchResult?> Function(String username) onSearch;
  final Future<void> Function(FriendSearchResult result) onSendInvite;
  final Widget Function(BuildContext context, FriendSearchResult result)
  avatarBuilder;

  @override
  State<AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends State<AddFriendDialog> {
  final _controller = TextEditingController();
  FriendSearchResult? _result;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_busy) return;
    final username = _controller.text.trim();
    if (username.length < 2) {
      setState(() {
        _result = null;
        _error = 'Enter a username with at least 2 characters.';
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _result = null;
      _error = null;
    });
    try {
      final result = await widget.onSearch(username);
      if (!mounted) return;
      setState(() {
        _result = result;
        if (result == null) _error = 'No account found with that username.';
      });
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FirebaseException catch (error, stackTrace) {
      debugPrint('Friend search failed: $error\n$stackTrace');
      if (mounted) {
        setState(() => _error = 'Could not search for this account. Please try again.');
      }
    } on FormatException catch (error, stackTrace) {
      debugPrint('Invalid friend search result: $error\n$stackTrace');
      if (mounted) {
        setState(() => _error = 'This account could not be displayed.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendInvite() async {
    final result = _result;
    if (_busy || result == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSendInvite(result);
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FirebaseException catch (error, stackTrace) {
      debugPrint('Friend invite failed: $error\n$stackTrace');
      if (mounted) {
        setState(() => _error = 'Could not send the invite. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return AlertDialog(
      backgroundColor: SpacePalette.surface,
      title: const Text('Add a friend'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                autofocus: true,
                enabled: !_busy,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                onChanged: (_) {
                  if (_result != null || _error != null) {
                    setState(() {
                      _result = null;
                      _error = null;
                    });
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Enter their username',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: SpacePalette.orangeLight)),
              ],
              if (result != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: SpacePalette.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: SpacePalette.orange.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      widget.avatarBuilder(context, result),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              result.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              result.activityCount == null
                                  ? 'Activities unavailable'
                                  : '${result.activityCount} activities',
                              style: const TextStyle(color: SpacePalette.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Live location is shared only while recording and after you accept each other’s friend requests.',
                style: TextStyle(color: SpacePalette.muted, fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (result == null)
          FilledButton(
            onPressed: _busy ? null : _search,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Search'),
          )
        else
          FilledButton(
            onPressed: _busy ? null : _sendInvite,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Send invite'),
          ),
      ],
    );
  }
}
