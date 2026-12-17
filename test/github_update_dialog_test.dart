import 'dart:async';

import 'package:flutter_application_ski/github_update_service.dart';
import 'package:flutter_application_ski/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const release = GitHubRelease(
    tagName: 'v0.2.8',
    name: 'Krvr v0.2.8',
    body: 'Release notes',
    htmlUrl: 'https://github.com/bogdan331x-ai/Krvr/releases/tag/v0.2.8',
    apkAssetUrl: 'https://github.com/bogdan331x-ai/Krvr/releases/download/v0.2.8/app.apk',
  );

  testWidgets('download progress, failure, retry and installer status', (
    tester,
  ) async {
    final firstAttempt = Completer<void>();
    final secondAttempt = Completer<void>();
    var attempts = 0;
    final controller = GitHubUpdateController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GitHubUpdateDialog(
            release: release,
            currentVersion: '0.2.7+8',
            canInstall: true,
            controller: controller,
            onInstall: (onProgress) {
              attempts++;
              onProgress(10, 100);
              return attempts == 1 ? firstAttempt.future : secondAttempt.future;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Update Now'));
    await tester.pump();
    expect(find.text('Downloading…'), findsOneWidget);
    expect(find.text('10 B / 100 B'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Hide'))
          .onPressed,
      isNotNull,
    );

    firstAttempt.completeError(const GitHubUpdateException('Download failed.'));
    await tester.pump();
    expect(find.text('Download failed.'), findsOneWidget);
    controller.prepare(release, '0.2.7+8');
    expect(controller.errorMessage, 'Download failed.');
    controller.prepare(
      const GitHubRelease(
        tagName: 'v0.3.0+30',
        name: 'v0.3.0',
        body: '',
        htmlUrl: '',
      ),
      '0.2.9+29',
    );
    expect(controller.errorMessage, isNull);
    controller.prepare(release, '0.2.7+8');
    await tester.pump();
    await tester.tap(find.text('Update Now'));
    await tester.pump();
    expect(attempts, 2);
    expect(find.text('Download failed.'), findsNothing);
    secondAttempt.complete();
    await tester.pump();
    expect(
      find.text(
        'Android installer opened. Confirm installation to finish updating.',
      ),
      findsOneWidget,
    );
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('unavailable APK and unsupported platforms disable install', (
    tester,
  ) async {
    const noApk = GitHubRelease(
      tagName: 'v0.2.8',
      name: 'v0.2.8',
      body: '',
      htmlUrl: '',
    );

    final controller = GitHubUpdateController();
    addTearDown(controller.dispose);
    Future<void> render(GitHubRelease value, bool canInstall) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GitHubUpdateDialog(
                release: value,
                currentVersion: '0.2.7+8',
                canInstall: canInstall,
                controller: controller,
                onInstall: (_) async => fail('Install must remain disabled'),
              ),
            ),
          ),
        );

    await render(noApk, true);
    expect(
      find.text('This release does not include an APK asset yet.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'APK unavailable'),
          )
          .onPressed,
      isNull,
    );
    await render(release, false);
    expect(
      find.text('In-app APK installation is only available on Android.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Android only'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'hiding and reopening keeps progress and prevents duplicate installs',
    (tester) async {
      final controller = GitHubUpdateController();
      addTearDown(controller.dispose);
      final completion = Completer<void>();
      late void Function(int, int) reportProgress;
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => GitHubUpdateDialog(
                    release: release,
                    currentVersion: '0.2.9+29',
                    canInstall: true,
                    controller: controller,
                    onInstall: (progress) {
                      attempts++;
                      reportProgress = progress;
                      return completion.future;
                    },
                  ),
                ),
                child: const Text('Open updates'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open updates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update Now'));
      await tester.pump();
      reportProgress(25, 100);
      await tester.pump();
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      expect(find.text('Open updates'), findsOneWidget);
      reportProgress(75, 100);
      await tester.tap(find.text('Open updates'));
      await tester.pumpAndSettle();
      expect(find.text('75 B / 100 B'), findsOneWidget);
      expect(controller.isDownloading, isTrue);
      expect(attempts, 1);
      await controller.start(release, '0.2.9+29', (_) async {
        attempts++;
      });
      expect(attempts, 1);
      completion.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('Close'), findsOneWidget);
    },
  );
}
