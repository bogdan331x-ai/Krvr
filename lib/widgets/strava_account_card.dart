import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../screens/strava_activities_screen.dart';
import '../strava_service.dart';

class StravaAccountCard extends StatelessWidget {
  const StravaAccountCard({super.key, required this.service});

  final StravaService service;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    Object? failure;
    try {
      await action();
    } on StateError catch (error) {
      failure = error;
    } on Exception catch (error) {
      failure = error;
    }
    if (failure != null) {
      debugPrint('Strava action failed: $failure');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Strava: $failure')));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: service,
    builder: (context, _) {
      final tokens = service.tokens;
      final enabled = service.initialized && !service.isBusy;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Strava',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (service.isBusy ||
                      (!service.initialized && service.error == null))
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                !service.initialized
                    ? service.error == null
                          ? 'Loading Strava…'
                          : 'Strava is unavailable.'
                    : tokens == null
                    ? 'Not connected'
                    : 'Connected',
              ),
              if (tokens != null)
                Chip(
                  avatar: const Icon(Icons.person, size: 18),
                  label: Text('${tokens.athleteName} · ${tokens.athleteId}'),
                ),
              if (service.awaitingAuthorization) ...[
                const SizedBox(height: 8),
                const Text(
                  'Waiting for Strava authorization. Return to Krvr or cancel.',
                ),
              ],
              if (service.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  service.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (service.awaitingAuthorization)
                    TextButton(
                      onPressed: enabled
                          ? () => unawaited(
                              _run(context, service.cancelAuthorization),
                            )
                          : null,
                      child: const Text('Cancel authorization'),
                    )
                  else if (tokens == null)
                    TextButton(
                      onPressed: enabled
                          ? () => unawaited(_run(context, service.connect))
                          : null,
                      child: const Text('Connect Strava'),
                    ),
                  if (tokens != null) ...[
                    TextButton(
                      onPressed: enabled
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    StravaActivitiesScreen(service: service),
                              ),
                            )
                          : null,
                      child: const Text('Import activities'),
                    ),
                    TextButton(
                      onPressed: enabled
                          ? () => unawaited(
                              _run(context, service.refreshConnection),
                            )
                          : null,
                      child: const Text('Refresh'),
                    ),
                    TextButton(
                      onPressed: enabled
                          ? () => unawaited(_run(context, service.disconnect))
                          : null,
                      child: const Text('Disconnect'),
                    ),
                  ],
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-upload after activity'),
                value: service.autoUpload,
                onChanged: !enabled || tokens == null
                    ? null
                    : (value) => unawaited(
                        _run(context, () => service.setAutoUpload(value)),
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
