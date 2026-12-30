# Krvr

Krvr is a Flutter ski tracking application.

Friends, Weather and Account are available in the Home tab.

## Legal documents

Terms & Conditions and the Privacy Policy are available in My Account and
during account creation. The email sign-up form requires acceptance; Google
sign-in asks for acceptance on every attempt, including for existing accounts.
This UI does not store a consent history. The documents should be reviewed by
legal counsel before release.

## Email authentication

After entering an email, choose Sign in or Create account. Firebase email
enumeration protection can prevent the app from determining whether an account
exists, so the app does not probe accounts with a random password. A
`user-not-found` or ambiguous `invalid-credential` response opens account
creation; the latter can also mean a wrong password, so existing users can
return to Sign in or reset their password.

## Android releases

Current app version: 0.3.5 (build 37). See [CHANGELOG.md](CHANGELOG.md) for
release notes and known limitations.

Regenerate launcher icons with `dart run flutter_launcher_icons`. Version 0.14.4
of the generator also changes the iOS
`ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` settings to
`AppIcon`; restore both settings to `YES` after running it.

Release 0.2.7: New colors & Glass UI, map fixes, weather fixes

Release APKs require the same application ID and signing key as the installed
version. An APK signed with a different key cannot update it; a replacement
key cannot recover that compatibility. Keep the existing keystore and its
credentials private and backed up. Do not uninstall the existing app merely to
work around signing problems without first backing up its data.

For local release builds, configure the ignored `android/key.properties` with
`storeFile` (relative to `android/app` or absolute), `storePassword`, `keyAlias`
and `keyPassword`. Alternatively, set `ANDROID_KEYSTORE_PATH`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.
Environment variables take precedence as a set; incomplete credentials fail the
build rather than falling back. When no signing configuration is present, local
release builds use the debug key with a warning. CI requires release credentials.
Debug-signed APKs cannot update installations signed with another key.

For Mapbox, copy `mapbox.local.json.example` to the ignored
`mapbox.local.json` and set `MAPBOX_ACCESS_TOKEN` to a public `pk.*` token.
Never put a secret `sk.*` token in the app. Optionally set
`MAPBOX_STYLE_MONOCHROME` to override the default style URL. Build with:

```powershell
flutter build apk --release --dart-define-from-file=mapbox.local.json
adb -s <android-device-id> install -r build\app\outputs\flutter-apk\app-release.apk
```

The VS Code launch configuration also passes `mapbox.local.json` as Dart
defines. On Android, when no Dart token is defined, the app optionally falls
back to an Android string resource named `mapbox_access_token`. Do not commit
token-bearing resource files; if neither source is configured, the app reports
the missing token.

The define is compiled into the APK, not loaded from the local file on the
phone. Rebuild and reinstall an existing APK if the token was missing. The
project does not include a native token resource. Do not uninstall an existing
app to work around a signing mismatch without backing up its data.

For the GitHub release workflow, configure repository secrets
`ANDROID_KEYSTORE_BASE64` (the existing keystore encoded as base64),
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, and
the public `pk.*` token in `MAPBOX_ACCESS_TOKEN`.
Also set the repository variable `MAPBOX_STYLE_MONOCHROME` to the same style
URL used in `mapbox.local.json`. The workflow requires this variable so a
missing override cannot silently change the release map's style. Both the token
and style URL are compiled into the APK.
The workflow builds the requested tag and refuses a tag that does not match the
app version. Publish `v0.3.5+37` with the signed APK to make this build visible
to installations on an earlier build. Each release must increase Android's build number and use the
same signing key as existing installations.

The app checks the Krvr GitHub Releases page automatically and from My Account.
On Android, choose **Update Now** to download the APK and open the installer.
The progress dialog can be hidden while the download continues; return to
**My Account** to see its progress. Downloads do not continue if the app exits.
Version tags follow semantic-version precedence; build metadata is normally
ignored. An explicitly numeric build in a tag such as `v0.3.3+35` is also
compared with the installed build number, while a tag without one never triggers
an update for the same version. The Android installer requires user confirmation and may require
permission to install unknown apps.
If the APK is missing or the platform is not Android, installation is disabled.

## iOS builds

iOS 15.0 or later is required by the current Firebase and image picker
dependencies. On macOS, install Flutter, Xcode and CocoaPods, run
`flutter pub get`, then open `ios/Runner.xcworkspace`. Flutter manages plugin
integration using Swift Package Manager and CocoaPods as needed. Select your
Apple team and a unique bundle identifier under Runner's Signing & Capabilities.

The iOS bundle identifier is `com.bogdan.krvr`. Its Firebase configuration is
`ios/Runner/GoogleService-Info.plist`, included in the Runner target. Firebase
initializes from this native file; the previous `IOS_FIREBASE_*` Dart defines
are not used. If changing the bundle identifier or Firebase project, register
the iOS app in Firebase and replace the plist with the matching configuration.
Missing or invalid Firebase configuration is reported on the startup screen.

Location recording and live sharing can continue in the background on iOS.
The photo library permission is used for profile pictures; there is currently
no camera or ski-pass scanning feature. For SideStore, build an iOS release
app on a Mac with `flutter build ios --release --no-codesign`, package the
resulting `Runner.app` in `Payload/` inside an IPA, and sign/install it with
SideStore. A compatible Apple account, device and signing profile are still
required; an unsigned build is not directly installable.

The `ios-workflow` in `codemagic.yaml` builds an unsigned `Krvr.ipa` for
SideStore on pushes to `main`. Connect the repository in Codemagic and set up
its webhook for automatic builds, or start the workflow manually on `main`.
Download the IPA from the build artifacts and sign it with SideStore; the
workflow does not use Apple signing credentials.

## Ski map data

The map uses OpenFreeMap for Light Map (OpenStreetMap tiles as a fallback) and
Esri World Imagery for Satellite, without a Google Maps API key. To merge updated
OpenStreetMap downhill pistes and lifts for Silvretta, including relations, run
`python tool/update_ischgl_data.py`. The update retains existing features.

Light is the default and adds stylized trees over mapped woodland, colored
pistes, dashed lifts and a skier marker at the GPS position. Satellite retains
imagery with the same ski overlays. Light uses stronger hillshade for clearer
relief, with modest elevation exaggeration on supported platforms. The selected
mode lasts for the current app session.

Search the bundled global resort index by name or country from the Map or
Weather screen. Approximate, extensible perimeters select Sölden and Ischgl
from the current GPS fix; dragging outside the selected perimeter switches to
the new resort or viewport after a short debounce. Elsewhere, at zoom 11.5 and
above, details for indexed resorts in the buffered viewport are loaded; the
index is not a complete spatial inventory of every piste. Resort pins cluster
when zoomed out. Parsed resort details stay in memory during the app session.
Remote details are also cached locally for up to 12 resorts; after seven days,
cached details remain available while a refresh runs in the background. Ischgl
and Sinaia prefer bundled GeoJSON, including offline. Unchanged piste sources
are retained across tab switches and movements within a resort.
Perimeters are approximations, not official resort boundaries.

The dots on the left highlight easy (blue), intermediate (red), hard (black),
or lift lines. Tap the active dot again to restore all lines. Green novice and
unknown-difficulty pistes remain visible, but are dimmed while a category is
selected. Tap near a piste or lift to open its details; tap empty map space or
the close button to dismiss it. Changing tabs or resort data clears the
selection.

On Android and iOS, the current MapLibre plugin supports camera pitch and
hillshade but not a raised terrain mesh; real DEM terrain is available on web.
If MapLibre fails, the fallback map is 2D and does not display the tree pattern.
Mapped features are illustrative, not navigation or safety data.

On the Silvretta map, segments are filtered to the ski network near Idalp;
Mathon and disconnected features are excluded. The bounding box is used to
select routes, not to truncate connected routes crossing its edge. Duplicate
OSM edges are removed and nearby endpoints of the same piste are joined within
50 m, while retaining per-segment difficulty. These connections and the
network filter are geographic approximations, not official piste status.
Only downhill pistes with an explicit `ref` or `piste:ref` from 1 to 81
(optionally followed by a, b or c) are displayed and counted, once per
reference. Unreferenced segments can help identify the connected network but
are not displayed or included in the count.
The bundled OSM snapshot currently contains 77 matching references; coverage
depends on the mapped data and is not an authoritative resort inventory.

The map opens at the latest recent GPS fix, or the selected resort when no fix
is available. Use My location to recenter; moving GPS fixes do not move the
camera. Drag or scroll along a map edge to zoom. Friend profile thumbnails are
shared only with users the owner has added as friends. Deploy the updated
`firestore.rules` before using this feature; existing users publish their
thumbnail on their next account save.

Main tabs are initialized on first use and retained between switches. Inactive
tabs pause Flutter animations and nonessential map refresh timers.

Friend search shows a profile preview before sending an invite. The public
profile exposes the preset avatar and the total number of recorded activities
to signed-in users; sessions stay private and photos are shared only with
permitted friends.
Existing accounts publish their activity count on their next successful account
save, so older profiles may temporarily show the count as unavailable.
The friends leaderboard includes friends without a live location; location
actions are available only while their shared location is available.
On the map, tap a friend's compact pin to see their name and the age of their
last location update. The map follows their location while selected; dragging
the map, tapping empty space, or closing the card stops following. The camera
ignores movements under 3 meters, coalesces rapid updates, and uses a short
prediction capped at 6 meters for recent, plausible fixes. Prediction affects
only the follow camera, not shared locations, pins, or recorded GPS samples.

Controls use a shared grey glass surface. Backdrop blur is opt-in and nested
surfaces reuse the existing blur; the reusable glass slider uses a value
notifier so its updates need not rebuild the surrounding screen.

## Session history and GPX

Telemetry shows the recorded route above an expandable stats sheet. Start a
session, then use Pause/Resume or Stop. Pausing excludes time and movement from
the recording while live GPS and opted-in location sharing continue. Resuming
starts a new route segment, including for short pauses.
Starting a new session also enables live location sharing when signed in; the
manual toggle can still turn it off during the session. Stopping the session
turns sharing off, including a previous manual opt-in. Automatic session sharing
is not saved as a persistent opt-in. GPS recording remains local if sharing is
unavailable; when offline, the stop update reaches Firestore after reconnection.
On Android and iOS, accepted samples are written to a per-account SQLite
recording while the session is active, without requiring mobile data. If the
app is interrupted, the saved recording reopens paused; resume or finish it.
Samples still being written when the process is killed may be lost. A storage
error pauses the recording and must be resolved before resuming. Raw local
samples remain until the session or account is deleted. This buffer and
interrupted-session recovery are not available on web or desktop.
When a saved session beats the previous personal top speed and exceeds 50 km/h,
Telemetry celebrates the new record; lower records are still saved normally.

Android background recording uses an ongoing location notification. Enable
precise location, allow background location and consider setting battery use to
Unrestricted; Android force-stop and device-specific restrictions can still
interrupt tracking. Reopening the app does not automatically resume recording.
On Android 13 and later, Krvr requests notification permission before starting
a recording. Recording can continue if it is denied, but the notification may
not appear in the notification drawer.
Firestore sessions retain their legacy route field for older app versions and
also store encoded full and five-metre-simplified route segments. Ski tracks
are not snapped to roads.
Telemetry uses the same map data and styling as Map for one resort at a time.
It follows the nearby GPS resort, or a resort explicitly selected on Map.
A manual selection remains active until GPS enters a different resort or a
recording starts at a nearby resort. Without GPS or a selection, no resort is
loaded. The route and GPS marker remain visible independently of the resort.

Recordings and saved tracks are matched to the nearest indexed resort within
20 km, using sampled track points where available. The index contains resort
centres, not boundaries, so this is an approximation; a recording without a
nearby match is saved as an unknown resort.

The History tab shows saved routes and session statistics. New recordings save
timestamped GPS samples, enabling altitude and speed charts and GPX sharing.
Open an activity's menu to share a GPX file, preview and share a PNG card
containing the displayed map and statistics, or delete the session after
confirmation. Map tiles in the shared card depend on network availability.
Older routes can be exported without timestamps or elevation; Strava may reject
such files. Sessions without coordinates cannot be exported.

Runs and downhill time are approximate: a downhill segment requires a GPS
altitude drop of at least 3 m between samples and speed above 2 km/h. A climb,
stop, missing reading, or gap over 30 seconds ends a run. Moving time sums
intervals with speed above 2 km/h and excludes gaps over 30 seconds. Metrics
remain unavailable where there are not enough usable samples. Existing distance,
vertical and speed calculations are unchanged. Duration excludes pauses;
elapsed time includes them and is unavailable for sessions without a start time.

Weather is provided by Open-Meteo without an API key. A current weather snapshot
is requested for the detected resort during a new recording when available; older sessions
show unavailable weather. Home conditions refresh every five minutes while the
app is active, when returning to Home, and when the app resumes.
In Weather, search for a resort and select **Add to Home** to save one resort
in the account profile. Selecting another resort lets you replace it, and
**Remove from Home** clears it. The saved forecast is separate from GPS-based
mountain conditions; tapping its Home card opens Weather for that resort.

## Account deletion

Deploy `firestore.rules` before using account deletion. The application requires
password reauthentication and removes the signed-in user's accessible local
data, Firestore documents and Firebase Authentication account. References and
sent invitations under other users' accounts cannot be removed by the client
and may remain. Deletion can be partial if a network or permission error occurs;
the account screen reports the failure and allows a retry.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
# Strava integration

The mobile app connects to Strava through Firebase Callable Functions v2 in
`us-central1`. The app requests `activity:write` and `activity:read` and stores
its access and refresh tokens in platform secure storage. Existing Strava
connections must disconnect and reconnect to grant the new read scope.
Private activities are not requested. Imports are stored in a separate,
device-local list and do not change Krvr history, statistics, or ranks. Sync
loads pages incrementally; **Import all** checks older activities again. The
default view shows snow sports, with an option to show other sports.
The callable receives the device's tokens only for the import request; it does
not store them in Firestore. If a connection is lost while a refresh response
is being returned, reconnecting may be necessary. Uploads and their retry state
are kept locally per Krvr account. Activities require timestamped GPS points;
a session without them is shown as failed rather than exported with invented times.

## Deployment

1. Enable Firebase Authentication, Firestore, and Cloud Functions in the same
   Firebase project used by the app. Cloud Functions deployment requires the
   appropriate Firebase billing plan.
2. Set the Strava application's authorization callback domain to
   `stravacallback-ed5cpn4jha-uc.a.run.app`.
3. Configure the function parameters `STRAVA_CLIENT_ID` as `310436` and
   `STRAVA_CALLBACK_URL` as
   `https://stravacallback-ed5cpn4jha-uc.a.run.app`. These are server
   parameters, not Flutter build defines. Set the secret with
   `firebase functions:secrets:set STRAVA_CLIENT_SECRET`. Never put the secret
   in Flutter configuration or source control.
4. Configure Firestore TTL on the `expiresAt` field of the
   `_stravaOAuthStates` collection group. OAuth state documents are
   inaccessible to clients and normally deleted after the app securely saves
   the tokens; TTL removes abandoned documents.
5. Deploy the functions and Firestore rules using the Firebase CLI. Rebuild the
   app to register the OAuth callback link.

Strava authorization opens the installed Strava app or the browser. The
callback page contains an **Open Krvr** link if the browser blocks automatic
return. If authorization is abandoned, use **Cancel authorization** in Account
before trying again. Background retry depends on Android allowing the application
process to run; reopening the app also resumes the queue. If an upload response is lost,
check Strava before manually retrying: an external ID cannot guarantee that an
ambiguous request was not already accepted. If disconnect cannot reach Strava,
Krvr deletes its local tokens and asks you to revoke access in Strava settings.
