import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strava_service.dart';
import '../theme/space_theme.dart';

class StravaActivitiesScreen extends StatefulWidget {
  const StravaActivitiesScreen({super.key, required this.service});

  final StravaService service;

  @override
  State<StravaActivitiesScreen> createState() => _StravaActivitiesScreenState();
}

class _StravaActivitiesScreenState extends State<StravaActivitiesScreen> {
  bool _showAll = false;
  String? _actionError;

  @override
  void initState() {
    super.initState();
    try {
      widget.service.loadImportedActivities();
    } on StateError catch (error) {
      _actionError = error.message;
      debugPrint('Strava import setup failed: $error');
    } on Exception catch (error) {
      _actionError = 'Could not load imported activities: $error';
      debugPrint('Strava import setup failed: $error');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _actionError = null);
    try {
      await action();
    } on StateError catch (error) {
      if (mounted) setState(() => _actionError = error.message);
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _actionError = 'Could not import activities: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.service,
    builder: (context, _) {
      final service = widget.service;
      final all = service.importedActivities;
      final activities = _showAll
          ? all
          : all.where((activity) => activity.isSnowSport).toList();
      final message = service.importError ?? _actionError;
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            'Strava activities',
            style: TextStyle(fontFamily: krvrDisplayFontFamily),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: service.isBusy
                            ? null
                            : () => unawaited(_run(service.syncActivities)),
                        child: Text(
                          all.isEmpty ? 'Import activities' : 'Sync new',
                        ),
                      ),
                      if (all.isNotEmpty)
                        TextButton(
                          onPressed: service.isBusy
                              ? null
                              : () => unawaited(
                                  _run(
                                    () => service.syncActivities(full: true),
                                  ),
                                ),
                          child: const Text('Import all'),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show all sports'),
                    value: _showAll,
                    onChanged: (value) => setState(() => _showAll = value),
                  ),
                  if (service.isImporting) const LinearProgressIndicator(),
                  if (message != null)
                    Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: activities.isEmpty
                  ? Center(
                      child: Text(
                        all.isEmpty
                            ? service.importStarted && !service.hasMoreImports
                                  ? 'No activities found.'
                                  : 'No imported activities yet.'
                            : 'No snow sports found. Enable Show all sports.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: activities.length,
                      itemBuilder: (context, index) {
                        final activity = activities[index];
                        return ListTile(
                          title: Text(activity.name),
                          subtitle: Text(
                            '${activity.sportType} · '
                            '${MaterialLocalizations.of(context).formatMediumDate(activity.startTime.toLocal())} · '
                            '${activity.distanceKm.toStringAsFixed(2)} km · '
                            '${Duration(seconds: activity.movingSeconds).inMinutes} min'
                            '${activity.elevationGainMeters == null ? '' : ' · ${activity.elevationGainMeters!.toStringAsFixed(0)} m ascent'}',
                          ),
                          trailing: activity.averageSpeedKmh == null
                              ? null
                              : Text(
                                  '${activity.averageSpeedKmh!.toStringAsFixed(1)} km/h',
                                ),
                        );
                      },
                    ),
            ),
            if (service.hasMoreImports)
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextButton(
                  onPressed: service.isBusy
                      ? null
                      : () => unawaited(_run(service.loadMoreActivities)),
                  child: Text(message == null ? 'Load more' : 'Retry page'),
                ),
              ),
          ],
        ),
      );
    },
  );
}
