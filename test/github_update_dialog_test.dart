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
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GitHubUpdateDialog(
            release: release,
            currentVersion: '0.2.7+8',
            canInstall: true,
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
          .widget<TextButton>(find.widgetWithText(TextButton, 'Later'))
          .onPressed,
      isNull,
    );

    firstAttempt.completeError(const GitHubUpdateException('Download failed.'));
    await tester.pump();
    expect(find.text('Download failed.'), findsOneWidget);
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

    Future<void> render(GitHubRelease value, bool canInstall) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GitHubUpdateDialog(
                release: value,
                currentVersion: '0.2.7+8',
                canInstall: canInstall,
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
}
