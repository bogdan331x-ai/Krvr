# Krvr

Krvr is a Flutter ski tracking application.

Friends, Weather and Account are available in the Home tab.

## Ski map data

The map uses OpenFreeMap/OpenStreetMap for the light style and Esri World
Imagery for satellite imagery, without a Google Maps API key. To merge updated
OpenStreetMap downhill pistes and lifts for Silvretta, including relations, run
`python tool/update_ischgl_data.py`. The update retains existing features.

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

## Session history and GPX

The History tab shows saved routes and session statistics. New recordings save
timestamped GPS samples, enabling altitude and speed charts and GPX sharing.
Older routes can be exported without timestamps or elevation; Strava may reject
such files. Sessions without coordinates cannot be exported.

Runs and downhill time are approximate: a downhill segment requires a GPS
altitude drop of at least 3 m between samples and speed above 2 km/h. A climb,
stop, missing reading, or gap over 30 seconds ends a run. Moving time sums
intervals with speed above 2 km/h and excludes gaps over 30 seconds. Metrics
remain unavailable where there are not enough usable samples. Existing distance,
vertical and speed calculations are unchanged.

Weather is provided by Open-Meteo without an API key. A current weather snapshot
is saved at the beginning of a new recording when available; older sessions
show unavailable weather.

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
