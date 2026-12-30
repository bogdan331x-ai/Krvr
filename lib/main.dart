import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:battery_plus/battery_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, MissingPluginException, PlatformException, rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'auth_screen.dart';
import 'config/map_config.dart';
import 'firebase_options.dart';
import 'firebase_ski_repository.dart';
import 'github_update_service.dart';
import 'legal/legal_texts.dart';
import 'models/krvr_rank.dart';
import 'models/friend_leaderboard.dart';
import 'models/profile_birth_date.dart';
import 'screens/history_screen.dart';
import 'screens/weather_screen.dart';
import 'services/google_auth_service.dart';
import 'services/friend_camera_follow.dart';
import 'services/friend_photo_cache.dart';
import 'services/gps_fix_filter.dart';
import 'services/location_watch_policy.dart';
import 'services/map_interaction_gate.dart';
import 'services/presence_write_queue.dart';
import 'services/resort_data_service.dart';
import 'services/resort_index.dart';
import 'services/resort_map_selection.dart';
import 'services/recording_notification_permission.dart';
import 'services/session_estimates.dart';
import 'services/session_recording_service.dart';
import 'services/ski_account_storage.dart';
import 'services/ski_activity_analyzer.dart';
import 'services/ski_polyline.dart';
import 'services/ski_recording_store.dart';
import 'services/telemetry_resort_selection.dart';
import 'services/telemetry_track_segments.dart';
import 'services/weather_service.dart';
import 'ski_map_data.dart';
import 'services/gpx_exporter.dart';
import 'strava_models.dart';
import 'strava_service.dart';
import 'theme/space_theme.dart';
import 'ui/liquid_glass.dart';
import 'widgets/accent_reflection.dart';
import 'widgets/add_friend_dialog.dart';
import 'widgets/birth_date_field.dart';
import 'widgets/draggable_glass_tab_strip.dart';
import 'widgets/home_section_bar.dart';
import 'widgets/home_weather_card.dart';
import 'widgets/legal_document_sheet.dart';
import 'widgets/live_friend_map.dart';
import 'widgets/favorite_resorts.dart';
import 'widgets/map_edge_zoom.dart';
import 'widgets/map_attribution.dart';
import 'widgets/mapbox_style_support.dart';
import 'widgets/password_reset_action.dart';
import 'widgets/retained_tab_stack.dart';
import 'widgets/resort_search.dart';
import 'widgets/scroll_edge_fade.dart';
import 'widgets/ski_map_category.dart';
import 'widgets/ski_map_category_selector.dart';
import 'widgets/ski_map_feature_callout.dart';
import 'widgets/ski_map_selectable_layer.dart';
import 'widgets/ski_map_style.dart';
import 'widgets/strava_account_card.dart';
import 'widgets/rank_dialogs.dart';
import 'widgets/telemetry_dashboard.dart';
import 'widgets/telemetry_route_map.dart';
import 'widgets/top_speed_celebration.dart';
import 'widgets/user_location_map.dart';

part 'models/app_constants.dart';
part 'models/dashboard_models.dart';
part 'services/session_data_service.dart';

bool _mapboxAvailable = false;

/// Translates the existing GL style properties into Mapbox style-spec layers.
class _MapboxStyleAdapter {
  _MapboxStyleAdapter(this.map);

  final mapbox.MapboxMap map;

  Future<Set<String>> getSourceIds() async => (await map.getStyleSources())
      .whereType<mapbox.StyleObjectInfo>()
      .map((s) => s.id)
      .toSet();

  Future<void> addImage(String id, Uint8List bytes) =>
      map.addImage(id, 1, mapbox.StyleImage.bytes(bytes));

  Future<void> addGeoJsonSource(
    String id,
    Map<String, dynamic> data, {
    Map<String, Object> options = const {},
  }) => upsertMapboxGeoJsonSource(map, id, data, options: options);

  Future<void> setGeoJsonSource(String id, Map<String, dynamic> data) =>
      map.setStyleSourceProperty(id, 'data', jsonEncode(data));

  Future<void> setLayerProperties(
    String id,
    maplibre.LayerProperties properties,
  ) async {
    for (final entry in properties.toJson().entries) {
      await map.setStyleLayerProperty(id, entry.key, entry.value);
    }
  }

  Future<void> _addLayer(
    String type,
    String source,
    String id,
    maplibre.LayerProperties properties, {
    Object? filter,
    double? minzoom,
    double? maxzoom,
  }) async {
    final paint = <String, dynamic>{};
    final layout = <String, dynamic>{};
    const symbolPaint = {
      'icon-opacity',
      'icon-color',
      'icon-halo-color',
      'icon-halo-width',
      'icon-halo-blur',
      'icon-translate',
      'icon-translate-anchor',
      'text-opacity',
      'text-color',
      'text-halo-color',
      'text-halo-width',
      'text-halo-blur',
      'text-translate',
      'text-translate-anchor',
    };
    for (final entry in properties.toJson().entries) {
      final isLayout = type == 'symbol'
          ? !symbolPaint.contains(entry.key)
          : entry.key == 'visibility' ||
                entry.key == 'line-cap' ||
                entry.key == 'line-join' ||
                entry.key == 'line-miter-limit' ||
                entry.key == 'line-round-limit';
      (isLayout ? layout : paint)[entry.key] = entry.value;
    }
    await map.addStyleLayer(
      jsonEncode({
        'id': id,
        'type': type,
        'source': source,
        'filter': ?filter,
        'minzoom': ?minzoom,
        'maxzoom': ?maxzoom,
        if (paint.isNotEmpty) 'paint': paint,
        if (layout.isNotEmpty) 'layout': layout,
      }),
      null,
    );
  }

  Future<void> addCircleLayer(
    String source,
    String id,
    maplibre.CircleLayerProperties properties, {
    Object? filter,
    double? minzoom,
    double? maxzoom,
    bool? enableInteraction,
  }) => _addLayer(
    'circle',
    source,
    id,
    properties,
    filter: filter,
    minzoom: minzoom,
    maxzoom: maxzoom,
  );

  Future<void> addLineLayer(
    String source,
    String id,
    maplibre.LineLayerProperties properties, {
    Object? filter,
    double? minzoom,
    double? maxzoom,
    bool? enableInteraction,
  }) => _addLayer(
    'line',
    source,
    id,
    properties,
    filter: filter,
    minzoom: minzoom,
    maxzoom: maxzoom,
  );

  Future<void> addSymbolLayer(
    String source,
    String id,
    maplibre.SymbolLayerProperties properties, {
    Object? filter,
    double? minzoom,
    double? maxzoom,
    bool? enableInteraction,
  }) => _addLayer(
    'symbol',
    source,
    id,
    properties,
    filter: filter,
    minzoom: minzoom,
    maxzoom: maxzoom,
  );

  Future<void> addFillLayer(
    String source,
    String id,
    maplibre.FillLayerProperties properties, {
    Object? filter,
    double? minzoom,
    double? maxzoom,
    bool? enableInteraction,
  }) => _addLayer(
    'fill',
    source,
    id,
    properties,
    filter: filter,
    minzoom: minzoom,
    maxzoom: maxzoom,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MapConfig.configure();
  if (kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    try {
      _mapboxAvailable = (await mapbox.MapboxOptions.accessToken).isNotEmpty;
    } on Object catch (error, stackTrace) {
      debugPrint('Mapbox configuration unavailable: $error\n$stackTrace');
    }
  }
  try {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await Firebase.initializeApp();
    } else {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    runApp(const SkiTrackerApp());
  } on FirebaseException catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Firebase startup',
      ),
    );
    runApp(const SkiTrackerApp(firebaseInitializationFailed: true));
  } on PlatformException catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Firebase startup',
      ),
    );
    runApp(const SkiTrackerApp(firebaseInitializationFailed: true));
  }
}

class SkiTrackerApp extends StatelessWidget {
  const SkiTrackerApp({super.key, this.firebaseInitializationFailed = false});

  final bool firebaseInitializationFailed;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Krvr',
      debugShowCheckedModeBanner: false,
      theme: buildSpaceTheme(),
      scrollBehavior: const EdgeFadeScrollBehavior(),
      home: firebaseInitializationFailed
          ? const _FirebaseStartupErrorScreen()
          : StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _FirebaseStartupErrorScreen();
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    backgroundColor: _obsidian,
                    body: Center(
                      child: CircularProgressIndicator(color: _champagne),
                    ),
                  );
                }
                final user = snapshot.data;
                return user == null
                    ? const AuthScreen()
                    : LiveDashboardScreen(user: user);
              },
            ),
    );
  }
}

class _FirebaseStartupErrorScreen extends StatelessWidget {
  const _FirebaseStartupErrorScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: _obsidian,
    body: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Firebase is unavailable. Check the app configuration and your connection, then restart the app.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _ivory),
        ),
      ),
    ),
  );
}

String _friendLocationStatus(_Friend? friend) {
  if (friend == null) return 'NOT SHARING LIVE LOCATION';
  if (friend.isLive) {
    return 'LIVE · ${friend.speedKmh.toStringAsFixed(0)} km/h';
  }
  final age = DateTime.now().difference(friend.lastSeenAt);
  if (age <= const Duration(seconds: 45)) return 'Last seen just now';
  final minutes = (age.inSeconds + 59) ~/ 60;
  return 'Last seen $minutes min ago';
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

double _jsonDouble(Object? value) =>
    value is num && value.toDouble().isFinite ? value.toDouble() : 0;

int _jsonInt(Object? value) => value is num ? value.toInt() : 0;

LatLng? _decodeLatLng(Object? value) {
  final Object? latitude;
  final Object? longitude;
  if (value is Map) {
    latitude = value['lat'] ?? value['latitude'];
    longitude = value['lng'] ?? value['longitude'];
  } else if (value is List && value.length >= 2) {
    latitude = value[0];
    longitude = value[1];
  } else {
    return null;
  }
  if (latitude is! num || longitude is! num) return null;
  final lat = latitude.toDouble();
  final lon = longitude.toDouble();
  if (!lat.isFinite ||
      !lon.isFinite ||
      lat < -90 ||
      lat > 90 ||
      lon < -180 ||
      lon > 180) {
    return null;
  }
  return LatLng(lat, lon);
}

List<LatLng> _decodeTrackPoints(Object? value) {
  if (value is! List) return const [];
  return value.map(_decodeLatLng).whereType<LatLng>().toList(growable: false);
}

Uint8List? _decodePhotoBytes(Object? value) {
  if (value is! String || value.isEmpty) return null;
  try {
    return Uint8List.fromList(base64Decode(value));
  } on FormatException {
    return null;
  }
}

typedef _MapFeature = SkiMapFeature;

extension _MapFeaturePresentation on SkiMapFeature {
  String get number {
    final candidates = isLift ? [ref] : [pisteRef, ref];
    for (final candidate in candidates) {
      if (candidate != null && candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
    }
    final namedNumber = name?.trim();
    if (namedNumber != null &&
        RegExp(r'^\d+[a-zA-Z]?(?:-\d+[a-zA-Z]?)?$').hasMatch(namedNumber)) {
      return namedNumber;
    }
    return '${isLift ? 'L' : 'P'}-${id.padLeft(3, '0')}';
  }

  String get displayName {
    final taggedName = name?.trim();
    if (taggedName != null && taggedName.isNotEmpty && taggedName != number) {
      return taggedName;
    }
    return '${isLift ? _liftTypeLabel(aerialway) : _pisteTypeLabel(pisteType)} $number';
  }

  String get typeLabel => isLift
      ? _liftTypeLabel(aerialway)
      : '${_difficultyLabel(difficulty)} · ${_pisteTypeLabel(pisteType)}';

  String get statusLabel => _featureStatusLabel(status);
}

String _liftTypeLabel(String? aerialway) {
  final normalized = aerialway?.toLowerCase();
  switch (normalized) {
    case 'gondola':
      return 'Gondola';
    case 'cable_car':
    case 'cablecar':
      return 'Cable car';
    case 'chair_lift':
    case 'chairlift':
      return 'Chairlift';
    case 'mixed_lift':
      return 'Mixed lift';
    case 'drag_lift':
    case 't-bar':
    case 'platter':
    case 'rope_tow':
      return 'Drag lift${normalized == 'platter' ? ' · platter' : ''}';
    default:
      final label = normalized?.replaceAll('_', ' ').trim();
      return label == null || label.isEmpty ? 'Lift' : label;
  }
}

String _pisteTypeLabel(String? pisteType) {
  final normalized = pisteType?.replaceAll('_', ' ').trim();
  if (normalized == null || normalized.isEmpty) return 'Piste';
  return normalized[0].toUpperCase() + normalized.substring(1);
}

String _difficultyLabel(String? difficulty) {
  final normalized = difficulty?.toLowerCase();
  switch (normalized) {
    case 'novice':
    case 'easy':
      return 'Easy';
    case 'intermediate':
      return 'Intermediate';
    case 'advanced':
      return 'Advanced';
    case 'expert':
      return 'Expert';
    case 'freeride':
      return 'Freeride';
    default:
      return 'Difficulty unknown';
  }
}

String _featureStatusLabel(String? status) {
  final normalized = status?.trim().toLowerCase();
  if (normalized == 'open') return 'Open';
  if (normalized == 'closed' ||
      normalized == 'disused' ||
      normalized == 'abandoned') {
    return 'Closed';
  }
  return 'Not reported';
}

Color _colorForDifficulty(String? diff) => skiMapDifficultyColor(diff);

String _formatNavigationDistance(double distanceMeters) =>
    distanceMeters >= 1000
    ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
    : '${distanceMeters.round()} m';

String _bearingLabel(LatLng from, LatLng to) {
  final latitude1 = from.latitude * math.pi / 180;
  final latitude2 = to.latitude * math.pi / 180;
  final longitudeDifference = (to.longitude - from.longitude) * math.pi / 180;
  final y = math.sin(longitudeDifference) * math.cos(latitude2);
  final x =
      math.cos(latitude1) * math.sin(latitude2) -
      math.sin(latitude1) * math.cos(latitude2) * math.cos(longitudeDifference);
  final degrees = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  return _directions[((degrees + 22.5) ~/ 45) % _directions.length];
}

class LiveDashboardScreen extends StatefulWidget {
  final User user;

  const LiveDashboardScreen({required this.user, super.key});

  @override
  State<LiveDashboardScreen> createState() => _LiveDashboardScreenState();
}

enum _HomeSection { home, friends, weather, me }

class _LiveDashboardScreenState extends State<LiveDashboardScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final FirebaseSkiRepository _repository = FirebaseSkiRepository();
  late final StravaService _strava = StravaService(widget.user.uid);
  late final Future<void> _stravaInitialization;

  final ValueNotifier<int> _selectedTabNotifier = ValueNotifier(0);
  int get _selectedTab => _selectedTabNotifier.value;
  set _selectedTab(int index) {
    final previous = _selectedTabNotifier.value;
    if (previous == index) return;
    final generation = ++_tabTransitionGeneration;
    if (previous == 2) _suspendMapTab();
    _selectedTabNotifier.value = index;
    if (index == 2) _resumeMapTab(generation);
  }

  int _tabTransitionGeneration = 0;
  bool _didInitialCameraSetup = false;
  _HomeSection _selectedHomeSection = _HomeSection.home;
  String _profileUsername = 'AlpineSkier';
  int _profileAvatarIndex = 0;
  Uint8List? _profilePhotoBytes;
  DateTime? _profileBirthDate;
  bool _accountLoaded = false;
  final ValueNotifier<Set<String>> _favoriteResortIds = ValueNotifier({});
  String? _homeWeatherResortId;
  Future<WeatherSnapshot>? _savedWeatherFuture;
  DateTime? _savedWeatherRequestedAt;
  late final String _activeAccountKey = widget.user.uid;
  String get _liveLocationOptInPreferenceKey =>
      'live_location_opt_in_$_activeAccountKey';
  String get _backgroundLocationPromptPreferenceKey =>
      'background_location_prompted_$_activeAccountKey';
  late Future<void> _accountLoadFuture;
  bool _startupSettled = false;
  final SkiAccountStorage _accountStorage = SkiAccountStorage();
  final Set<String> _friendIds = {};
  final Map<String, Map<String, dynamic>?> _friendProfiles = {};
  final FriendPhotoCache _friendPhotoCache = FriendPhotoCache(
    _decodePhotoBytes,
  );
  final Map<String, ({String id, Uint8List bytes})> _renderedFriendAvatars = {};
  final Map<String, Map<String, dynamic>?> _friendPresences = {};
  final Map<String, StreamSubscription<Map<String, dynamic>?>>
  _friendProfileSubscriptions = {};
  final Map<String, StreamSubscription<bool>> _friendGrantSubscriptions = {};
  final Map<String, StreamSubscription<Map<String, dynamic>?>>
  _friendPhotoSubscriptions = {};
  final Map<String, StreamSubscription<Map<String, dynamic>?>>
  _friendPresenceSubscriptions = {};
  StreamSubscription<List<String>>? _friendLinksSubscription;
  StreamSubscription<List<FriendInvite>>? _incomingFriendInvitesSubscription;
  final List<FriendInvite> _pendingFriendInvites = [];
  final Set<String> _friendInviteActionIds = {};
  bool _pendingFriendInvitesLoading = true;
  String? _pendingFriendInvitesError;
  int _incomingFriendInviteGeneration = 0;
  Timer? _friendPresenceExpiryTimer;
  Timer? _liveLocationHeartbeatTimer;
  Timer? _watchRequestDebounce;
  Timer? _incomingBumpTimer;
  StreamSubscription<Map<String, DateTime>>? _locationWatchSubscription;
  final _locationWatchPolicy = LocationWatchPolicy();
  Map<String, DateTime> _incomingWatches = {};
  Map<String, DateTime> _authorizedWatches = {};
  final _watchRequestThrottle = WatchRequestThrottle();
  DateTime? _lastIncomingBumpAt;
  DateTime? _lastLocationAttemptAt;
  String? _outgoingWatchUid;
  final ValueNotifier<bool> _watchRequestFailed = ValueNotifier(false);
  bool _locationRefreshInProgress = false;
  bool _pendingLocationBump = false;
  Future<void> _watchWriteQueue = Future<void>.value();
  final PresenceWriteQueue _presenceWrites = PresenceWriteQueue();
  Future<void> _liveLocationPreferenceWrites = Future<void>.value();
  int _liveLocationChangeGeneration = 0;
  bool _automaticLiveSharing = false;
  _PersonalRecords _personalRecords = _PersonalRecords.empty;
  double _loadedBestMaxSpeedKmh = 0;
  late _DailyStats _todayStats = _DailyStats.emptyFor(DateTime.now());
  final List<_Friend> _friends = [];
  final ValueNotifier<_Friend?> _selectedFriendNotifier = ValueNotifier(null);
  final ValueNotifier<_Friend?> _selectedFriendPinNotifier = ValueNotifier(
    null,
  );
  final Map<String, (_Friend, bool, Marker)> _friendMarkerCache = {};
  int _friendMapRevision = 0;
  final ValueNotifier<List<Marker>> _friendMarkersNotifier = ValueNotifier(
    const <Marker>[],
  );
  final ValueNotifier<Offset?> _selectedFriendMapboxOffset = ValueNotifier(
    null,
  );
  bool _friendProjectionRunning = false;
  bool _friendProjectionPending = false;
  Timer? _friendProjectionTimer;
  int _friendSelectionGeneration = 0;
  int _mapboxTapGeneration = 0;
  final ValueNotifier<_CloudSyncStatus> _cloudSyncStatusNotifier =
      ValueNotifier(_CloudSyncStatus.checking);
  final ValueNotifier<_LiveMapSnapshot> _liveMapSnapshot = ValueNotifier(
    const _LiveMapSnapshot(
      position: null,
      accuracyM: null,
      trackSegments: <List<LatLng>>[],
      telemetryTrackSegments: <List<LatLng>>[],
      trackRevision: 0,
      locationStatus: 'GPS waiting',
      hasRealGpsFix: false,
    ),
  );
  final ValueNotifier<_NavigationPlan?> _navigationPlanNotifier =
      ValueNotifier<_NavigationPlan?>(null);
  bool _isRecording = false;
  bool get _isSessionPaused => _isRecording && _sessionRecording.isPaused;
  final Stopwatch _sessionStopwatch = Stopwatch();
  DateTime? _sessionStartedAt;
  late Future<WeatherSnapshot> _homeWeatherFuture;
  Timer? _homeWeatherTimer;
  bool _shareLiveLocationEnabled = false;
  bool _liveLocationSyncError = false;
  _SkiZone _selectedZone = _skiZones.first;
  _SkiZone? _recordingZone;
  Resort? _recordingResort;
  ResortIndex? _resortIndex;
  Resort? _gpsResort;
  Resort? _selectedIndexedResort;
  Resort? _weatherSelectedResort;
  String? _resortIndexError;
  bool _resortsSourceDirty = true;
  late final ResortDataService _resortData = ResortDataService(
    onRefreshed: _handleRefreshedResort,
  );
  final ResortMapSelection _mapResortSelection = ResortMapSelection();
  bool _pendingManualResortMove = false;
  bool _visibleResortsDirty = false;
  BufferedMapBounds? _resortViewportBounds;
  final Map<String, SkiMapDataset> _resortDatasets = {};
  final Map<String, Future<SkiMapDataset>> _resortDatasetLoads = {};
  Set<String> _visibleResortIds = {};
  List<Marker> _fallbackResortMarkers = [];
  List<_MapFeature> _telemetryFeatures = [];
  String? _telemetryMapError;
  DateTime? _telemetryRetryAfter;
  String? _telemetryResortId;
  int _telemetryLoadGeneration = 0;
  final TelemetryResortSelection _telemetrySelection =
      TelemetryResortSelection();
  int _resortViewportGeneration = 0;
  Timer? _resortViewportTimer;
  Timer? _sessionTimer;
  Timer? _gpsFallbackTimer;
  Timer? _locationRetryTimer;
  Timer? _mapLibreLoadTimeout;
  Timer? _mapLibreLiveUpdateTimer;
  StreamSubscription<User?>? _authStateSubscription;
  StreamSubscription<Position>? _positionSubscription;
  static const resortDetailMinZoom = 11.5;
  bool _explicitSignOutInProgress = false;
  bool _accountDeletionInProgress = false;
  bool _accountDeletionBusy = false;
  int _activeCloudAccountSaves = 0;
  DateTime? _lastCloudAccountSaveAt;
  bool _locationRequestStarted = false;
  LocationStreamProfile? _locationRequestProfile;
  int _locationRequestGeneration = 0;
  int _locationRetryAttempt = 0;
  bool _hasRealGpsFix = false;
  bool _isAppInForeground = true;
  bool _hasBackgroundLocationPermission = false;
  bool _backgroundLocationPermissionPrompted = false;
  bool _recordingBackgroundNoticeShown = false;
  final GitHubUpdateService _githubUpdateService = GitHubUpdateService();
  final GitHubUpdateController _updateController = GitHubUpdateController();
  DateTime? _lastUpdateCheckAt;
  DateTime? _lastUpdateAttemptAt;
  String? _lastUpdatePromptedKey;
  bool _isCheckingForUpdates = false;
  bool _isUpdateDialogShowing = false;
  bool _mapLibreFailed = !_mapboxAvailable;
  String? _mapFailureReason = _mapboxAvailable
      ? null
      : (kIsWeb ||
                defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS) &&
            MapConfig.accessToken.isEmpty
      ? MapConfig.missingAccessTokenMessage
      : 'Mapbox is unavailable on this device or its access token is missing.';
  bool _mapLibreStyleReady = false;
  bool _mapLibreLayersInstalling = false;
  bool _mapLibreStyleReloadPending = false;
  bool _mapLibreStyleLoaded = false;
  int _mapLibreStyleEpoch = 0;
  Timer? _mapboxTerrainDiagnosticTimer;
  final MapboxReliefQueue _mapboxReliefQueue = MapboxReliefQueue();
  bool _mapboxTerrainUpdating = false;
  final Set<String> _mapLibreSourceIds = {};
  final SkiMapSourceGuard _slopesSourceGuard = SkiMapSourceGuard();
  int _slopesDataRevision = 0;
  bool _mapLibreRefreshing = false;
  bool _mapLibreRefreshPending = false;
  bool _mapLibreRefreshPendingMap = false;
  int _mapLibreRefreshToken = 0;
  _LiveMapSnapshot? _lastMapLibreLiveSnapshot;
  int? _lastMapLibreFriendRevision;
  int? _lastMapLibreTrackRevision;
  String? _lastMapLibreOverlayUid;
  String? _lastMapLibreUsername;
  static const _dynamicMapLibreSources = {
    'ski-source',
    'ski-label-source',
    'highlight-source',
    'live-source',
    'track-source',
    'resorts-source',
    'navigation-source',
  };
  String _locationStatus = 'GPS waiting';
  LatLng? _currentPosition;
  final List<LatLng> _currentTrackPoints = [];
  final List<List<LatLng>> _currentTrackSegments = [];
  final TelemetryTrackSegments _telemetryTrack = TelemetryTrackSegments();
  int _trackRevision = 0;
  final SessionRecordingService _sessionRecording = SessionRecordingService();
  late final Future<void> _recordingBufferReady;
  SkiRecordingStore? _recordingStore;
  Object? _recordingBufferError;
  String? _recordingBufferId;
  Future<void> _recordingWrites = Future<void>.value();
  bool _recordingTransition = false;
  Completer<void>? _recordingTransitionCompletion;
  bool _recordingStorageFailed = false;
  int _recordingRestoredSeconds = 0;
  DateTime? _lastAcceptedGpsTimestamp;
  double? _lastAcceptedGpsAccuracyM;
  DateTime? _lastTrackAnchorTimestamp;
  double? _lastTrackAnchorAccuracyM;
  double? _lastAltitudeM;

  bool _showReliefContours = true;
  bool _useMapLibre = _mapboxAvailable;
  final int _mapStyleGeneration = 0;
  int? _mapboxViewportGeneration;
  mapbox.CameraViewportState? _mapboxInitialViewport;
  bool _is3DEnabled = true;
  final MapController _mapController = MapController();
  _MapboxStyleAdapter? _mapLibreController;
  final List<StreamSubscription<mapbox.MapContentGestureContext>>
  _mapboxGestureSubscriptions = [];
  StreamSubscription<mapbox.MapKeyboardGestureContext>?
  _mapboxKeyboardSubscription;
  late final MapInteractionGate _mapInteractionGate = MapInteractionGate(
    onSettled: _onMapInteractionSettled,
  );
  bool _mapViewportDeferred = false;
  bool _mapRefreshDeferred = false;
  bool _mapRefreshDeferredMap = false;
  ({String uid, LatLng target})? _deferredFriendTarget;
  bool _friendMarkerFilterOverridden = false;
  bool _friendMarkerFilterRestricted = false;
  Future<void> _friendMarkerFilterWrites = Future<void>.value();
  AnimationController? _fallbackFollowAnimation;
  LatLng? _fallbackFollowStart;
  LatLng? _fallbackFollowTarget;
  bool _fallbackMapReady = false;
  final Set<String> _mapLibreAvatarImages = {};
  LatLng _mapViewCenter = _ischglCenter;
  double? _mapViewZoom;
  double _mapViewBearing = 0;
  double _mapViewTilt = 60;
  LatLng? _pendingEntryCenter;
  int _mapEntryGeneration = 0;

  double _currentSpeedKmh = 0.0;
  double _currentHeadingDegrees = 0.0;
  double _maxSpeedKmh = 0.0;
  int _altitudeM = 2320;
  int _verticalDropM = 0;
  final ValueNotifier<int?> _batteryPercentNotifier = ValueNotifier(null);
  final Battery _battery = Battery();
  Timer? _batteryTimer;
  StreamSubscription<BatteryState>? _batterySubscription;
  WeatherSnapshot? _recordingWeather;
  int _recordingWeatherGeneration = 0;
  int _elapsedSeconds = 0;
  double _totalDistanceKm = 0;
  double _downhillDistanceKm = 0;
  int _liftsTaken = 0;
  int _uphillSegmentMeters = 0;
  bool _isUphill = false;

  String _osmStatus = 'Loading Ischgl GeoJSON...';
  int _pisteCount = 0;
  int _liftCount = 0;
  List<Polyline> _mapGlowPolylines = [];
  List<Polyline<_MapFeature>> _mapPolylines = [];
  List<Polyline<_MapFeature>> _selectedMapPolylines = [];
  List<_MapFeature> _mapFeatures = [];
  final ValueNotifier<SkiMapCategory?> _selectedSkiCategory = ValueNotifier(
    null,
  );
  bool _mapCategoryUpdating = false;
  bool _mapCategoryUpdatePending = false;
  _MapFeature? _selectedMapFeature;
  final FriendCameraFollow _friendCameraFollow = FriendCameraFollow();
  late final FriendCameraQueue _friendCameraQueue = FriendCameraQueue(
    move: (target) async {
      if (!mounted ||
          !_isAppInForeground ||
          _selectedTab != 2 ||
          _selectedFriendUid == null) {
        return;
      }
      if (_useMapLibre && !_mapLibreFailed) {
        final controller = _mapLibreController;
        if (controller != null) await _easeCameraToFriend(controller, target);
      } else if (_fallbackMapReady) {
        await _animateFallbackFriendCamera(target);
      }
    },
    onError: (error, stackTrace) =>
        debugPrint('Friend camera update failed: $error\n$stackTrace'),
  );
  String? get _selectedFriendUid => _friendCameraFollow.selectedUid;
  final List<_SkiSession> _sessions = [];

  double get _averageSpeedKmh =>
      _elapsedSeconds == 0 ? 0 : _totalDistanceKm * 3600 / _elapsedSeconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _stravaInitialization = _strava.initialize();
    _recordingBufferReady = _restoreRecordingBuffer();
    _accountLoadFuture = _restoreActiveAccount();
    final resortIndexFuture = _loadResortIndex();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startDeferredServices();
      unawaited(_finishStartup(resortIndexFuture));
    });
  }

  bool get _supportsRecordingBuffer =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _restoreRecordingBuffer() async {
    if (!_supportsRecordingBuffer) return;
    SkiRecordingStore? store;
    try {
      store = await SkiRecordingStore.open();
      final recordings = await store.load(_activeAccountKey);
      if (!mounted) {
        await store.close();
        return;
      }
      _recordingStore = store;
      final active = recordings.where(
        (recording) => recording.completedData == null,
      );
      if (active.isEmpty) return;
      final recording = active.single;
      final segments = splitHistoryTrack(recording.points);
      var distanceKm = 0.0;
      var downhillKm = 0.0;
      var verticalM = 0;
      var maxSpeed = 0.0;
      for (final segment in segments) {
        for (var i = 0; i < segment.length; i++) {
          final point = segment[i];
          maxSpeed = math.max(maxSpeed, point.speed ?? 0);
          if (i == 0) continue;
          final previous = segment[i - 1];
          final distance =
              const Distance().as(
                LengthUnit.Meter,
                previous.position,
                point.position,
              ) /
              1000;
          distanceKm += distance;
          final altitude = point.altitude;
          final previousAltitude = previous.altitude;
          if (altitude != null && previousAltitude != null) {
            final change = altitude - previousAltitude;
            if (change <= -3) {
              verticalM += (-change).round();
              downhillKm += distance;
            } else if (change < 3 && (point.speed ?? 0) > 2) {
              downhillKm += distance;
            }
          } else if ((point.speed ?? 0) > 2) {
            downhillKm += distance;
          }
        }
      }
      setState(() {
        _recordingBufferId = recording.id;
        _sessionStartedAt = recording.startedAt;
        _recordingRestoredSeconds = recording.elapsedSeconds;
        _elapsedSeconds = recording.elapsedSeconds;
        _totalDistanceKm = distanceKm;
        _downhillDistanceKm = downhillKm;
        _verticalDropM = verticalM;
        _maxSpeedKmh = maxSpeed;
        _currentTrackSegments
          ..clear()
          ..addAll(
            segments.map(
              (segment) => segment.map((point) => point.position).toList(),
            ),
          );
        _currentTrackPoints
          ..clear()
          ..addAll(recording.points.map((point) => point.position));
        _telemetryTrack.clear();
        for (final point in recording.points) {
          _telemetryTrack.add(point);
        }
        _trackRevision++;
        _sessionRecording.restorePaused(recording.startedAt, recording.points);
        _isRecording = true;
        _selectedTab = 1;
      });
      _publishLiveMapSnapshot();
      unawaited(_ensureLocationTracking());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Interrupted recording restored paused. Resume or finish it.',
          ),
        ),
      );
    } on Object catch (error, stack) {
      _recordingBufferError = error;
      debugPrint('Could not open recording storage: $error\n$stack');
      if (store != null) await store.close();
      _recordingStore = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Recording storage unavailable. Recording cannot start.',
            ),
          ),
        );
      }
    }
  }

  void _reportRecordingStorageError(Object error, StackTrace stack) {
    debugPrint('Could not save recording locally: $error\n$stack');
    _recordingStorageFailed = true;
    if (!mounted) return;
    if (_isRecording && !_isSessionPaused) {
      setState(() {
        _sessionRecording.pause();
        _sessionStopwatch.stop();
        _advanceSessionClock();
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Local recording storage failed. Recording is paused; retry before closing the app.',
        ),
      ),
    );
  }

  void _queueRecordingWrite(Future<void> Function(SkiRecordingStore) write) {
    final store = _recordingStore;
    final id = _recordingBufferId;
    if (store == null || id == null) return;
    _recordingWrites = _recordingWrites.then((_) => write(store)).catchError((
      Object error,
      StackTrace stack,
    ) {
      if (_recordingBufferId == id) _reportRecordingStorageError(error, stack);
    });
  }

  void _startDeferredServices() {
    unawaited(_refreshBattery());
    _batteryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_isAppInForeground) unawaited(_refreshBattery());
    });
    _batterySubscription = _battery.onBatteryStateChanged.listen(
      (_) => unawaited(_refreshBattery()),
      onError: (Object error) =>
          debugPrint('Battery state unavailable: $error'),
    );
    _authStateSubscription = FirebaseAuth.instance.authStateChanges().listen(
      (user) {
        final lastSaveAt = _lastCloudAccountSaveAt;
        final rightAfterSave =
            lastSaveAt != null &&
            DateTime.now().difference(lastSaveAt) <= const Duration(seconds: 5);
        debugPrint(
          'Firebase auth state changed: signedIn=${user != null}, '
          'matchesDashboardUser=${user?.uid == widget.user.uid}, '
          'duringCloudSave=${_activeCloudAccountSaves > 0}, '
          'rightAfterCloudSave=$rightAfterSave, '
          'explicitSignOut=$_explicitSignOutInProgress.',
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firebase auth state stream failed: $error\n$stackTrace');
      },
    );
    _homeWeatherTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (_isAppInForeground) _refreshHomeWeather();
    });
    _startCloudSubscriptions();
  }

  Future<void> _finishStartup(Future<void> resortIndexFuture) async {
    try {
      await resortIndexFuture;
      if (!mounted) return;
      final index = _resortIndex;
      if (index == null) {
        unawaited(_loadZoneGeoJson(_selectedZone));
      } else {
        _updateGpsResort(_hasRealGpsFix ? _currentPosition : null);
        final position = _hasRecentGpsFix ? _currentPosition : null;
        if (position != null) {
          final resort = index.nearest(position);
          _telemetrySelection.observeGps(resort);
          _syncTelemetryResort();
          if (resort != null && _isRecording && !_isSessionPaused) {
            _considerRecordingResort(resort);
          }
        }
        unawaited(_refreshMapLibreSources());
        _scheduleResortViewportUpdate();
      }

      await _accountLoadFuture;
      if (!mounted) return;
      _ensureSavedWeather();
      if (index != null) await _reconcileHistoryResorts();
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _explicitSignOutInProgress ||
            _accountDeletionInProgress) {
          return;
        }
        _startupSettled = true;
        unawaited(_persistCurrentAccount());
        unawaited(_finishStartupDialogs());
      });
      WidgetsBinding.instance.scheduleFrame();
    } on Object catch (error, stackTrace) {
      debugPrint('Could not complete dashboard startup: $error\n$stackTrace');
    }
  }

  Future<void> _finishStartupDialogs() async {
    await _checkRankUnlock();
    if (mounted && !_explicitSignOutInProgress && !_accountDeletionInProgress) {
      await _checkForUpdates();
    }
  }

  void _applySavedAccount(Map<String, dynamic> data) {
    final profile = data['profile'];
    if (profile is Map<String, dynamic>) {
      final username = profile['username'];
      _profileUsername = username is String && username.trim().isNotEmpty
          ? username
          : _usernameFromEmail();
      _profileAvatarIndex = _jsonInt(profile['avatarIndex']);
      _profilePhotoBytes = _decodePhotoBytes(profile['photoBytes']);
      try {
        _profileBirthDate = parseBirthDate(profile['birthDate']);
        final date = _profileBirthDate;
        if (date != null &&
            (date.year < 1900 || date.isAfter(DateTime.now()))) {
          throw const FormatException(
            'Birth date is outside the allowed range',
          );
        }
      } on FormatException catch (error) {
        _profileBirthDate = null;
        debugPrint('Could not read profile birth date: $error');
      }
      final favorites = profile['favoriteResortIds'];
      _favoriteResortIds.value = favorites is List
          ? favorites.whereType<String>().where((id) => id.isNotEmpty).toSet()
          : {};
      final homeWeatherId = profile['homeWeatherResortId'];
      _homeWeatherResortId = homeWeatherId is String && homeWeatherId.isNotEmpty
          ? homeWeatherId
          : null;
    } else {
      _profileUsername = _usernameFromEmail();
    }
    _sessions
      ..clear()
      ..addAll(_SessionDataService.decodeSessions(data['sessions']));
    _personalRecords = _PersonalRecords.fromJson(data['personalRecords']);
    final loadedTodayStats = _DailyStats.fromJson(data['todayStats']);
    _todayStats =
        loadedTodayStats != null &&
            loadedTodayStats.dateKey == _dateKey(DateTime.now())
        ? loadedTodayStats
        : _SessionDataService.calculateDailyStats(_sessions, DateTime.now());
    _refreshAccountAggregates();
  }

  Future<void> _restoreActiveAccount() async {
    final prefs = await _accountStorage.openPreferences();
    _backgroundLocationPermissionPrompted =
        prefs?.getBool(_backgroundLocationPromptPreferenceKey) ?? false;
    final sharingWasOptedIn =
        prefs?.getBool(_liveLocationOptInPreferenceKey) ?? false;
    if (sharingWasOptedIn &&
        _liveLocationChangeGeneration == 0 &&
        FirebaseAuth.instance.currentUser?.uid == widget.user.uid &&
        mounted) {
      setState(() {
        _shareLiveLocationEnabled = true;
        _liveLocationSyncError = false;
      });
      _startLiveLocationHeartbeat();
      unawaited(_ensureLocationTracking());
    }

    final accountData = await _accountStorage.loadAccount(
      accountKey: _activeAccountKey,
      preferences: prefs,
      loadFromCloud: () => _repository.loadAccount(widget.user.uid),
      onCloudError: (error) => _reportCloudError('load account', error),
    );

    await _recordingBufferReady;
    final bufferedRecordings =
        await _recordingStore?.load(_activeAccountKey) ??
        const <BufferedSkiRecording>[];
    if (!mounted) return;
    setState(() {
      final currentSessions = List<_SkiSession>.of(_sessions);
      if (accountData != null) {
        _applySavedAccount(accountData);
      } else {
        _profileUsername = _usernameFromEmail();
        _personalRecords = _PersonalRecords.empty;
        _refreshAccountAggregates();
      }
      // Capture the saved baseline before merging sessions finished during load.
      _loadedBestMaxSpeedKmh = accountData == null
          ? 0
          : _personalRecords.bestMaxSpeedKmh;
      for (final current in currentSessions) {
        if (!_sessions.any(
          (existing) =>
              existing.completedAt.isAtSameMomentAs(current.completedAt),
        )) {
          _sessions.add(current);
        }
      }
      for (final buffered in bufferedRecordings.where(
        (recording) => recording.completedData != null,
      )) {
        final session = _SkiSession.fromJson(buffered.completedData);
        if (session == null) {
          throw const FormatException('Invalid locally buffered ski session');
        }
        if (!_sessions.any(
          (existing) =>
              existing.completedAt.isAtSameMomentAs(session.completedAt),
        )) {
          _sessions.add(session);
        }
      }
      _sessions.sort((a, b) => b.completedAt.compareTo(a.completedAt));
      _refreshAccountAggregates();
      _accountLoaded = true;
      _friendMarkersNotifier.value = _createFriendMarkers();
    });
  }

  int get _qualifyingActivityCount => _sessions
      .where(
        (session) => isQualifyingActivity(
          durationSeconds: session.durationSeconds,
          distanceKm: session.totalDistanceKm ?? session.downhillDistanceKm,
        ),
      )
      .length;

  String get _rankPreferenceKey => 'last_seen_rank_tier_$_activeAccountKey';
  bool _rankCheckBusy = false;

  // Celebrates only tiers above the highest one already shown to this account.
  Future<void> _checkRankUnlock() async {
    if (_rankCheckBusy) return;
    final rank = KrvrRank.forCount(_qualifyingActivityCount);
    if (rank == KrvrRank.tier1) return;
    _rankCheckBusy = true;
    try {
      final prefs = await _accountStorage.openPreferences();
      if (prefs == null || !mounted) return;
      final seen = prefs.getInt(_rankPreferenceKey) ?? 1;
      if (rank.tier <= seen) return;
      await prefs.setInt(_rankPreferenceKey, rank.tier);
      if (!mounted) return;
      await showRankUnlockedDialog(context, rank);
    } on Object catch (error) {
      debugPrint('Rank unlock check failed: $error');
    } finally {
      _rankCheckBusy = false;
    }
  }

  void _refreshAccountAggregates() {
    if (_startupSettled) unawaited(_checkRankUnlock());
    final now = DateTime.now();
    _todayStats = _SessionDataService.calculateDailyStats(_sessions, now);
    _personalRecords = _SessionDataService.calculatePersonalRecords(
      _sessions,
      _personalRecords,
    );
  }

  Future<WeatherSnapshot> _fetchHomeWeather(_SkiZone zone) {
    final future = const WeatherService().fetch(
      zone.weatherPoint.latitude,
      zone.weatherPoint.longitude,
      elevationM: zone.weatherElevationM,
    );
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          debugPrint('Home weather unavailable: $error\n$stack');
        },
      ),
    );
    return future;
  }

  void _refreshHomeWeather() {
    final resort = _gpsResort;
    final savedResort = _savedWeatherResort;
    final lastRequested = _savedWeatherRequestedAt;
    final refreshSaved =
        savedResort != null &&
        (lastRequested == null ||
            DateTime.now().difference(lastRequested) >=
                const Duration(minutes: 5));
    if (!mounted || (resort == null && !refreshSaved)) return;
    setState(() {
      if (resort != null) {
        _homeWeatherFuture = _fetchHomeWeather(_zoneForResort(resort));
      }
      if (refreshSaved) _requestSavedWeather(savedResort);
    });
  }

  Resort? get _savedWeatherResort {
    final id = _homeWeatherResortId;
    return id == null ? null : _resortIndex?.byId(id);
  }

  void _requestSavedWeather(Resort resort) {
    final future = const WeatherService().fetch(
      resort.position.latitude,
      resort.position.longitude,
    );
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          debugPrint('Saved resort weather unavailable: $error\n$stack');
        },
      ),
    );
    _savedWeatherFuture = future;
    _savedWeatherRequestedAt = DateTime.now();
  }

  void _ensureSavedWeather() {
    final resort = _savedWeatherResort;
    if (!mounted || resort == null || _savedWeatherFuture != null) return;
    setState(() => _requestSavedWeather(resort));
  }

  static const _gpsResortRadiusMeters = 15000.0;

  // Closest indexed resort within 15 km of a real GPS fix, otherwise null.
  void _updateGpsResort(LatLng? point) {
    final resort = point == null
        ? null
        : _resortIndex?.nearest(
            point,
            maxDistanceMeters: _gpsResortRadiusMeters,
          );
    if (resort?.id == _gpsResort?.id || !mounted) return;
    setState(() {
      _gpsResort = resort;
      if (resort != null) {
        _homeWeatherFuture = _fetchHomeWeather(_zoneForResort(resort));
      }
    });
  }

  Future<String?> _friendPhotoThumbnail(Object? value) async {
    final bytes = _decodePhotoBytes(value);
    if (bytes == null) return null;
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 96,
      targetHeight: 96,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw StateError('Could not encode profile thumbnail.');
        }
        return base64Encode(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  ({int verticalMeters, int runs}) _currentSeasonSummary() {
    final now = DateTime.now();
    final seasonStart = DateTime(now.month >= 7 ? now.year : now.year - 1, 7);
    final sessions = _sessions.where(
      (session) =>
          !session.completedAt.isBefore(seasonStart) &&
          !session.completedAt.isAfter(now),
    );
    var verticalMeters = 0;
    var runs = 0;
    for (final session in sessions) {
      verticalMeters += session.verticalDropM;
      final analyzedRuns = session.activitySegments
          .where((segment) => segment.type == SkiActivityType.downhill)
          .length;
      runs += analyzedRuns > 0 ? analyzedRuns : session.runs ?? 0;
    }
    return (verticalMeters: verticalMeters, runs: runs);
  }

  void _startSessionFromHome() {
    if (_isRecording) {
      setState(() => _selectedTab = 1);
      _syncTelemetryResort();
      return;
    }
    unawaited(_toggleRecording());
  }

  Map<String, Object?> _accountDataToJson() => {
    'profile': {
      'username': _profileUsername,
      'avatarIndex': _profileAvatarIndex,
      'birthDate': _profileBirthDate == null
          ? null
          : formatBirthDate(_profileBirthDate!),
      'favoriteResortIds': _favoriteResortIds.value.toList(),
      'homeWeatherResortId': _homeWeatherResortId,
      'photoBytes': _profilePhotoBytes == null
          ? null
          : base64Encode(_profilePhotoBytes!),
    },
    'sessions': _sessions.map((session) => session.toJson()).toList(),
    'todayStats': _todayStats.toJson(),
    'personalRecords': _personalRecords.toJson(),
  };

  String _usernameFromEmail() {
    final email = widget.user.email?.trim() ?? '';
    final localPart = email.split('@').first.trim();
    return localPart.isEmpty ? 'AlpineSkier' : localPart;
  }

  void _reportCloudError(
    String operation,
    Object error, [
    StackTrace? stackTrace,
  ]) {
    final diagnostic = error is FirebaseException
        ? '${error.code}: ${error.message ?? error.toString()}'
        : error.toString();
    debugPrint(
      'Firebase $operation failed: $error'
      '${stackTrace == null ? '' : '\n$stackTrace'}',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Cloud $operation failed: $diagnostic')),
    );
  }

  void _reportStreamError(String operation, Object error) {
    if (error is FirebaseException) {
      _reportCloudError(operation, error);
    } else {
      debugPrint('Firebase $operation failed: $error');
    }
  }

  void _startCloudSubscriptions() {
    _locationWatchSubscription = _repository
        .watchLocationRequests(widget.user.uid)
        .listen(
          _updateIncomingWatches,
          onError: (Object error) {
            _reportStreamError('location watch update', error);
          },
        );
    _friendPresenceExpiryTimer = Timer.periodic(const Duration(seconds: 10), (
      _,
    ) {
      if (_isAppInForeground) _refreshAllFriendsFromCloud();
    });
    _friendLinksSubscription = _repository
        .watchFriendIds(widget.user.uid)
        .listen(
          _syncFriendSubscriptions,
          onError: (Object error) =>
              _reportStreamError('friend list update', error),
        );
    _watchIncomingFriendInvites();
  }

  void _watchIncomingFriendInvites({bool retry = false}) {
    final generation = ++_incomingFriendInviteGeneration;
    unawaited(_incomingFriendInvitesSubscription?.cancel());
    if (retry && mounted) {
      setState(() {
        _pendingFriendInvitesLoading = true;
        _pendingFriendInvitesError = null;
      });
    }

    _incomingFriendInvitesSubscription = _repository
        .watchIncomingFriendInvites(widget.user.uid)
        .listen(
          (invites) {
            if (!mounted || generation != _incomingFriendInviteGeneration) {
              return;
            }
            setState(() {
              _pendingFriendInvites
                ..clear()
                ..addAll(invites);
              _pendingFriendInvitesLoading = false;
              _pendingFriendInvitesError = null;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!mounted || generation != _incomingFriendInviteGeneration) {
              return;
            }
            debugPrint(
              'Incoming friend invite stream failed: $error\n$stackTrace',
            );
            setState(() {
              _pendingFriendInvitesLoading = false;
              _pendingFriendInvitesError = 'Pending invites could not be loaded. Check your connection and retry.';
            });
          },
        );
  }

  void _syncFriendSubscriptions(List<String> friendIds) {
    final nextIds = friendIds.where((uid) => uid != widget.user.uid).toSet();
    final removedIds = _friendIds.difference(nextIds);
    for (final uid in removedIds) {
      unawaited(_friendProfileSubscriptions.remove(uid)?.cancel());
      unawaited(_friendGrantSubscriptions.remove(uid)?.cancel());
      unawaited(_friendPresenceSubscriptions.remove(uid)?.cancel());
      unawaited(_friendPhotoSubscriptions.remove(uid)?.cancel());
      _friendProfiles.remove(uid);
      _friendPresences.remove(uid);
      _friendPhotoCache.remove(uid);
      _renderedFriendAvatars.remove(uid);
      _friendMarkerCache.remove(uid);
    }
    if (removedIds.isNotEmpty && mounted) {
      _friends.removeWhere((friend) => removedIds.contains(friend.uid));
      _restrictFriendMarkersDuringInteraction();
      _notifyFriendMapChanged();
      if (_selectedTab == 0 && _selectedHomeSection == _HomeSection.friends) {
        setState(() {});
      }
      if (removedIds.contains(_selectedFriendUid)) _clearSelectedFriend();
    }
    _friendIds
      ..clear()
      ..addAll(nextIds);
    _updateIncomingWatches(_incomingWatches);

    for (final uid in nextIds) {
      if (!_friendProfileSubscriptions.containsKey(uid)) {
        _friendProfileSubscriptions[uid] = _repository
            .watchPublicUser(uid)
            .listen(
              (profile) {
                _friendProfiles[uid] = profile;
                _refreshFriendFromCloud(uid);
              },
              onError: (Object error) {
                _reportStreamError('friend profile update', error);
              },
            );
        _friendGrantSubscriptions[uid] = _repository
            .watchFriendGrant(uid, widget.user.uid)
            .listen(
              (sharingEnabled) {
                if (!sharingEnabled) {
                  unawaited(_friendPresenceSubscriptions.remove(uid)?.cancel());
                  unawaited(_friendPhotoSubscriptions.remove(uid)?.cancel());
                  _friendPresences[uid] = null;
                  _setFriendPhoto(uid, null);
                  _refreshFriendFromCloud(uid);
                  return;
                }
                _friendPhotoSubscriptions.putIfAbsent(
                  uid,
                  () => _repository.watchFriendProfile(uid).listen(
                    (profile) {
                      _setFriendPhoto(uid, profile?['photoBytes']);
                      _refreshFriendFromCloud(uid);
                    },
                    onError: (Object error) =>
                        _reportStreamError('friend photo update', error),
                  ),
                );
                if (_friendPresenceSubscriptions.containsKey(uid)) return;
                _friendPresenceSubscriptions[uid] = _repository
                    .watchPresence(uid)
                    .listen(
                      (presence) {
                        _friendPresences[uid] = presence;
                        _refreshFriendFromCloud(uid);
                      },
                      onError: (Object error) {
                        _reportStreamError('friend location update', error);
                      },
                    );
              },
              onError: (Object error) {
                _reportStreamError('friend location sharing update', error);
              },
            );
      }
    }
    _refreshAllFriendsFromCloud();
  }

  void _setFriendPhoto(String uid, Object? value) {
    if (_friendPhotoCache.update(uid, value)) {
      _renderedFriendAvatars.remove(uid);
    }
  }

  bool _friendPinChanged(_Friend? before, _Friend? after) {
    if (before == null || after == null) return before != after;
    return before.username != after.username ||
        before.avatarIndex != after.avatarIndex ||
        !identical(before.photoBytes, after.photoBytes) ||
        before.isLive != after.isLive;
  }

  bool _friendMapChanged(_Friend? before, _Friend? after) =>
      _friendPinChanged(before, after) || before?.position != after?.position;

  void _notifyFriendMapChanged() {
    _friendMapRevision++;
    _friendMarkersNotifier.value = _createFriendMarkers();
    unawaited(_refreshMapLibreSources(includeMap: false));
  }

  void _refreshAllFriendsFromCloud() {
    if (!mounted || _friendIds.isEmpty) return;
    final old = {for (final friend in _friends) friend.uid: friend};
    var changed = false;
    var removed = false;
    for (final uid in _friendIds) {
      _updateFriendFromCloud(uid);
      final friend = _liveFriendWithUid(uid);
      if (_friendMapChanged(old[uid], friend)) changed = true;
      if (old[uid] != null && friend == null) removed = true;
    }
    if (changed) {
      if (removed) _restrictFriendMarkersDuringInteraction();
      _notifyFriendMapChanged();
      if (_selectedTab == 0 && _selectedHomeSection == _HomeSection.friends) {
        setState(() {});
      }
    }
    final selected = _selectedFriendUid;
    if (selected != null) {
      final friend = _liveFriendWithUid(selected);
      if (_friendMapChanged(old[selected], friend) ||
          old[selected]?.lastSeenAt != friend?.lastSeenAt) {
        _selectedFriendNotifier.value = friend;
      }
      if (_friendPinChanged(old[selected], friend)) {
        _selectedFriendPinNotifier.value = friend;
      }
      if (old[selected]?.position != friend?.position) {
        _queueSelectedFriendProjection();
      }
    }
    _updateSelectedFriendCamera();
  }

  void _refreshFriendFromCloud(String uid) {
    if (!mounted) return;
    final before = _liveFriendWithUid(uid);
    _updateFriendFromCloud(uid);
    final friend = _liveFriendWithUid(uid);
    if (before != null && friend == null) {
      _restrictFriendMarkersDuringInteraction();
    }
    if (_selectedTab == 0 && _selectedHomeSection == _HomeSection.friends) {
      setState(() {});
    }
    if (_friendMapChanged(before, friend)) _notifyFriendMapChanged();
    if (_selectedFriendUid == uid) {
      if (_friendMapChanged(before, friend) ||
          before?.lastSeenAt != friend?.lastSeenAt) {
        _selectedFriendNotifier.value = friend;
      }
      if (_friendPinChanged(before, friend)) {
        _selectedFriendPinNotifier.value = friend;
      }
      if (before?.position != friend?.position) {
        _queueSelectedFriendProjection();
      }
      _updateSelectedFriendCamera();
    }
  }

  void _updateSelectedFriendCamera() {
    final uid = _selectedFriendUid;
    if (uid == null) return;
    final friend = _liveFriendWithUid(uid);
    if (friend == null) {
      _clearSelectedFriend();
      return;
    }
    if (!_isAppInForeground) return;
    if (_friendCameraFollow.update(
      friend.uid,
      friend.position,
      friend.lastSeenAt,
    )) {
      _followSelectedFriend(
        friend,
        cameraTarget: _friendCameraFollow.cameraTarget,
      );
    }
  }

  void _updateFriendFromCloud(String uid) {
    final publicData = _friendProfiles[uid];
    final presence = _friendPresences[uid];
    final latitude = presence?['latitude'];
    final longitude = presence?['longitude'];
    final updatedAtMillis = presence?['updatedAtMillis'];
    final lastSeenAt = updatedAtMillis is int
        ? DateTime.fromMillisecondsSinceEpoch(updatedAtMillis)
        : null;
    final ageMilliseconds = lastSeenAt == null
        ? null
        : DateTime.now().difference(lastSeenAt).inMilliseconds;
    final isRecent =
        ageMilliseconds != null &&
        ageMilliseconds <= _friendPresenceRetentionDuration.inMilliseconds &&
        ageMilliseconds >= -_friendPresenceFreshDuration.inMilliseconds;
    final sharingValue = presence?['isSharingLive'];
    final isSharing = sharingValue is bool ? sharingValue : presence != null;
    final position = isRecent && isSharing
        ? _decodeLatLng({'latitude': latitude, 'longitude': longitude})
        : null;
    final rawUsername = publicData?['username'];
    final username = rawUsername is String && rawUsername.trim().isNotEmpty
        ? rawUsername.trim()
        : uid;

    final previousIndex = _friends.indexWhere((friend) => friend.uid == uid);
    if (position != null && lastSeenAt != null && ageMilliseconds != null) {
      final stats = publicData?['todayStats'];
      final statsMap = stats is Map<String, dynamic> ? stats : null;
      final friend = _Friend(
        uid: uid,
        username: username,
        avatarIndex: _jsonInt(publicData?['avatarIndex']),
        photoBytes: _friendPhotoCache.bytes(uid),
        photoVersion: _friendPhotoCache.version(uid),
        position: position,
        lastSeenAt: lastSeenAt,
        isLive:
            math.max(0, ageMilliseconds) <=
            _friendPresenceFreshDuration.inMilliseconds,
        speedKmh: _jsonDouble(presence?['speedKmh']),
        piste: '',
        altitudeM: _jsonInt(presence?['altitudeM']),
        downhillDistanceKm: _jsonDouble(statsMap?['downhillDistanceKm']),
        verticalDropM: _jsonInt(statsMap?['verticalDropM']),
        maxSpeedKmh: _jsonDouble(statsMap?['maxSpeedKmh']),
      );
      if (previousIndex < 0) {
        _friends.add(friend);
      } else {
        _friends[previousIndex] = friend;
      }
    } else if (previousIndex >= 0) {
      _friends.removeAt(previousIndex);
      _friendMarkerCache.remove(uid);
    }
  }

  Future<void> _persistCurrentAccount() async {
    if (_accountDeletionInProgress) return;
    if (!_accountLoaded) {
      await _accountLoadFuture;
      if (!mounted || _accountDeletionInProgress) return;
    }
    await _accountStorage.saveAccount(
      accountKey: _activeAccountKey,
      accountData: _accountDataToJson,
      saveToCloud: _saveAccountToCloud,
      onError: (error, stackTrace) {
        _setCloudSyncStatus(_CloudSyncStatus.issue);
        _reportCloudError('save account', error, stackTrace);
      },
    );
  }

  Future<void> _saveAccountToCloud(Map<String, Object?> accountData) async {
    _activeCloudAccountSaves++;
    _setCloudSyncStatus(_CloudSyncStatus.syncing);
    debugPrint(
      'Cloud account save starting: signedIn='
      '${FirebaseAuth.instance.currentUser != null}, '
      'matchesDashboardUser='
      '${FirebaseAuth.instance.currentUser?.uid == widget.user.uid}.',
    );
    try {
      final profile = accountData['profile'];
      final friendPhoto = await _friendPhotoThumbnail(
        profile is Map ? profile['photoBytes'] : null,
      );
      final savedUid = await _repository.saveAccount(
        accountData,
        expectedUid: widget.user.uid,
        friendPhoto: friendPhoto,
      );
      _setCloudSyncStatus(_CloudSyncStatus.synced);
      debugPrint(
        'Cloud account save completed: savedUidMatchesDashboardUser='
        '${savedUid == widget.user.uid}, '
        'authUidUnchanged='
        '${FirebaseAuth.instance.currentUser?.uid == savedUid}.',
      );
    } on Object catch (error, stackTrace) {
      _setCloudSyncStatus(_CloudSyncStatus.issue);
      _reportCloudError('save account', error, stackTrace);
    } finally {
      _activeCloudAccountSaves--;
      _lastCloudAccountSaveAt = DateTime.now();
    }
  }

  void _setCloudSyncStatus(_CloudSyncStatus status) {
    if (mounted) _cloudSyncStatusNotifier.value = status;
  }

  bool get _shouldTrackLocation =>
      _isRecording ||
      (_isAppInForeground &&
          (_selectedTab == 1 ||
              _selectedTab == 2 ||
              (_selectedTab == 0 &&
                  _selectedHomeSection == _HomeSection.friends)));

  bool get _hasRecentGpsFix {
    final timestamp = _lastAcceptedGpsTimestamp;
    if (!_hasRealGpsFix || timestamp == null) return false;
    final ageMilliseconds = DateTime.now().difference(timestamp).inMilliseconds;
    return ageMilliseconds <= _friendPresenceFreshDuration.inMilliseconds &&
        ageMilliseconds >= -_friendPresenceFreshDuration.inMilliseconds;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppInForeground = state == AppLifecycleState.resumed;
    if (_isAppInForeground) {
      _mapInteractionGate.end('background');
      _publishLiveMapSnapshot();
      if (_isRecording && !_isSessionPaused) setState(_advanceSessionClock);
      _refreshAllFriendsFromCloud();
      if (_visibleResortsDirty && _selectedTab == 2) {
        _applyVisibleResortDatasets();
      }
      if (_selectedTab == 2 && _mapLibreStyleReady) {
        _startMapLibreLiveUpdates();
        unawaited(_refreshMapLibreSources());
        _scheduleResortViewportUpdate();
      }
      final selected = _selectedFriendUid;
      final friend = selected == null ? null : _liveFriendWithUid(selected);
      if (_selectedTab == 2 && friend != null) {
        _followSelectedFriend(friend);
        _queueSelectedFriendProjection();
      }
    } else {
      _mapLibreLiveUpdateTimer?.cancel();
      _friendCameraQueue.cancel();
      _fallbackFollowAnimation?.stop();
      if (!_mapInteractionGate.isActive('background')) {
        _mapInteractionGate.reset();
        _mapInteractionGate.begin('background');
        if (_selectedTab != 2) _mapInteractionGate.begin('tab-hidden');
      }
      _mapViewportDeferred = false;
      _mapRefreshDeferred = false;
      _mapRefreshDeferredMap = false;
      _deferredFriendTarget = null;
      _friendProjectionTimer?.cancel();
      _friendProjectionTimer = null;
      _resortViewportTimer?.cancel();
      _resortViewportGeneration++;
    }
    if (_isAppInForeground) unawaited(_strava.processQueue());
    if (!_isAppInForeground) _stopWatchingFriend();
    if (_isAppInForeground && _selectedTab == 2 && _selectedFriendUid != null) {
      _requestFriendWatch(_selectedFriendUid!);
    }
    if (_isAppInForeground && _shareLiveLocationEnabled) {
      unawaited(_refreshSharedLocation());
    }
    if (!_isAppInForeground) _cancelMapEntryCentering();
    if (_isAppInForeground) unawaited(_refreshBattery());
    if (_isAppInForeground && _startupSettled) {
      unawaited(_checkForUpdates());
    }
    if (_isAppInForeground) _refreshHomeWeather();
    if (_isAppInForeground && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_refreshBackgroundLocationPermission());
    }
    if (_shouldTrackLocation) {
      unawaited(_ensureLocationTracking());
    } else {
      _stopLocationTracking();
    }
  }

  List<Marker> _createFriendMarkers() {
    final markers = <Marker>[];
    for (final friend in _friends) {
      final selected = friend.uid == _selectedFriendUid;
      final cached = _friendMarkerCache[friend.uid];
      if (cached != null &&
          cached.$2 == selected &&
          !_friendMapChanged(cached.$1, friend)) {
        markers.add(cached.$3);
        continue;
      }
      final marker = Marker(
        key: ValueKey(friend.uid),
        point: friend.position,
        width: liveFriendPinExtent,
        height: liveFriendPinExtent,
        alignment: Alignment.topCenter,
        rotate: true,
        child: LiveFriendMapPin(
          username: friend.username,
          avatar: _AlpineAvatar(
            username: friend.username,
            avatarIndex: friend.avatarIndex,
            photoBytes: friend.photoBytes,
            size: 38,
          ),
          isLive: friend.isLive,
          selected: selected,
          onTap: () => _showFriendDetailsByUid(friend.uid),
        ),
      );
      _friendMarkerCache[friend.uid] = (friend, selected, marker);
      markers.add(marker);
    }
    return markers;
  }

  List<FriendLeaderboardEntry> _buildDailyLeaderboard() =>
      buildFriendLeaderboard(
        friendIds: _friendIds,
        profiles: _friendProfiles,
        photos: {
          for (final uid in _friendIds) uid: _friendPhotoCache.bytes(uid),
        },
        today: _dateKey(DateTime.now()),
      );

  SkiMapCategory? _segmentCategory(
    _MapFeature feature,
    int index, {
    List<_MapFeature>? features,
  }) => skiMapCategory(
    isLift: feature.isLift,
    difficulty: resolveAdjacentSegmentDifficulty(
      features ?? _mapFeatures,
      index < feature.segmentDifficulties.length
          ? feature.segmentDifficulties[index]
          : feature.difficulty,
      feature.segments[index].first,
      feature.segments[index].last,
    ),
  );

  ({List<Polyline> glow, List<Polyline<_MapFeature>> lines})
  _skiCategoryPolylines(List<_MapFeature> features, SkiMapCategory? selected) {
    final glow = <Polyline>[];
    final lines = <Polyline<_MapFeature>>[];
    for (final feature in features) {
      for (var index = 0; index < feature.segments.length; index++) {
        final resolvedDifficulty = resolveAdjacentSegmentDifficulty(
          features,
          index < feature.segmentDifficulties.length
              ? feature.segmentDifficulties[index]
              : feature.difficulty,
          feature.segments[index].first,
          feature.segments[index].last,
        );
        final color = feature.isLift
            ? _champagne
            : _colorForDifficulty(resolvedDifficulty);
        final opacity = skiMapCategoryOpacity(
          _segmentCategory(feature, index),
          selected,
        );
        final width = feature.isLift ? 2.5 : 3.6;
        glow.add(
          Polyline(
            points: feature.segments[index],
            color: color.withValues(alpha: 0.22 * opacity),
            strokeWidth: width + 4,
          ),
        );
        lines.add(
          Polyline<_MapFeature>(
            points: feature.segments[index],
            color: color.withValues(alpha: opacity),
            strokeWidth: width,
            borderStrokeWidth: 0.8,
            borderColor: (color == skiMapHardColor ? _ivory : _obsidian)
                .withValues(alpha: opacity),
            pattern: feature.isLift
                ? StrokePattern.dashed(segments: const [6, 5])
                : const StrokePattern.solid(),
            hitValue: feature,
          ),
        );
      }
    }
    return (glow: glow, lines: lines);
  }

  List<Polyline<_MapFeature>> _selectedFeaturePolylines(
    _MapFeature feature,
    SkiMapCategory? selected,
  ) => [
    for (var index = 0; index < feature.segments.length; index++)
      Polyline<_MapFeature>(
        points: feature.segments[index],
        color: _champagne.withValues(
          alpha: skiMapCategoryOpacity(
            _segmentCategory(feature, index),
            selected,
          ),
        ),
        strokeWidth: feature.isLift ? 6 : 7,
        borderStrokeWidth: 2,
        borderColor: _obsidian.withValues(
          alpha: skiMapCategoryOpacity(
            _segmentCategory(feature, index),
            selected,
          ),
        ),
      ),
  ];

  Future<void> _loadZoneGeoJson(_SkiZone zone) async {
    try {
      final asset = zone.geoJsonAsset;
      if (asset == null) {
        if (!mounted) return;
        setState(() {
          _pisteCount = 0;
          _liftCount = 0;
          _setMapFeatures([]);
          _mapGlowPolylines = [];
          _mapPolylines = [];
          _resetMapFeatureSelection();
          _osmStatus = '${zone.name} · GPS test zone';
        });
        unawaited(_refreshMapLibreSources());
        return;
      }
      final raw = await rootBundle.loadString(asset);
      final parsed = await parseSkiMapGeoJsonInIsolate(
        raw,
        silvrettaOnly: zone.id == 'ischgl',
      );
      final mapFeatures = parsed.features;
      final polylines = _skiCategoryPolylines(
        mapFeatures,
        _selectedSkiCategory.value,
      );

      if (!mounted || zone.id != _selectedZone.id) return;
      setState(() {
        _pisteCount = parsed.pisteCount;
        _liftCount = parsed.liftCount;
        _setMapFeatures(mapFeatures);
        _mapGlowPolylines = polylines.glow;
        _mapPolylines = polylines.lines;
        _resetMapFeatureSelection();
        final hasSamnaunFeatures = mapFeatures.any(
          (feature) => feature.sector.contains('Samnaun'),
        );
        _osmStatus =
            '${zone.id == 'ischgl' && hasSamnaunFeatures ? 'Ischgl + Samnaun' : zone.name} map loaded: '
            '${parsed.pisteCount} piste routes · ${parsed.liftCount} lifts';
      });
      unawaited(_refreshMapLibreSources());
    } catch (e) {
      if (!mounted || zone.id != _selectedZone.id) return;
      setState(() {
        _pisteCount = 0;
        _liftCount = 0;
        _setMapFeatures([]);
        _mapGlowPolylines = [];
        _mapPolylines = [];
        _resetMapFeatureSelection();
        _osmStatus = 'GeoJSON check: $e';
      });
      unawaited(_refreshMapLibreSources());
    }
  }

  static const _ischglResortId = '7c2f2690d339d9df6f820e7c6e596a9b0ba3dce5';
  static const _sinaiaResortId = '249b71bbd0b0e12a38288b69152091243ea65f00';

  _SkiZone _zoneForResort(Resort resort) {
    if (resort.id == _ischglResortId) return _skiZones[0];
    if (resort.id == _sinaiaResortId) return _skiZones[1];
    return _SkiZone(
      id: resort.id,
      name: resort.name,
      region: resort.country,
      description: 'Ski resort',
      center: resort.position,
      zoom: 13,
      weatherPoint: resort.position,
      weatherElevationM: null,
      weatherLocation: resort.country,
    );
  }

  Future<void> _loadResortIndex() async {
    try {
      final index = await ResortIndex.load();
      if (!mounted) return;
      setState(() {
        _resortIndex = index;
        _resortIndexError = null;
        _resortsSourceDirty = true;
      });
    } on Object catch (error, stackTrace) {
      debugPrint('Resort index unavailable: $error\n$stackTrace');
      if (mounted) {
        setState(() => _resortIndexError = 'Resort index unavailable');
      }
    }
  }

  Future<void> _reconcileHistoryResorts() async {
    try {
      await _accountLoadFuture;
      if (!mounted) return;
      var changed = false;
      for (var i = 0; i < _sessions.length; i++) {
        final original = _sessions[i];
        final matched = _matchSessionResort(original);
        if (matched.resortId != original.resortId ||
            matched.zoneName != original.zoneName) {
          _sessions[i] = matched;
          changed = true;
        }
      }
      if (changed) {
        setState(() {});
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Could not update history resorts: $error\n$stackTrace');
    }
  }

  Future<SkiMapDataset> _loadResortDataset(Resort resort) {
    final cached = _resortDatasets[resort.id];
    if (cached != null) {
      _resortData.refreshIfExpired(resort);
      return Future.value(cached);
    }
    return _resortDatasetLoads.putIfAbsent(resort.id, () async {
      try {
        final asset = resort.id == _ischglResortId
            ? _skiZones[0].geoJsonAsset
            : resort.id == _sinaiaResortId
            ? _skiZones[1].geoJsonAsset
            : null;
        late SkiMapDataset parsed;
        if (asset == null) {
          parsed = await _resortData.load(resort);
        } else {
          try {
            parsed = await parseSkiMapGeoJsonInIsolate(
              await rootBundle.loadString(asset),
              silvrettaOnly: resort.id == _ischglResortId,
            );
          } on Object catch (error, stackTrace) {
            debugPrint(
              'Bundled ${resort.name} data unavailable: $error\n$stackTrace',
            );
            parsed = await _resortData.load(resort);
          }
        }
        final dataset = _qualifyResortDataset(resort, parsed);
        _resortDatasets[resort.id] = dataset;
        if (_visibleResortIds.contains(resort.id)) {
          _visibleResortsDirty = true;
        }
        return dataset;
      } finally {
        _resortDatasetLoads.remove(resort.id);
      }
    });
  }

  SkiMapDataset _qualifyResortDataset(Resort resort, SkiMapDataset parsed) =>
      SkiMapDataset(
        pisteCount: parsed.pisteCount,
        liftCount: parsed.liftCount,
        pisteFragmentCount: parsed.pisteFragmentCount,
        liftFragmentCount: parsed.liftFragmentCount,
        features: [
          for (final feature in parsed.features)
            SkiMapFeature(
              id: '${resort.id}:${feature.id}',
              name: feature.name,
              ref: feature.ref,
              pisteRef: feature.pisteRef,
              pisteType: feature.pisteType,
              difficulty: feature.difficulty,
              segmentDifficulties: feature.segmentDifficulties,
              aerialway: feature.aerialway,
              status: feature.status,
              isLift: feature.isLift,
              sector: feature.sector,
              segments: feature.segments,
            ),
        ],
      );

  void _handleRefreshedResort(Resort resort, SkiMapDataset parsed) {
    unawaited(_applyRefreshedResort(resort, parsed));
  }

  Future<void> _applyRefreshedResort(
    Resort resort,
    SkiMapDataset parsed,
  ) async {
    final pending = _resortDatasetLoads[resort.id];
    if (pending != null) {
      try {
        await pending;
      } on Object catch (error, stackTrace) {
        debugPrint('Initial resort load failed: $error\n$stackTrace');
      }
    }
    if (!mounted) return;
    final visible = _visibleResortIds.contains(resort.id);
    final telemetry = _telemetryResortId == resort.id;
    final dataset = _qualifyResortDataset(resort, parsed);
    _resortDatasets[resort.id] = dataset;
    if (telemetry) {
      if (_isAppInForeground) {
        setState(() => _telemetryFeatures = dataset.features);
      } else {
        _telemetryFeatures = dataset.features;
      }
    }
    if (visible) {
      _visibleResortsDirty = true;
      if (_isAppInForeground && _selectedTab == 2) {
        _applyVisibleResortDatasets();
      }
    }
  }

  Future<void> _loadTelemetryResort(Resort resort) async {
    final generation = ++_telemetryLoadGeneration;
    _telemetryResortId = resort.id;
    if (mounted) setState(_clearTelemetryPistes);
    try {
      final dataset = await _loadResortDataset(resort);
      if (!mounted || generation != _telemetryLoadGeneration) return;
      setState(() {
        _telemetryFeatures = dataset.features;
        _telemetryRetryAfter = null;
      });
    } on Object catch (error, stackTrace) {
      debugPrint('Could not load ${resort.name}: $error\n$stackTrace');
      if (!mounted || generation != _telemetryLoadGeneration) return;
      setState(() {
        _clearTelemetryPistes();
        _telemetryMapError = 'Piste data unavailable for ${resort.name}';
        _telemetryRetryAfter = DateTime.now().add(const Duration(seconds: 30));
        _osmStatus = 'Could not load ${resort.name} map data';
      });
    }
  }

  void _syncTelemetryResort({bool retryNow = false}) {
    if (_selectedTab != 1) return;
    final resort = _telemetrySelection.active;
    if (resort == null) {
      if (_telemetryResortId != null || _telemetryMapError != null) {
        _telemetryLoadGeneration++;
        _telemetryResortId = null;
        _telemetryRetryAfter = null;
        setState(_clearTelemetryPistes);
      }
      return;
    }
    if (_telemetryResortId != resort.id ||
        (_telemetryMapError != null &&
            (retryNow ||
                (_telemetryRetryAfter != null &&
                    DateTime.now().isAfter(_telemetryRetryAfter!))))) {
      unawaited(_loadTelemetryResort(resort));
    }
  }

  void _clearTelemetryPistes() {
    _telemetryFeatures = [];
    _telemetryMapError = null;
  }

  void _considerRecordingResort(Resort resort) {
    if (!_isRecording || _recordingResort != null) return;
    _recordingResort = resort;
    _recordingZone = _zoneForResort(resort);
    final generation = ++_recordingWeatherGeneration;
    unawaited(_fetchRecordingWeather(_recordingZone!, generation));
  }

  void _scheduleResortViewportUpdate() {
    _resortViewportTimer?.cancel();
    if (!_isAppInForeground || _selectedTab != 2) return;
    if (_mapInteractionGate.busy) {
      _mapViewportDeferred = true;
      return;
    }
    _resortViewportTimer = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_updateResortViewport()),
    );
  }

  Future<void> _updateResortViewport() async {
    final index = _resortIndex;
    if (!mounted || !_isAppInForeground || index == null || _selectedTab != 2) {
      return;
    }
    if (_mapInteractionGate.busy) {
      _mapViewportDeferred = true;
      return;
    }
    if (_pendingManualResortMove) {
      _pendingManualResortMove = false;
      _mapResortSelection.moveManually(index, _mapViewCenter);
    } else if (_hasRecentGpsFix && _currentPosition != null) {
      _mapResortSelection.observeGps(index, _currentPosition!);
    }
    final activeResort = _mapResortSelection.active;
    if (activeResort != null &&
        _resortViewportBounds == null &&
        _visibleResortIds.length == 1 &&
        _visibleResortIds.contains(activeResort.id) &&
        _resortDatasets.containsKey(activeResort.id)) {
      _resortData.refreshIfExpired(activeResort);
      if (_visibleResortsDirty) _applyVisibleResortDatasets();
      return;
    }
    final generation = ++_resortViewportGeneration;
    final zoom = _mapViewZoom ?? _selectedZone.zoom;
    if (!_useMapLibre || _mapLibreFailed) {
      _updateFallbackResortMarkers(index, zoom);
    }
    if (zoom < resortDetailMinZoom && activeResort == null) {
      _visibleResortIds = {};
      _applyVisibleResortDatasets();
      return;
    }
    double south;
    double north;
    double west;
    double east;
    try {
      final controller = _mapLibreController;
      if (_useMapLibre && !_mapLibreFailed) {
        if (controller == null || !_mapLibreStyleReady) return;
        final camera = await controller.map.getCameraState();
        final bounds = await controller.map.coordinateBoundsForCamera(
          mapbox.CameraOptions(
            center: camera.center,
            zoom: camera.zoom,
            bearing: camera.bearing,
            pitch: camera.pitch,
            padding: camera.padding,
          ),
        );
        south = bounds.southwest.coordinates.lat.toDouble();
        north = bounds.northeast.coordinates.lat.toDouble();
        west = bounds.southwest.coordinates.lng.toDouble();
        east = bounds.northeast.coordinates.lng.toDouble();
      } else {
        final bounds = _mapController.camera.visibleBounds;
        south = bounds.south;
        north = bounds.north;
        west = bounds.west;
        east = bounds.east;
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Could not read map viewport: $error\n$stackTrace');
      return;
    }
    if (!mounted || generation != _resortViewportGeneration) return;
    _resortViewportBounds = activeResort == null
        ? BufferedMapBounds(south: south, north: north, west: west, east: east)
        : null;
    final visible = activeResort == null
        ? index.forViewport(
            zoom: zoom,
            center: _mapViewCenter,
            south: south,
            north: north,
            west: west,
            east: east,
          )
        : [activeResort];
    _visibleResortIds = visible.map((resort) => resort.id).toSet();
    _applyVisibleResortDatasets();
    var next = 0;
    Future<void> worker() async {
      while (next < visible.length &&
          mounted &&
          generation == _resortViewportGeneration) {
        final resort = visible[next++];
        try {
          await _loadResortDataset(resort);
          if (mounted && generation == _resortViewportGeneration) {
            _applyVisibleResortDatasets();
          }
        } on Object catch (error, stackTrace) {
          debugPrint('Could not load ${resort.name}: $error\n$stackTrace');
          if (mounted && generation == _resortViewportGeneration) {
            setState(
              () => _osmStatus = 'Some resort map data could not be loaded',
            );
          }
        }
      }
    }

    await Future.wait(
      List.generate(math.min(4, visible.length), (_) => worker()),
    );
  }

  void _updateFallbackResortMarkers(ResortIndex index, double zoom) {
    if (zoom >= resortDetailMinZoom) {
      if (_fallbackResortMarkers.isNotEmpty) {
        setState(() => _fallbackResortMarkers = []);
      }
      return;
    }
    final bounds = _mapController.camera.visibleBounds;
    final groups = <String, List<Resort>>{};
    final scale = 256 * math.pow(2, zoom);
    for (final resort in index.resorts) {
      final point = resort.position;
      if (!bounds.contains(point)) continue;
      final lat = point.latitude.clamp(-85.0, 85.0) * math.pi / 180;
      final x = (point.longitude + 180) / 360 * scale;
      final y =
          (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) /
          2 *
          scale;
      final key = '${(x / 60).floor()}:${(y / 60).floor()}';
      groups.putIfAbsent(key, () => []).add(resort);
    }
    setState(() {
      _fallbackResortMarkers = [
        for (final group in groups.values)
          Marker(
            point: group.first.position,
            width: 44,
            height: 44,
            child: GestureDetector(
              onTap: () {
                if (group.length == 1) {
                  _selectIndexedResort(group.first);
                } else {
                  _mapController.move(
                    group.first.position,
                    math.min(zoom + 2, 13),
                  );
                }
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _champagne,
                  shape: BoxShape.circle,
                  border: Border.all(color: _ivory, width: 2),
                ),
                child: Center(
                  child: group.length == 1
                      ? const Icon(Icons.terrain, color: _obsidian, size: 20)
                      : Text(
                          '${group.length}',
                          style: const TextStyle(
                            color: _obsidian,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
      ];
    });
  }

  void _applyVisibleResortDatasets() {
    _visibleResortsDirty = false;
    final datasets = _visibleResortIds
        .map((id) => _resortDatasets[id])
        .whereType<SkiMapDataset>();
    final bounds = _resortViewportBounds;
    final features = datasets
        .expand((dataset) => dataset.features)
        .where((feature) => bounds == null || bounds.intersects(feature))
        .toList();
    final polylines = _skiCategoryPolylines(
      features,
      _selectedSkiCategory.value,
    );
    setState(() {
      _setMapFeatures(features);
      _pisteCount = features.where((feature) => !feature.isLift).length;
      _liftCount = features.where((feature) => feature.isLift).length;
      _mapGlowPolylines = polylines.glow;
      _mapPolylines = polylines.lines;
      _resetMapFeatureSelection();
      _osmStatus = '$_pisteCount piste routes · $_liftCount lifts';
    });
    unawaited(_refreshMapLibreSources());
  }

  void _setMapFeatures(List<_MapFeature> features) {
    if (_mapFeatures.length != features.length ||
        Iterable<int>.generate(features.length)
            .any((index) => !identical(_mapFeatures[index], features[index]))) {
      _slopesDataRevision++;
    }
    _mapFeatures = features;
  }

  (String, String?, int) get _slopesResortKey {
    final ids = _visibleResortIds.toList()..sort();
    // Category emphasis changes layer paint, not the all-categories source.
    return (
      _resortViewportBounds == null ? 'resort:${ids.join(",")}' : 'viewport',
      'all-categories',
      _slopesDataRevision,
    );
  }

  void _selectIndexedResort(Resort resort) {
    _clearSelectedMapFeature();
    final zone = _zoneForResort(resort);
    final index = _resortIndex;
    if (index != null) _mapResortSelection.select(index, resort);
    setState(() {
      _selectedZone = zone;
      _selectedIndexedResort = resort;
      _weatherSelectedResort = resort;
      _homeWeatherFuture = _fetchHomeWeather(zone);
      _mapViewCenter = resort.position;
      _mapViewZoom = 13;
      if (_useMapLibre && !_mapLibreFailed) {
        _mapViewTilt = 60;
        if (_mapLibreController == null ||
            !_mapLibreStyleReady ||
            _mapboxTerrainUpdating) {
          _is3DEnabled = true;
        }
        if (_mapLibreController == null) _mapboxViewportGeneration = null;
      }
    });
    _telemetrySelection.select(resort);
    _syncTelemetryResort(retryNow: true);
    if (_useMapLibre && !_mapLibreFailed) {
      if (!_is3DEnabled && !_mapboxTerrainUpdating) {
        unawaited(_setMapPerspective(true, logStatus: false));
      }
      _moveMapLibreCamera(resort.position, 13, tilt: 60);
    } else if (_selectedTab == 2) {
      _mapController.move(resort.position, 13);
    }
    _scheduleResortViewportUpdate();
  }

  void _toggleFavoriteResort(String id) {
    final favorites = Set<String>.of(_favoriteResortIds.value);
    if (!favorites.add(id)) favorites.remove(id);
    _favoriteResortIds.value = favorites;
    unawaited(_persistCurrentAccount());
  }

  void _openFavoriteWeather(Resort resort) {
    _selectIndexedResort(resort);
    setState(() => _selectedHomeSection = _HomeSection.weather);
    _selectMainTab(0);
  }

  void _removeSavedWeather() {
    setState(() {
      _homeWeatherResortId = null;
      _savedWeatherFuture = null;
      _savedWeatherRequestedAt = null;
    });
    unawaited(_persistCurrentAccount());
  }

  void _toggleSavedWeather(Resort resort, Future<WeatherSnapshot> weather) {
    if (!_accountLoaded || _accountDeletionInProgress || _accountDeletionBusy) {
      return;
    }
    if (_homeWeatherResortId == resort.id) {
      _removeSavedWeather();
      return;
    }
    setState(() {
      _homeWeatherResortId = resort.id;
      _savedWeatherFuture = weather;
      _savedWeatherRequestedAt = DateTime.now();
    });
    unawaited(_persistCurrentAccount());
  }

  void _openSavedWeather(Resort resort) {
    setState(() {
      _weatherSelectedResort = resort;
      _selectedHomeSection = _HomeSection.weather;
    });
    _selectMainTab(0);
  }

  String get _mapLibreStyleString => MapConfig.monochromeStyleUrl;

  void _handleMapLibreCameraMove(mapbox.CameraState position) {
    _mapInteractionGate.moved();
    _mapViewCenter = LatLng(
      position.center.coordinates.lat.toDouble(),
      position.center.coordinates.lng.toDouble(),
    );
    _mapViewZoom = position.zoom;
    _mapViewBearing = position.bearing;
    _mapViewTilt = position.pitch;
    _queueSelectedFriendProjection();
  }

  void _handleMapLibreCameraIdle() {
    if (!_mapLibreStyleReady) return;
    _scheduleResortViewportUpdate();
  }

  Future<void> _toggleMapPerspective() async {
    if (_mapLibreFailed || !_useMapLibre) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('3D view requires the Mapbox map.')),
      );
      return;
    }
    await _setMapPerspective(!_is3DEnabled, logStatus: true);
  }

  Future<void> _setMapPerspective(
    bool enabled, {
    required bool logStatus,
  }) async {
    final controller = _mapLibreController;
    if (controller == null || !_mapLibreStyleReady || _mapboxTerrainUpdating) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Map terrain is not ready yet.')),
      );
      return;
    }
    _mapboxTerrainDiagnosticTimer?.cancel();
    setState(() {
      _is3DEnabled = enabled;
      _mapboxTerrainUpdating = true;
    });
    final applied = await _mapboxReliefQueue.apply(
      controller.map,
      styleUri: _mapLibreStyleString,
      enabled: enabled,
      logStatus: logStatus,
      isCurrent: () => mounted && identical(controller, _mapLibreController),
    );
    if (!mounted || !identical(controller, _mapLibreController)) return;
    final desired = _is3DEnabled;
    setState(() {
      _mapboxTerrainUpdating = false;
      if (!applied && desired == enabled) _is3DEnabled = !enabled;
    });
    if (desired != enabled) {
      unawaited(_setMapPerspective(desired, logStatus: false));
      return;
    }
    if (!applied) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Map terrain could not be updated.')),
      );
      return;
    }
    _moveMapLibreCamera(
      _mapViewCenter,
      _mapViewZoom ?? _selectedZone.zoom,
      tilt: enabled ? 60 : 0,
    );
  }

  void _resetMapBearing() {
    _moveMapLibreCamera(
      _mapViewCenter,
      _mapViewZoom ?? _selectedZone.zoom,
      bearing: 0,
    );
  }

  void _centerOnActiveZone() {
    _cancelMapEntryCentering();
    final target = _hasRecentGpsFix
        ? _currentPosition ?? _selectedZone.center
        : _selectedZone.center;
    if (_useMapLibre && !_mapLibreFailed) {
      _moveMapLibreCamera(target, _selectedZone.zoom);
    } else {
      _mapController.move(target, _selectedZone.zoom);
    }
  }

  void _prepareMapEntry({LatLng? target}) {
    _friendCameraQueue.cancel();
    _mapResortSelection.reset();
    _pendingManualResortMove = false;
    final previousZoom = _mapViewZoom;
    _cancelMapEntryCentering();
    _fallbackFollowAnimation?.stop();
    _mapViewCenter =
        target ??
        (_hasRecentGpsFix ? _currentPosition : null) ??
        _selectedZone.center;
    _mapViewZoom = target == null ? _selectedZone.zoom : previousZoom ?? 15;
    // The first setup is applied by the MapWidget's initial viewport.
    if (!_didInitialCameraSetup) {
      _didInitialCameraSetup = true;
      return;
    }
    final generation = _mapEntryGeneration;
    final center = _mapViewCenter;
    final zoom = _mapViewZoom!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedTab != 2 || generation != _mapEntryGeneration) {
        return;
      }
      if (_useMapLibre && !_mapLibreFailed) {
        if (_mapLibreController == null) {
          _pendingEntryCenter = center;
        } else {
          _moveMapLibreCamera(center, zoom);
        }
      } else if (_fallbackMapReady) {
        _mapController.move(center, zoom.clamp(4.0, 17.5));
      }
    });
  }

  void _cancelMapEntryCentering() {
    _mapEntryGeneration++;
    _pendingEntryCenter = null;
  }

  Future<void> _centerMapOnEntry() async {
    if (_hasRecentGpsFix) return;
    final generation = _mapEntryGeneration;
    await _ensureLocationTracking();
    if (!mounted ||
        _selectedTab != 2 ||
        generation != _mapEntryGeneration ||
        !_locationRequestStarted) {
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      if (!mounted || _selectedTab != 2 || generation != _mapEntryGeneration) {
        return;
      }
      final target = _decodeLatLng({
        'latitude': position.latitude,
        'longitude': position.longitude,
      });
      if (target == null) {
        debugPrint('Map entry location has invalid coordinates.');
        return;
      }
      _mapViewCenter = target;
      _mapViewZoom = _selectedZone.zoom;
      if (_useMapLibre && !_mapLibreFailed) {
        if (_mapLibreController == null) {
          _pendingEntryCenter = target;
        } else {
          _moveMapLibreCamera(target, _selectedZone.zoom);
        }
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _selectedTab == 2 &&
              generation == _mapEntryGeneration) {
            _mapController.move(target, _selectedZone.zoom);
          }
        });
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Map entry location unavailable: $error\n$stackTrace');
    }
  }

  void _zoomMap(double delta) {
    final maxZoom = _useMapLibre && !_mapLibreFailed ? 23.0 : 17.5;
    final zoom = mapZoomAfterDelta(
      _mapViewZoom ?? _selectedZone.zoom,
      delta,
      maxZoom: maxZoom,
    );
    if (_useMapLibre && !_mapLibreFailed) {
      _moveMapLibreCamera(
        _mapViewCenter,
        zoom,
        duration: const Duration(milliseconds: 100),
      );
    } else {
      _mapController.move(_mapViewCenter, zoom);
    }
  }

  Map<String, dynamic> _geoJsonFeatureCollection(
    Iterable<Map<String, dynamic>> features,
  ) => <String, dynamic>{
    'type': 'FeatureCollection',
    'features': features.toList(growable: false),
  };

  Map<String, dynamic> _skiMapGeoJson(
    List<_MapFeature> features,
  ) => _geoJsonFeatureCollection([
    for (final feature in features)
      for (var index = 0; index < feature.segments.length; index++)
        <String, dynamic>{
          'type': 'Feature',
          'id': '${feature.id}|$index',
          'properties': <String, dynamic>{
            'featureId': feature.id,
            'isLift': feature.isLift,
            'category':
                _segmentCategory(feature, index, features: features)?.name ??
                '',
            'color': feature.isLift
                ? '#FF7A1A'
                : '#${_colorForDifficulty(resolveAdjacentSegmentDifficulty(features, index < feature.segmentDifficulties.length ? feature.segmentDifficulties[index] : feature.difficulty, feature.segments[index].first, feature.segments[index].last)).toARGB32().toRadixString(16).substring(2)}',
            'outline': '#101520',
          },
          'geometry': <String, dynamic>{
            'type': 'LineString',
            'coordinates': [
              for (final point in feature.segments[index])
                [point.longitude, point.latitude],
            ],
          },
        },
  ]);

  Map<String, dynamic> _skiLabelGeoJson(
    List<_MapFeature> features,
  ) => _geoJsonFeatureCollection([
    for (final feature in features)
      if (feature.numberRef != null || feature.name?.trim().isNotEmpty == true)
        if (skiMapLabelPosition(feature) case final position?)
          <String, dynamic>{
            'type': 'Feature',
            'id': feature.id,
            'properties': {'label': feature.numberRef ?? feature.name!.trim()},
            'geometry': {
              'type': 'Point',
              'coordinates': [position.longitude, position.latitude],
            },
          },
  ]);

  List<Marker> _skiLabelMarkers(MapCamera camera) {
    if (camera.zoom < 12.5) return const [];
    final markers = <Marker>[];
    final occupied = <Rect>[];
    for (final feature in sortSkiMapFeatures(_mapFeatures)) {
      final label = feature.numberRef ?? feature.name?.trim();
      if (label == null || label.isEmpty) continue;
      final position = skiMapLabelPosition(feature);
      if (position == null) continue;
      final projected = camera.project(position);
      final width = math.min(100.0, math.max(24.0, label.length * 7.0 + 8));
      final bounds = Rect.fromCenter(
        center: Offset(projected.x, projected.y),
        width: width + 6,
        height: 24,
      );
      if (occupied.any(bounds.overlaps)) continue;
      occupied.add(bounds);
      markers.add(
        Marker(
          point: position,
          width: width,
          height: 24,
          child: IgnorePointer(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _obsidian.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ivory,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return markers;
  }

  Map<String, dynamic> _highlightGeoJson() {
    final feature = _selectedMapFeature;
    if (feature == null) return _geoJsonFeatureCollection(const []);
    return _geoJsonFeatureCollection([
      for (var index = 0; index < feature.segments.length; index++)
        <String, dynamic>{
          'type': 'Feature',
          'id': '${feature.id}|$index',
          'properties': <String, dynamic>{
            'category': _segmentCategory(feature, index)?.name ?? '',
          },
          'geometry': <String, dynamic>{
            'type': 'LineString',
            'coordinates': [
              for (final point in feature.segments[index])
                [point.longitude, point.latitude],
            ],
          },
        },
    ]);
  }

  List<List<double>> _accuracyRing(LatLng center, double radiusMeters) {
    final radius = math.max(8, math.min(radiusMeters, 200));
    final points = <List<double>>[];
    for (var index = 0; index <= 36; index++) {
      final bearing = index * 10 * math.pi / 180;
      final angularDistance = radius / 6378137;
      final latitude = center.latitude * math.pi / 180;
      final longitude = center.longitude * math.pi / 180;
      final pointLatitude = math.asin(
        math.sin(latitude) * math.cos(angularDistance) +
            math.cos(latitude) * math.sin(angularDistance) * math.cos(bearing),
      );
      final pointLongitude =
          longitude +
          math.atan2(
            math.sin(bearing) * math.sin(angularDistance) * math.cos(latitude),
            math.cos(angularDistance) -
                math.sin(latitude) * math.sin(pointLatitude),
          );
      points.add([
        pointLongitude * 180 / math.pi,
        pointLatitude * 180 / math.pi,
      ]);
    }
    return points;
  }

  Map<String, dynamic> _liveMapGeoJson(_LiveMapSnapshot live) {
    final features = <Map<String, dynamic>>[];
    final point = live.position;
    if (point != null) {
      features.add(userLocationFeature(point, _profileUsername));
      if (live.accuracyM != null && live.accuracyM! > 0) {
        final ring = _accuracyRing(point, live.accuracyM!);
        features.add({
          'type': 'Feature',
          'id': 'live-accuracy',
          'properties': {'kind': 'accuracy'},
          'geometry': {
            'type': 'Polygon',
            'coordinates': [ring],
          },
        });
      }
    }
    for (final friend in _friends) {
      features.add(
        liveFriendMapFeature(
          uid: friend.uid,
          position: friend.position,
          avatarId: _mapLibreAvatarId(friend),
          hasOverlay:
              friend.uid == _selectedFriendUid &&
              _selectedFriendMapboxOffset.value != null,
        ),
      );
    }
    return _geoJsonFeatureCollection(features);
  }

  String _mapLibreAvatarId(_Friend friend) =>
      'avatar-${friend.uid}-${Object.hash(friend.avatarIndex, friend.username, friend.isLive, friend.photoVersion)}';

  Future<Uint8List> _renderMapLibreAvatar(_Friend friend) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(0.5);
    const pinRect = Rect.fromLTWH(12, 12, 104, 104);
    final pinPath = ui.Path()
      ..addRRect(RRect.fromRectAndRadius(pinRect, const Radius.circular(28)))
      ..moveTo(52, 112)
      ..quadraticBezierTo(64, 128, 76, 112)
      ..close();
    canvas.drawShadow(pinPath, const Color(0x99000000), 12, true);
    canvas.drawPath(
      pinPath,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    final inner = RRect.fromRectAndRadius(
      const Rect.fromLTWH(18, 18, 92, 92),
      const Radius.circular(22),
    );
    canvas.drawRRect(inner, Paint()..color = _charcoal);
    final bytes = friend.photoBytes;
    var drewPhoto = false;
    if (bytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 46,
          targetHeight: 46,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            canvas.save();
            canvas.clipPath(
              ui.Path()..addRRect(
                RRect.fromRectAndRadius(
                  const Rect.fromLTWH(18, 18, 92, 92),
                  const Radius.circular(22),
                ),
              ),
            );
            canvas.drawImageRect(
              frame.image,
              Rect.fromLTWH(
                0,
                0,
                frame.image.width.toDouble(),
                frame.image.height.toDouble(),
              ),
              const Rect.fromLTWH(18, 18, 92, 92),
              Paint(),
            );
            canvas.restore();
            drewPhoto = true;
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } on Exception catch (error) {
        debugPrint('Friend map photo could not be decoded: $error');
      }
    }
    if (!drewPhoto) {
      final initial = friend.username.trim().isEmpty
          ? 'S'
          : friend.username.trim().characters.first.toUpperCase();
      final text = TextPainter(
        text: TextSpan(
          text: initial,
          style: const TextStyle(
            color: _ivory,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            fontFamily: spaceFontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(64 - text.width / 2, 64 - text.height / 2));
    }
    canvas.drawCircle(const Offset(104, 104), 8, Paint()..color = _ivory);
    canvas.drawCircle(
      const Offset(104, 104),
      5,
      Paint()..color = friend.isLive ? const Color(0xFF36A768) : _champagne,
    );
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(64, 64);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Could not encode map avatar.');
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  Map<String, dynamic> _trackGeoJson(_LiveMapSnapshot live) {
    final segments = live.trackSegments
        .where((segment) => segment.length > 1)
        .toList(growable: false);
    if (segments.isEmpty) return _geoJsonFeatureCollection(const []);
    final features = <Map<String, dynamic>>[
      for (var index = 0; index < segments.length; index++)
        {
          'type': 'Feature',
          'id': 'live-track-$index',
          'properties': const <String, dynamic>{'kind': 'route-line'},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final point in segments[index])
                [point.longitude, point.latitude],
            ],
          },
        },
    ];
    final start = segments.first.first;
    final finish = segments.last.last;
    features
      ..add({
        'type': 'Feature',
        'id': 'route-start',
        'properties': const <String, dynamic>{
          'kind': 'route-start',
          'label': 'START',
          'color': '#FF7A1A',
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [start.longitude, start.latitude],
        },
      })
      ..add({
        'type': 'Feature',
        'id': 'route-finish',
        'properties': const <String, dynamic>{
          'kind': 'route-finish',
          'label': 'FINISH',
          'color': '#E88D78',
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [finish.longitude, finish.latitude],
        },
      });
    return _geoJsonFeatureCollection([...features]);
  }

  void _resetMapboxGestures() {
    for (final subscription in _mapboxGestureSubscriptions) {
      unawaited(subscription.cancel());
    }
    _mapboxGestureSubscriptions.clear();
    unawaited(_mapboxKeyboardSubscription?.cancel());
    _mapboxKeyboardSubscription = null;
    _mapInteractionGate.reset();
    if (!_isAppInForeground) _mapInteractionGate.begin('background');
    if (_selectedTab != 2) _mapInteractionGate.begin('tab-hidden');
    _mapViewportDeferred = false;
    _mapRefreshDeferred = false;
    _mapRefreshDeferredMap = false;
    _deferredFriendTarget = null;
    _friendMarkerFilterOverridden = false;
    _friendMarkerFilterRestricted = false;
  }

  void _restrictFriendMarkersDuringInteraction() {
    final controller = _mapLibreController;
    if (!_mapInteractionGate.busy ||
        !_isAppInForeground ||
        !_mapLibreStyleReady ||
        controller == null) {
      return;
    }
    _friendMarkerFilterRestricted = true;
    _queueFriendMarkerFilter(
      controller,
      showAll: _friendMarkerFilterOverridden,
    );
  }

  void _queueFriendMarkerFilter(
    _MapboxStyleAdapter controller, {
    required bool showAll,
  }) {
    final styleEpoch = _mapLibreStyleEpoch;
    final filter = _friendMarkerFilterRestricted
        ? liveFriendAllowedMarkerFilter(
            _friends.map((friend) => friend.uid),
            showOverlay: showAll,
          )
        : showAll
        ? liveFriendAllMarkerFilter
        : liveFriendMarkerFilter;
    _friendMarkerFilterWrites = _friendMarkerFilterWrites
        .then((_) async {
          if (!mounted ||
              !_mapLibreStyleReady ||
              styleEpoch != _mapLibreStyleEpoch ||
              !identical(controller, _mapLibreController)) {
            return;
          }
          await controller.map.setStyleLayerProperty(
            'friend-markers',
            'filter',
            filter,
          );
        })
        .catchError((Object error, StackTrace stackTrace) {
          debugPrint(
            'Could not update friend marker filter: $error\n$stackTrace',
          );
        });
  }

  void _onMapboxGesture(String gesture, mapbox.GestureState state) {
    if (!mounted || !_isAppInForeground || _selectedTab != 2) return;
    if (state == mapbox.GestureState.ended) {
      _mapInteractionGate.end(gesture);
      return;
    }
    final firstForGesture = !_mapInteractionGate.isActive(gesture);
    final startedInteraction = _mapInteractionGate.begin(gesture);
    if (startedInteraction) {
      _resortViewportTimer?.cancel();
      _resortViewportGeneration++;
      _mapViewportDeferred = true;
      _friendCameraQueue.cancel();
    }
    if (firstForGesture && (gesture == 'pan' || gesture == 'keyboard')) {
      final controller = _mapLibreController;
      if (_selectedFriendUid != null &&
          _selectedFriendMapboxOffset.value != null &&
          controller != null &&
          _mapLibreStyleReady) {
        _friendMarkerFilterOverridden = true;
        _queueFriendMarkerFilter(controller, showAll: true);
      }
      _pendingManualResortMove = true;
      _clearSelectedFriend();
    }
  }

  void _onMapInteractionSettled() {
    if (!mounted || !_isAppInForeground || _selectedTab != 2) return;
    final refresh = _mapRefreshDeferred;
    final refreshMap = _mapRefreshDeferredMap;
    final viewport = _mapViewportDeferred;
    final follow = _deferredFriendTarget;
    _mapRefreshDeferred = false;
    _mapRefreshDeferredMap = false;
    _mapViewportDeferred = false;
    _deferredFriendTarget = null;
    if (refresh) unawaited(_refreshMapLibreSources(includeMap: refreshMap));
    if (viewport) unawaited(_updateResortViewport());
    if (follow != null && _selectedFriendUid == follow.uid) {
      _friendCameraQueue.request(follow.target);
    }
  }

  void _handleMapLibreCreated(mapbox.MapboxMap map) {
    _resetMapboxGestures();
    _friendCameraQueue.cancel();
    final controller = _MapboxStyleAdapter(map);
    _friendSelectionGeneration++;
    _selectedFriendMapboxOffset.value = null;
    _mapLibreController = controller;
    _slopesSourceGuard.reset();
    _mapLibreAvatarImages.clear();
    _resetMapLibreLiveRevisions();
    _mapLibreStyleReady = false;
    _mapLibreLayersInstalling = false;
    _mapboxTerrainUpdating = false;
    _mapLibreStyleReloadPending = false;
    _mapLibreSourceIds.clear();
    void listen(String name, Stream<mapbox.MapContentGestureContext> events) {
      _mapboxGestureSubscriptions.add(
        events.listen(
          (event) {
            if (!identical(controller, _mapLibreController)) return;
            _onMapboxGesture(name, event.gestureState);
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint(
              'Mapbox $name gestures unavailable: $error\n$stackTrace',
            );
            _mapInteractionGate.end(name);
            if (!mounted || !identical(controller, _mapLibreController)) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Map gesture tracking is unavailable.'),
              ),
            );
          },
        ),
      );
    }

    listen('pan', map.gestures.pan.gestureEvents);
    listen('zoom', map.gestures.zoom.gestureEvents);
    listen('rotate', map.gestures.rotate.gestureEvents);
    listen('pitch', map.gestures.pitch.gestureEvents);
    _mapboxKeyboardSubscription = map.gestures.keyboard.gestureEvents.listen(
      (event) {
        if (identical(controller, _mapLibreController)) {
          _onMapboxGesture('keyboard', event.gestureState);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Mapbox keyboard gestures unavailable: $error\n$stackTrace');
        _mapInteractionGate.end('keyboard');
      },
    );
    _queueSelectedFriendProjection();
    final selected = _selectedFriendUid;
    final friend = selected == null ? null : _liveFriendWithUid(selected);
    if (friend != null) {
      _followSelectedFriend(friend);
    } else if (_pendingEntryCenter != null) {
      final target = _pendingEntryCenter!;
      _pendingEntryCenter = null;
      _moveMapLibreCamera(target, _selectedZone.zoom);
    }
    unawaited(
      map.setBounds(mapbox.CameraBoundsOptions(maxZoom: 23, maxPitch: 85)),
    );
    map.addInteraction(
      mapbox.TapInteraction.onMap((context) {
        unawaited(_handleMapboxTap(controller, context));
      }),
    );
    _startMapLibreLoadTimeout();
    if (_mapLibreStyleLoaded) unawaited(_handleMapLibreStyleLoaded());
  }

  void _startMapLibreLoadTimeout() {
    _mapLibreLoadTimeout?.cancel();
    if (!_isAppInForeground || _selectedTab != 2) return;
    _mapLibreLoadTimeout = Timer(const Duration(seconds: 18), () {
      if (!_mapLibreStyleReady) _fallbackFromMapLibre('Map style timed out');
    });
  }

  Future<void> _handleMapboxTap(
    _MapboxStyleAdapter controller,
    mapbox.MapContentGestureContext context,
  ) async {
    if (!_mapLibreStyleReady) {
      _clearSelectedMapFeature();
      return;
    }
    final tapGeneration = ++_mapboxTapGeneration;
    final styleEpoch = _mapLibreStyleEpoch;
    bool current() =>
        mounted &&
        _isAppInForeground &&
        _selectedTab == 2 &&
        _mapLibreStyleReady &&
        styleEpoch == _mapLibreStyleEpoch &&
        identical(controller, _mapLibreController) &&
        tapGeneration == _mapboxTapGeneration;
    try {
      final markers = await controller.map.queryRenderedFeatures(
        mapbox.RenderedQueryGeometry.fromScreenCoordinate(
          context.touchPosition,
        ),
        mapbox.RenderedQueryOptions(
          layerIds: ['friend-markers', 'resort-pins'],
        ),
      );
      if (!current()) return;
      for (final hit in markers) {
        if (hit == null) continue;
        final feature = hit.queriedFeature.feature;
        final properties = feature['properties'];
        if (properties is! Map) continue;
        if (hit.layers.contains('friend-markers')) {
          final uid = properties['uid'];
          final friend = uid is String ? _liveFriendWithUid(uid) : null;
          if (friend != null) {
            _clearSelectedMapFeature();
            _showFriendDetails(friend);
            return;
          }
          continue;
        }
        if (hit.layers.contains('resort-pins')) {
          final resortId = properties['resortId'];
          final resort = resortId == null
              ? null
              : _resortIndex?.byId(resortId.toString());
          if (resort != null) {
            _selectIndexedResort(resort);
            return;
          } else if (properties['point_count'] is num) {
            _clearSelectedMapFeature();
            _moveMapLibreCamera(
              LatLng(
                context.point.coordinates.lat.toDouble(),
                context.point.coordinates.lng.toDouble(),
              ),
              math.min((_mapViewZoom ?? 4) + 2, 13),
            );
            return;
          }
        }
      }
      final hits = await controller.map.queryRenderedFeatures(
        skiMapTapGeometry(context.touchPosition),
        mapbox.RenderedQueryOptions(layerIds: ['ski-pistes', 'ski-lifts']),
      );
      if (!current()) return;
      for (final hit in hits) {
        if (hit == null) continue;
        final properties = hit.queriedFeature.feature['properties'];
        if (properties is! Map) continue;
        final id = properties['featureId'];
        for (final candidate in _mapFeatures) {
          if (candidate.id == id) {
            _selectMapFeature(candidate);
            return;
          }
        }
      }
      _clearSelectedMapFeature();
      _clearSelectedFriend();
    } on Object catch (error, stackTrace) {
      debugPrint('Mapbox feature query failed: $error\n$stackTrace');
      if (current()) _clearSelectedMapFeature();
    }
  }

  Future<void> _handleMapLibreStyleLoaded() async {
    final controller = _mapLibreController;
    if (controller == null) return;
    if (_mapLibreLayersInstalling) {
      _mapLibreStyleReloadPending = true;
      return;
    }
    _mapLibreLayersInstalling = true;
    final styleEpoch = _mapLibreStyleEpoch;
    Future<bool> readyForStyleWork() async {
      while (_mapInteractionGate.busy) {
        final restartTimeout = _mapLibreLoadTimeout?.isActive ?? false;
        if (restartTimeout) _mapLibreLoadTimeout?.cancel();
        await _mapInteractionGate.waitUntilIdle();
        if (!mounted ||
            !identical(controller, _mapLibreController) ||
            styleEpoch != _mapLibreStyleEpoch) {
          return false;
        }
        if (restartTimeout) {
          _startMapLibreLoadTimeout();
        }
      }
      return mounted &&
          identical(controller, _mapLibreController) &&
          styleEpoch == _mapLibreStyleEpoch;
    }

    try {
      final existing = await controller.getSourceIds();
      if (!identical(controller, _mapLibreController)) return;
      if (!await readyForStyleWork()) return;
      if (existing.contains('track-source')) {
        // Layers already installed for this style; avoid duplicate adds.
        await _applyCurrentMapRelief(controller);
        if (!mounted || !identical(controller, _mapLibreController)) return;
        _mapLibreSourceIds
          ..clear()
          ..addAll(_dynamicMapLibreSources);
        _mapLibreStyleReady = true;
        _mapLibreLoadTimeout?.cancel();
        _scheduleTerrainDiagnostic(controller);
        _startMapLibreLiveUpdates();
        unawaited(_refreshMapLibreSources());
        unawaited(_syncSkiCategoryEmphasis());
        return;
      }
      _mapLibreSourceIds.clear();
      _mapLibreAvatarImages.clear();
      _slopesSourceGuard.reset();
      final slopesKey = _slopesResortKey;
      final slopesFeatures = _mapFeatures;
      await controller.addGeoJsonSource(
        'ski-source',
        _skiMapGeoJson(slopesFeatures),
      );
      if (!await readyForStyleWork()) return;
      await controller.addGeoJsonSource(
        'ski-label-source',
        _skiLabelGeoJson(slopesFeatures),
      );
      if (!await readyForStyleWork()) return;
      _slopesSourceGuard.markInstalled(slopesKey);
      await controller.addGeoJsonSource(
        'highlight-source',
        _highlightGeoJson(),
      );
      if (!await readyForStyleWork()) return;
      await controller.addGeoJsonSource(
        'live-source',
        _liveMapGeoJson(_liveMapSnapshot.value),
      );
      if (!await readyForStyleWork()) return;
      await controller.addGeoJsonSource(
        'track-source',
        _trackGeoJson(_liveMapSnapshot.value),
      );
      if (!await readyForStyleWork()) return;
      await controller.addGeoJsonSource(
        'navigation-source',
        _navigationGeoJson(),
      );
      if (!await readyForStyleWork()) return;
      await controller.addGeoJsonSource(
        'resorts-source',
        _resortsGeoJson(),
        options: {
          'cluster': true,
          'clusterRadius': 55,
          'clusterMaxZoom': 10,
          'promoteId': 'resortId',
        },
      );
      await controller.addCircleLayer(
        'resorts-source',
        'resort-pins',
        const maplibre.CircleLayerProperties(
          circleRadius: [
            'case',
            ['has', 'point_count'],
            15,
            8,
          ],
          circleColor: '#FF7A1A',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 1.5,
        ),
        maxzoom: 11.5,
      );
      await controller.addSymbolLayer(
        'resorts-source',
        'resort-cluster-labels',
        const maplibre.SymbolLayerProperties(
          textField: ['get', 'point_count_abbreviated'],
          textFont: ['Open Sans Regular', 'Arial Unicode MS Regular'],
          textSize: 11,
          textColor: '#101629',
          textAllowOverlap: true,
        ),
        filter: const ['has', 'point_count'],
        maxzoom: 11.5,
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'ski-source',
        'ski-pistes-glow',
        maplibre.LineLayerProperties(
          lineColor: const ['get', 'color'],
          lineWidth: skiPisteGlowWidth,
          lineOpacity: skiMapOpacityExpression(
            _selectedSkiCategory.value,
            skiPisteGlowOpacity,
          ),
        ),
        filter: const [
          '==',
          ['get', 'isLift'],
          false,
        ],
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'ski-source',
        'ski-pistes-outline',
        maplibre.LineLayerProperties(
          lineColor: const ['get', 'outline'],
          lineWidth: skiPisteOutlineWidth,
          lineOpacity: skiMapOpacityExpression(
            _selectedSkiCategory.value,
            skiPisteOutlineOpacity,
          ),
        ),
        filter: const [
          '==',
          ['get', 'isLift'],
          false,
        ],
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'ski-source',
        'ski-pistes',
        maplibre.LineLayerProperties(
          lineColor: const ['get', 'color'],
          lineWidth: skiPisteLineWidth,
          lineOpacity: skiMapOpacityExpression(
            _selectedSkiCategory.value,
            skiPisteLineOpacity,
          ),
        ),
        filter: const [
          '==',
          ['get', 'isLift'],
          false,
        ],
      );
      await controller.addLineLayer(
        'ski-source',
        'ski-lifts',
        maplibre.LineLayerProperties(
          lineColor: skiMapLiftColor,
          lineWidth: skiMapLiftWidth,
          lineOpacity: skiMapOpacityExpression(_selectedSkiCategory.value, 1),
          lineDasharray: skiMapLiftDash,
        ),
        filter: const [
          '==',
          ['get', 'isLift'],
          true,
        ],
      );
      await controller.addLineLayer(
        'highlight-source',
        'selected-piste',
        maplibre.LineLayerProperties(
          lineColor: '#FF7A1A',
          lineWidth: 7,
          lineOpacity: skiMapOpacityExpression(_selectedSkiCategory.value, 1),
        ),
        enableInteraction: false,
      );
      await controller.addSymbolLayer(
        'ski-label-source',
        'ski-labels',
        const maplibre.SymbolLayerProperties(
          textField: ['get', 'label'],
          textFont: ['Open Sans Regular', 'Arial Unicode MS Regular'],
          textSize: 11,
          textColor: '#F6F8FB',
          textHaloColor: '#101520',
          textHaloWidth: 1.5,
          textAllowOverlap: false,
        ),
        minzoom: 12.5,
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'track-source',
        'recorded-track',
        const maplibre.LineLayerProperties(
          lineColor: '#FF7A1A',
          lineWidth: 4,
          lineOpacity: 0.95,
        ),
        enableInteraction: false,
      );
      await controller.addLineLayer(
        'navigation-source',
        'navigation-route',
        const maplibre.LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: ['get', 'width'],
          lineOpacity: ['get', 'opacity'],
        ),
        filter: const [
          '==',
          ['geometry-type'],
          'LineString',
        ],
      );
      await controller.addCircleLayer(
        'navigation-source',
        'navigation-endpoints',
        const maplibre.CircleLayerProperties(
          circleColor: '#FF7A1A',
          circleRadius: 6,
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2,
        ),
        filter: const [
          '==',
          ['geometry-type'],
          'Point',
        ],
      );
      await controller.addSymbolLayer(
        'track-source',
        'recorded-track-direction',
        const maplibre.SymbolLayerProperties(
          symbolPlacement: 'line',
          symbolSpacing: 88,
          textField: '›',
          textFont: ['Open Sans Regular', 'Arial Unicode MS Regular'],
          textSize: 17,
          textColor: '#FF7A1A',
          textHaloColor: '#10151C',
          textHaloWidth: 1.5,
          textRotationAlignment: 'map',
          textPitchAlignment: 'map',
          textKeepUpright: true,
        ),
        filter: const [
          '==',
          ['geometry-type'],
          'LineString',
        ],
        enableInteraction: false,
      );
      await controller.addCircleLayer(
        'track-source',
        'recorded-track-endpoints',
        const maplibre.CircleLayerProperties(
          circleRadius: 5,
          circleColor: ['get', 'color'],
          circleStrokeColor: '#10151C',
          circleStrokeWidth: 1.5,
        ),
        filter: const [
          'any',
          [
            '==',
            ['get', 'kind'],
            'route-start',
          ],
          [
            '==',
            ['get', 'kind'],
            'route-finish',
          ],
        ],
        enableInteraction: false,
      );
      await controller.addSymbolLayer(
        'track-source',
        'recorded-track-endpoint-labels',
        const maplibre.SymbolLayerProperties(
          textField: ['get', 'label'],
          textFont: ['Open Sans Regular', 'Arial Unicode MS Regular'],
          textSize: 9,
          textColor: '#F6F8FB',
          textHaloColor: '#10151C',
          textHaloWidth: 1.4,
          textOffset: [0, 1.2],
          textAllowOverlap: false,
        ),
        filter: const [
          'any',
          [
            '==',
            ['get', 'kind'],
            'route-start',
          ],
          [
            '==',
            ['get', 'kind'],
            'route-finish',
          ],
        ],
        enableInteraction: false,
      );
      await controller.addFillLayer(
        'live-source',
        'gps-accuracy',
        const maplibre.FillLayerProperties(
          fillColor: '#78B9E6',
          fillOpacity: 0.15,
          fillOutlineColor: '#78B9E6',
        ),
        filter: const [
          '==',
          ['geometry-type'],
          'Polygon',
        ],
        enableInteraction: false,
      );
      await controller.addSymbolLayer(
        'live-source',
        'friend-markers',
        liveFriendMarkerStyle,
        filter: liveFriendMarkerFilter,
        enableInteraction: true,
      );
      await controller.addCircleLayer(
        'live-source',
        'live-markers',
        userLocationCircleStyle,
        filter: const [
          '==',
          ['get', 'kind'],
          'user',
        ],
        enableInteraction: false,
      );
      await controller.addSymbolLayer(
        'live-source',
        'live-user-label',
        userLocationLabelStyle,
        filter: const [
          '==',
          ['get', 'kind'],
          'user',
        ],
        enableInteraction: false,
      );
      if (!mounted || !identical(controller, _mapLibreController)) return;
      await _applyCurrentMapRelief(controller);
      if (!mounted || !identical(controller, _mapLibreController)) return;
      if (!await readyForStyleWork()) return;
      _mapLibreSourceIds.addAll(_dynamicMapLibreSources);
      _mapLibreStyleReady = true;
      _mapLibreLoadTimeout?.cancel();
      _mapLibreFailed = false;
      _scheduleTerrainDiagnostic(controller);
      if (mounted) setState(() {});
      _startMapLibreLiveUpdates();
      unawaited(_refreshMapLibreSources());
      unawaited(_syncSkiCategoryEmphasis());
      _scheduleResortViewportUpdate();
    } on Object catch (error, stackTrace) {
      debugPrint('Mapbox layer setup failed: $error\n$stackTrace');
      if (identical(controller, _mapLibreController) &&
          !_mapLibreStyleReloadPending) {
        _fallbackFromMapLibre('Mapbox layers could not be loaded: $error');
      }
    } finally {
      if (identical(controller, _mapLibreController)) {
        _mapLibreLayersInstalling = false;
        if (_mapLibreStyleReloadPending) {
          _mapLibreStyleReloadPending = false;
          unawaited(_handleMapLibreStyleLoaded());
        }
      }
    }
  }

  Future<void> _applyCurrentMapRelief(_MapboxStyleAdapter controller) async {
    bool enabled;
    do {
      enabled = _is3DEnabled;
      await _mapboxReliefQueue.apply(
        controller.map,
        styleUri: _mapLibreStyleString,
        enabled: enabled,
        isCurrent: () => mounted && identical(controller, _mapLibreController),
      );
    } while (mounted &&
        identical(controller, _mapLibreController) &&
        enabled != _is3DEnabled);
  }

  void _scheduleTerrainDiagnostic(_MapboxStyleAdapter controller) {
    _mapboxTerrainDiagnosticTimer?.cancel();
    final styleGeneration = _mapStyleGeneration;
    final styleEpoch = _mapLibreStyleEpoch;
    _mapboxTerrainDiagnosticTimer = scheduleMapboxTerrainDiagnostic(
      controller.map,
      styleUri: _mapLibreStyleString,
      isCurrent: () =>
          mounted &&
          _mapLibreStyleReady &&
          !_mapLibreFailed &&
          _mapStyleGeneration == styleGeneration &&
          _mapLibreStyleEpoch == styleEpoch &&
          identical(controller, _mapLibreController),
    );
  }

  void _startMapLibreLiveUpdates() {
    _mapLibreLiveUpdateTimer?.cancel();
    if (!_isAppInForeground || _selectedTab != 2) return;
    _mapLibreLiveUpdateTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_refreshMapLibreSources(includeMap: false)),
    );
  }

  void _selectSkiCategory(SkiMapCategory category) {
    final selected = _selectedSkiCategory.value == category ? null : category;
    if (!_useMapLibre || _mapLibreFailed) {
      _updateFallbackCategoryPolylines(selected);
    }
    _selectedSkiCategory.value = selected;
    unawaited(_syncSkiCategoryEmphasis());
  }

  void _updateFallbackCategoryPolylines(SkiMapCategory? selected) {
    final polylines = _skiCategoryPolylines(_mapFeatures, selected);
    _mapGlowPolylines = polylines.glow;
    _mapPolylines = polylines.lines;
    final feature = _selectedMapFeature;
    _selectedMapPolylines = feature == null
        ? []
        : _selectedFeaturePolylines(feature, selected);
  }

  Future<void> _syncSkiCategoryEmphasis() async {
    final controller = _mapLibreController;
    if (!mounted || !_mapLibreStyleReady || controller == null) return;
    if (_mapCategoryUpdating) {
      _mapCategoryUpdatePending = true;
      return;
    }
    _mapCategoryUpdating = true;
    try {
      do {
        _mapCategoryUpdatePending = false;
        final selected = _selectedSkiCategory.value;
        for (final (layer, opacity) in [
          ('ski-pistes-glow', skiPisteGlowOpacity),
          ('ski-pistes-outline', skiPisteOutlineOpacity),
          ('ski-pistes', skiPisteLineOpacity),
          ('ski-lifts', 1.0),
          ('selected-piste', 1.0),
        ]) {
          if (!mounted ||
              !_mapLibreStyleReady ||
              !identical(controller, _mapLibreController)) {
            return;
          }
          await controller.setLayerProperties(
            layer,
            SkiMapLineOpacity(skiMapOpacityExpression(selected, opacity)),
          );
        }
      } while (_mapCategoryUpdatePending);
    } on Object catch (error, stackTrace) {
      debugPrint('Map category emphasis failed: $error\n$stackTrace');
      if (mounted && identical(controller, _mapLibreController)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Map category highlighting failed.')),
        );
      }
    } finally {
      _mapCategoryUpdating = false;
      if (_mapCategoryUpdatePending && mounted) {
        _mapCategoryUpdatePending = false;
        unawaited(_syncSkiCategoryEmphasis());
      }
    }
  }

  Future<void> _refreshMapLibreSources({bool includeMap = true}) async {
    final controller = _mapLibreController;
    if (!mounted ||
        !_isAppInForeground ||
        !_mapLibreStyleReady ||
        controller == null) {
      return;
    }
    if (_mapInteractionGate.busy) {
      _mapRefreshDeferred = true;
      _mapRefreshDeferredMap |= includeMap;
      return;
    }
    if (!_mapLibreSourceIds.containsAll(_dynamicMapLibreSources)) {
      // Style was swapped and sources are gone: rebuild instead of updating.
      _mapLibreStyleReady = false;
      unawaited(_handleMapLibreStyleLoaded());
      return;
    }
    if (_mapLibreRefreshing) {
      // Coalesce overlapping calls into one follow-up refresh.
      _mapLibreRefreshPending = true;
      _mapLibreRefreshPendingMap = _mapLibreRefreshPendingMap || includeMap;
      return;
    }
    _mapLibreRefreshing = true;
    final token = ++_mapLibreRefreshToken;
    final styleEpoch = _mapLibreStyleEpoch;
    bool currentStyle() =>
        mounted &&
        token == _mapLibreRefreshToken &&
        styleEpoch == _mapLibreStyleEpoch &&
        _mapLibreStyleReady &&
        identical(controller, _mapLibreController);
    bool stale() {
      if (_mapInteractionGate.busy) {
        _mapRefreshDeferred = true;
        _mapRefreshDeferredMap |= includeMap;
        return true;
      }
      return !currentStyle();
    }

    try {
      Future<void> update(
        String id,
        Map<String, dynamic> Function() data,
      ) async {
        if (stale() || !_mapLibreSourceIds.contains(id)) return;
        await controller.setGeoJsonSource(id, data());
      }

      if (includeMap) {
        if (_resortsSourceDirty) {
          final index = _resortIndex;
          await update('resorts-source', _resortsGeoJson);
          if (!stale() && identical(index, _resortIndex)) {
            _resortsSourceDirty = false;
          }
        }
        final slopesKey = _slopesResortKey;
        final slopesFeatures = _mapFeatures;
        await _slopesSourceGuard.update(
          key: slopesKey,
          isCurrent: currentStyle,
          canUpdate: () => !stale(),
          slopes: () => controller.setGeoJsonSource(
            'ski-source',
            _skiMapGeoJson(slopesFeatures),
          ),
          labels: () => controller.setGeoJsonSource(
            'ski-label-source',
            _skiLabelGeoJson(slopesFeatures),
          ),
        );
        await update('highlight-source', _highlightGeoJson);
        await update('navigation-source', _navigationGeoJson);
      }

      for (final friend in List<_Friend>.of(_friends)) {
        if (stale()) return;
        final id = _mapLibreAvatarId(friend);
        if (_mapLibreAvatarImages.contains(id)) continue;
        final cached = _renderedFriendAvatars[friend.uid];
        final image = cached?.id == id
            ? cached!.bytes
            : await _renderMapLibreAvatar(friend);
        if (stale()) return;
        final current = _liveFriendWithUid(friend.uid);
        if (current != null && _mapLibreAvatarId(current) == id) {
          _renderedFriendAvatars[friend.uid] = (id: id, bytes: image);
        }
        await controller.addImage(id, image);
        if (stale()) return;
        _mapLibreAvatarImages.add(id);
      }
      final live = _liveMapSnapshot.value;
      final friendRevision = _friendMapRevision;
      final overlayUid = _selectedFriendMapboxOffset.value == null
          ? null
          : _selectedFriendUid;
      final username = _profileUsername;
      if (!identical(_lastMapLibreLiveSnapshot, live) ||
          _lastMapLibreFriendRevision != friendRevision ||
          _lastMapLibreOverlayUid != overlayUid ||
          _lastMapLibreUsername != username) {
        await update('live-source', () => _liveMapGeoJson(live));
        if (stale()) return;
        _lastMapLibreLiveSnapshot = live;
        _lastMapLibreFriendRevision = friendRevision;
        _lastMapLibreOverlayUid = overlayUid;
        _lastMapLibreUsername = username;
      }
      if (_lastMapLibreTrackRevision != live.trackRevision) {
        await update('track-source', () => _trackGeoJson(live));
        if (stale()) return;
        _lastMapLibreTrackRevision = live.trackRevision;
      }
      if ((_friendMarkerFilterOverridden || _friendMarkerFilterRestricted) &&
          !stale()) {
        _friendMarkerFilterOverridden = false;
        _friendMarkerFilterRestricted = false;
        _queueFriendMarkerFilter(controller, showAll: false);
      }
      if (stale()) return;
    } on Object catch (error, stackTrace) {
      // Local refresh errors are transient (style/screen transitions); only
      // tile/network load failures should switch to the offline map.
      debugPrint('[KrvrMapRefresh] error: $error\n$stackTrace');
    } finally {
      _mapLibreRefreshing = false;
      if (_mapLibreRefreshPending && mounted) {
        final withMap = _mapLibreRefreshPendingMap;
        _mapLibreRefreshPending = false;
        _mapLibreRefreshPendingMap = false;
        unawaited(_refreshMapLibreSources(includeMap: withMap));
      }
    }
  }

  void _resetMapLibreLiveRevisions() {
    _lastMapLibreLiveSnapshot = null;
    _lastMapLibreFriendRevision = null;
    _lastMapLibreTrackRevision = null;
    _lastMapLibreOverlayUid = null;
    _lastMapLibreUsername = null;
  }

  Map<String, dynamic> _resortsGeoJson() => _geoJsonFeatureCollection([
    for (final resort in _resortIndex?.resorts ?? <Resort>[])
      {
        'type': 'Feature',
        'id': resort.id,
        'properties': {'resortId': resort.id, 'name': resort.name},
        'geometry': {
          'type': 'Point',
          'coordinates': [resort.position.longitude, resort.position.latitude],
        },
      },
  ]);

  Map<String, dynamic> _navigationGeoJson() {
    final plan = _navigationPlanNotifier.value;
    if (plan == null) return _geoJsonFeatureCollection(const []);
    return _geoJsonFeatureCollection([
      for (final line in plan.polylines)
        {
          'type': 'Feature',
          'properties': {
            'color':
                '#${line.color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
            'opacity': line.color.a,
            'width': line.strokeWidth,
          },
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final point in line.points)
                [point.longitude, point.latitude],
            ],
          },
        },
      for (final marker in plan.markers)
        {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {
            'type': 'Point',
            'coordinates': [marker.point.longitude, marker.point.latitude],
          },
        },
    ]);
  }

  void _moveMapLibreCamera(
    LatLng target,
    double zoom, {
    double? bearing,
    double? tilt,
    Duration duration = const Duration(milliseconds: 450),
  }) {
    final controller = _mapLibreController;
    final nextBearing = bearing ?? _mapViewBearing;
    final nextTilt = tilt ?? _mapViewTilt;
    _mapViewCenter = target;
    _mapViewZoom = zoom;
    _mapViewBearing = nextBearing;
    _mapViewTilt = nextTilt;
    if (controller == null) return;
    unawaited(
      controller.map.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(target.longitude, target.latitude),
          ),
          zoom: zoom,
          bearing: nextBearing,
          pitch: nextTilt,
        ),
        mapbox.MapAnimationOptions(duration: duration.inMilliseconds),
      ),
    );
  }

  void _fallbackFromMapLibre(String reason) {
    if (_mapLibreFailed || !mounted) return;
    _friendCameraQueue.cancel();
    _mapboxTerrainDiagnosticTimer?.cancel();
    _mapboxTerrainUpdating = false;
    _mapLibreFailed = true;
    _mapLibreStyleReady = false;
    _resetMapboxGestures();
    _fallbackMapReady = false;
    _friendSelectionGeneration++;
    _selectedFriendMapboxOffset.value = null;
    _mapLibreLoadTimeout?.cancel();
    _mapLibreLiveUpdateTimer?.cancel();
    _updateFallbackCategoryPolylines(_selectedSkiCategory.value);
    setState(() {
      _useMapLibre = false;
      _mapFailureReason = reason;
    });
    debugPrint('$reason; switched to offline Flutter map.');
  }

  Future<void> _toggleRecording() async {
    if (_recordingTransition) return;
    final wasRecording = _isRecording;
    _recordingTransition = true;
    final transition = Completer<void>();
    _recordingTransitionCompletion = transition;
    try {
      await _recordingBufferReady;
      if (!mounted || wasRecording != _isRecording) return;
      if (_supportsRecordingBuffer && _recordingStore == null) {
        throw StateError(
          'Recording storage unavailable: $_recordingBufferError',
        );
      }
      if (_isRecording) {
        unawaited(_setLiveLocationSharingEnabled(false, automatic: true));
        _sessionTimer?.cancel();
        _sessionStopwatch.stop();
        _advanceSessionClock();
        setState(_sessionRecording.pause);
        _recordingWeatherGeneration++;
        await _recordingWrites;
        if (!mounted) return;
        _SkiSession? finishedSession;
        double? previousSpeedKmh;
        if (_elapsedSeconds > 0 || _sessionRecording.snapshot().isNotEmpty) {
          final points = _sessionRecording.snapshot();
          final matchedResort =
              _resortIndex?.matchTrack(
                points.isNotEmpty
                    ? points.map((point) => point.position).toList()
                    : _currentTrackPoints,
              ) ??
              _recordingResort;
          final estimates = SessionEstimates.fromPoints(points);
          final activitySegments = const SkiActivityAnalyzer().analyze(
            points,
            matchedResort == null
                ? const []
                : _resortDatasets[matchedResort.id]?.features ?? const [],
          );
          final downhillSegments = activitySegments.where(
            (segment) => segment.type == SkiActivityType.downhill,
          );
          final ascentSegments = activitySegments.where(
            (segment) => segment.type == SkiActivityType.ascent,
          );
          final hasAnalyzedDownhill = downhillSegments.isNotEmpty;
          final downhillDistanceKm = hasAnalyzedDownhill
              ? downhillSegments
                    .map((segment) => segment.distanceKm)
                    .fold<double>(0, (total, distance) => total + distance)
              : _downhillDistanceKm;
          final verticalDropM = hasAnalyzedDownhill
              ? downhillSegments.fold<int>(
                  0,
                  (total, segment) => total + segment.verticalMeters,
                )
              : _verticalDropM;
          final mappedLifts = ascentSegments
              .where((segment) => segment.liftName != null)
              .length;
          final completedAt = DateTime.now();
          final session = _SkiSession(
            completedAt: completedAt,
            startedAt: _sessionStartedAt,
            durationSeconds: _elapsedSeconds,
            averageSpeedKmh: _averageSpeedKmh,
            maxSpeedKmh: _maxSpeedKmh,
            verticalDropM: verticalDropM,
            liftsTaken: mappedLifts > 0 ? mappedLifts : _liftsTaken,
            downhillDistanceKm: downhillDistanceKm,
            trackPoints: List<LatLng>.unmodifiable(_currentTrackPoints),
            totalDistanceKm: _totalDistanceKm,
            historyPoints: points,
            simplifiedRouteSegments: historyRouteSegments(points)
                .map((segment) => simplifySkiPolyline(segment))
                .toList(),
            runs: hasAnalyzedDownhill
                ? downhillSegments.length
                : estimates.runs,
            downhillSeconds: estimates.downhillSeconds,
            movingSeconds: estimates.movingSeconds,
            weather: _recordingWeather,
            activitySegments: activitySegments,
            resortId: matchedResort?.id ?? '',
            zoneName: matchedResort?.name ?? 'Unknown resort',
          );
          previousSpeedKmh = _accountLoaded
              ? _personalRecords.bestMaxSpeedKmh
              : null;
          final store = _recordingStore;
          final id = _recordingBufferId;
          if (store != null && id != null) {
            await store.complete(id, points, _elapsedSeconds, session.toJson());
          }
          if (!mounted) return;
          if (!_sessions.any(
            (existing) =>
                existing.completedAt.isAtSameMomentAs(session.completedAt),
          )) {
            _sessions.insert(0, session);
          }
          unawaited(_enqueueStravaSession(session));
          finishedSession = session;
        } else {
          final store = _recordingStore;
          final id = _recordingBufferId;
          if (store != null && id != null) {
            await store.delete(id, _activeAccountKey);
          }
          if (!mounted) return;
        }
        setState(() {
          _isRecording = false;
          _sessionRecording.stop();
          _recordingBufferId = null;
          _recordingStorageFailed = false;
          _recordingRestoredSeconds = 0;
          _recordingZone = null;
          _recordingResort = null;
          _sessionStartedAt = null;
          _currentSpeedKmh = 0;
          _isUphill = false;
          _uphillSegmentMeters = 0;
        });
        _refreshAccountAggregates();
        _publishLiveMapSnapshot();
        unawaited(_persistCurrentAccount());
        unawaited(_ensureLocationTracking());
        if (finishedSession != null) {
          unawaited(_celebrateTopSpeed(finishedSession, previousSpeedKmh));
        }
        return;
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final enabled = await const RecordingNotificationPermission()
              .request();
          if (!mounted) return;
          if (!enabled) _warnRecordingNotificationsDisabled();
        } on PlatformException catch (error) {
          debugPrint('Notification permission request failed: $error');
          if (!mounted) return;
          _warnRecordingNotificationsDisabled();
        } on MissingPluginException catch (error) {
          debugPrint('Notification permission is unavailable: $error');
          if (!mounted) return;
          _warnRecordingNotificationsDisabled();
        } on StateError catch (error) {
          debugPrint('Notification permission status unavailable: $error');
          if (!mounted) return;
          _warnRecordingNotificationsDisabled();
        }
      }
      final startedAt = DateTime.now();
      final store = _recordingStore;
      if (store != null) {
        await store.start(_activeAccountKey, startedAt);
        if (!mounted) return;
        _recordingBufferId = startedAt
            .toUtc()
            .microsecondsSinceEpoch
            .toString();
      }
      _recordingBackgroundNoticeShown = false;
      _stopWatchingFriend();
      final initialResort = _hasRecentGpsFix && _currentPosition != null
          ? _resortIndex?.nearest(_currentPosition!)
          : null;
      final initialPosition = _hasRecentGpsFix ? _currentPosition : null;
      setState(() {
        _recordingResort = null;
        _recordingZone = null;
        _sessionStartedAt = startedAt;
        _recordingRestoredSeconds = 0;
        _recordingStorageFailed = false;
        _selectedTab = 1;
        _isRecording = true;
        _sessionStopwatch
          ..reset()
          ..start();
        _currentSpeedKmh = 0;
        _maxSpeedKmh = 0;
        _elapsedSeconds = 0;
        _totalDistanceKm = 0;
        _verticalDropM = 0;
        _downhillDistanceKm = 0;
        _liftsTaken = 0;
        _uphillSegmentMeters = 0;
        _isUphill = false;
        _currentTrackPoints
          ..clear()
          ..addAll(initialPosition == null ? [] : [initialPosition]);
        _currentTrackSegments
          ..clear()
          ..addAll(
            initialPosition == null
                ? []
                : [
                    [initialPosition],
                  ],
          );
        _telemetryTrack.clear();
        _trackRevision++;
        _sessionRecording.start(startedAt);
      });
      _recordingWeatherGeneration++;
      _recordingWeather = null;
      if (initialResort != null) {
        _considerRecordingResort(initialResort);
        _telemetrySelection.followGps(initialResort);
        _syncTelemetryResort(retryNow: true);
      }
      _publishLiveMapSnapshot();

      unawaited(_ensureLocationTracking());
      _startSessionTimer();
      unawaited(_setLiveLocationSharingEnabled(true, automatic: true));
    } on Object catch (error, stack) {
      if (_isRecording) {
        _reportRecordingStorageError(error, stack);
      } else {
        debugPrint('Could not start recording: $error\n$stack');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not start local recording.')),
          );
        }
      }
    } finally {
      _recordingTransition = false;
      _recordingTransitionCompletion = null;
      transition.complete();
    }
  }

  Future<void> _celebrateTopSpeed(
    _SkiSession session,
    double? previousSpeedKmh,
  ) async {
    if (session.maxSpeedKmh <= 50.0) return;
    if (previousSpeedKmh == null) {
      try {
        await _accountLoadFuture;
      } on Object catch (error, stackTrace) {
        debugPrint('Could not load previous speed record: $error\n$stackTrace');
        return;
      }
      previousSpeedKmh = previousMaxSpeedForSession(
        loadedRecordSpeedKmh: _loadedBestMaxSpeedKmh,
        completedAt: session.completedAt,
        sessions: _sessions.map(
          (existing) => (
            completedAt: existing.completedAt,
            maxSpeedKmh: existing.maxSpeedKmh,
          ),
        ),
      );
    }
    if (!mounted ||
        _explicitSignOutInProgress ||
        _accountDeletionInProgress ||
        !isNewTopSpeedRecord(
          sessionMaxSpeedKmh: session.maxSpeedKmh,
          previousPersonalRecordSpeedKmh: previousSpeedKmh,
        )) {
      return;
    }
    await showTopSpeedCelebration(
      context,
      speedKmh: session.maxSpeedKmh,
      previousSpeedKmh: previousSpeedKmh,
    );
  }

  void _startSessionTimer() {
    _sessionTimer?.cancel();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isSessionPaused) return;
      if (_isAppInForeground && _selectedTab == 1) {
        setState(_advanceSessionClock);
      } else {
        _advanceSessionClock();
      }
      if (_elapsedSeconds > 0 && _elapsedSeconds % 10 == 0) {
        final id = _recordingBufferId;
        final elapsed = _elapsedSeconds;
        if (id != null) {
          _queueRecordingWrite((store) => store.checkpoint(id, elapsed));
        }
      }
    });
  }

  void _warnRecordingNotificationsDisabled() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Notifications are disabled. The recording notification may not appear.',
        ),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Settings',
          onPressed: () => unawaited(_openBackgroundLocationSettings()),
        ),
      ),
    );
  }

  Future<void> _enqueueStravaSession(_SkiSession session) async {
    try {
      await _stravaInitialization;
      if (!_strava.initialized) {
        if (_strava.autoUpload) {
          throw StateError(_strava.error ?? 'Strava is not available.');
        }
        return;
      }
      if (!_strava.autoUpload || _strava.tokens == null) return;
      var gpx = '';
      String? validationError;
      try {
        gpx = const GpxExporter().fromPoints(
          name: session.zoneName,
          points: session.historyPoints,
        );
      } on ArgumentError catch (error) {
        validationError =
            'Cannot upload without valid timestamped GPS points: $error';
      } on FormatException catch (error) {
        validationError = 'Could not export activity: $error';
      }
      await _strava.enqueue(
        sessionId: session.completedAt
            .toUtc()
            .microsecondsSinceEpoch
            .toString(),
        name: session.zoneName,
        gpx: gpx,
        validationError: validationError,
      );
    } on StateError catch (error) {
      _reportStravaActionError('Could not queue Strava upload', error);
    } on Exception catch (error) {
      _reportStravaActionError('Could not queue Strava upload', error);
    }
  }

  Future<void> _toggleSessionPause() async {
    if (!_isRecording || _recordingTransition) return;
    _recordingTransition = true;
    final transition = Completer<void>();
    _recordingTransitionCompletion = transition;
    try {
      if (_isSessionPaused && _recordingStorageFailed) {
        await _recordingWrites;
        final store = _recordingStore;
        final id = _recordingBufferId;
        if (store == null || id == null) {
          throw StateError('Recording storage is unavailable.');
        }
        await store.savePoints(
          id,
          _sessionRecording.snapshot(),
          _elapsedSeconds,
        );
        _recordingStorageFailed = false;
      }
      if (!mounted) return;
      setState(() {
        if (_isSessionPaused) {
          _sessionRecording.resume(DateTime.now());
          _sessionStopwatch.start();
          _startSessionTimer();
        } else {
          _sessionRecording.pause();
          _sessionStopwatch.stop();
          _advanceSessionClock();
          _isUphill = false;
          _uphillSegmentMeters = 0;
        }
      });
      if (_isSessionPaused) {
        final id = _recordingBufferId;
        final elapsed = _elapsedSeconds;
        if (id != null) {
          _queueRecordingWrite((store) => store.checkpoint(id, elapsed));
        }
      }
    } on Object catch (error, stack) {
      _reportRecordingStorageError(error, stack);
    } finally {
      _recordingTransition = false;
      _recordingTransitionCompletion = null;
      transition.complete();
    }
  }

  bool _isSignedInForLiveSharing() {
    try {
      return FirebaseAuth.instance.currentUser?.uid == widget.user.uid;
    } on FirebaseException catch (error) {
      debugPrint('Live sharing authentication unavailable: $error');
      return false;
    }
  }

  Future<void> _setLiveLocationSharingEnabled(
    bool enabled, {
    bool automatic = false,
  }) async {
    if (!mounted) return;
    final generation = ++_liveLocationChangeGeneration;
    if (enabled && !_isSignedInForLiveSharing()) {
      if (automatic) {
        debugPrint('Automatic live sharing skipped: account is not signed in.');
        unawaited(_setLiveLocationSharingEnabled(false, automatic: true));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sign in again to share live location.'),
          ),
        );
      }
      return;
    }
    _automaticLiveSharing = automatic;
    if (!enabled) {
      setState(() => _shareLiveLocationEnabled = false);
      _liveLocationHeartbeatTimer?.cancel();
      _incomingBumpTimer?.cancel();
      unawaited(_clearCloudLocation(silent: automatic));
      if (_shouldTrackLocation) {
        unawaited(_ensureLocationTracking());
      } else {
        _stopLocationTracking();
      }
    } else if (_shareLiveLocationEnabled) {
      return;
    }

    if (enabled && automatic) {
      // Session sharing is temporary; it is not a permanent manual opt-in.
      _enableLiveLocationSharing();
      return;
    }

    final savePreference = _liveLocationPreferenceWrites.then(
      (_) => _saveLiveLocationOptIn(enabled),
    );
    _liveLocationPreferenceWrites = savePreference.then<void>((_) {});
    final preferenceSaved = await savePreference;
    if (!mounted || generation != _liveLocationChangeGeneration) return;
    if (enabled && !preferenceSaved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save your sharing preference. Location sharing was not enabled.',
          ),
        ),
      );
      return;
    }
    if (enabled && !_isSignedInForLiveSharing()) {
      debugPrint('Live sharing skipped: the signed-in account changed.');
      final resetPreference = _liveLocationPreferenceWrites.then(
        (_) => _saveLiveLocationOptIn(false),
      );
      _liveLocationPreferenceWrites = resetPreference.then<void>((_) {});
      if (!await resetPreference) {
        debugPrint('Could not clear the live sharing preference.');
      }
      return;
    }
    if (enabled) {
      _enableLiveLocationSharing();
      return;
    }

    if (!preferenceSaved && mounted) {
      if (automatic) {
        debugPrint(
          'Live sharing is off, but its preference could not be saved.',
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sharing is off for now, but your preference could not be saved.',
            ),
          ),
        );
      }
    }
  }

  void _enableLiveLocationSharing() {
    setState(() {
      _shareLiveLocationEnabled = true;
      _liveLocationSyncError = false;
      _locationWatchPolicy.lastPublishedAt = null;
    });
    _startLiveLocationHeartbeat();
    unawaited(_ensureLocationTracking());
  }

  Future<bool> _saveLiveLocationOptIn(bool enabled) async {
    final preferences = await _accountStorage.openPreferences();
    if (preferences == null) return false;
    try {
      return await preferences
          .setBool(_liveLocationOptInPreferenceKey, enabled)
          .timeout(const Duration(seconds: 3));
    } on PlatformException catch (error) {
      debugPrint('Could not save live location preference: $error');
      return false;
    } on MissingPluginException catch (error) {
      debugPrint('Could not save live location preference: $error');
      return false;
    } on TimeoutException catch (error) {
      debugPrint('Could not save live location preference: $error');
      return false;
    }
  }

  Future<void> _saveBackgroundLocationPrompted() async {
    final preferences = await _accountStorage.openPreferences();
    if (preferences == null) return;
    try {
      await preferences.setBool(_backgroundLocationPromptPreferenceKey, true);
    } on PlatformException catch (error) {
      debugPrint('Could not save background permission prompt state: $error');
    }
  }

  void _startLiveLocationHeartbeat() {
    _liveLocationHeartbeatTimer?.cancel();
    unawaited(_refreshSharedLocation());
    _liveLocationHeartbeatTimer = Timer.periodic(const Duration(seconds: 5), (
      _,
    ) {
      if (_shareLiveLocationEnabled &&
          _locationWatchPolicy.isDueAt(DateTime.now())) {
        unawaited(_refreshSharedLocation());
      }
    });
  }

  void _updateIncomingWatches(Map<String, DateTime> watches) {
    final previous = _authorizedWatches;
    _incomingWatches = Map.of(watches);
    final authorized = {
      for (final entry in watches.entries)
        if (_friendIds.contains(entry.key)) entry.key: entry.value,
    };
    final now = DateTime.now();
    final newRequest = authorized.entries.any(
      (entry) =>
          entry.value.isAfter(now) &&
          (previous[entry.key] == null ||
              entry.value.isAfter(previous[entry.key]!)),
    );
    _authorizedWatches = authorized;
    _locationWatchPolicy.updateWatches(authorized);
    if (newRequest && _shareLiveLocationEnabled) {
      final elapsed = _lastIncomingBumpAt == null
          ? LocationWatchPolicy.requestCooldown
          : now.difference(_lastIncomingBumpAt!);
      _incomingBumpTimer?.cancel();
      _incomingBumpTimer = Timer(
        elapsed >= LocationWatchPolicy.requestCooldown
            ? Duration.zero
            : LocationWatchPolicy.requestCooldown - elapsed,
        () {
          if (!_shareLiveLocationEnabled ||
              !_locationWatchPolicy.isWatchedAt(DateTime.now())) {
            return;
          }
          _lastIncomingBumpAt = DateTime.now();
          unawaited(_refreshSharedLocation(force: true));
        },
      );
    }
  }

  Future<void> _refreshSharedLocation({bool force = false}) async {
    if (!_shareLiveLocationEnabled) return;
    if (_locationRefreshInProgress) {
      _pendingLocationBump |= force;
      return;
    }
    if (!force && !_locationWatchPolicy.isDueAt(DateTime.now())) return;
    if (!force &&
        _lastLocationAttemptAt != null &&
        DateTime.now().difference(_lastLocationAttemptAt!) <
            const Duration(seconds: 30)) {
      return;
    }
    _locationRefreshInProgress = true;
    _lastLocationAttemptAt = DateTime.now();
    try {
      final lastFix = _lastAcceptedGpsTimestamp;
      final fixAge = lastFix == null
          ? null
          : DateTime.now().difference(lastFix);
      if (_positionSubscription != null &&
          _hasRecentGpsFix &&
          _currentPosition != null &&
          fixAge != null &&
          !fixAge.isNegative &&
          fixAge <= const Duration(seconds: 5)) {
        await _publishCloudLocation(
          point: _currentPosition!,
          speedKmh: _currentSpeedKmh,
          altitudeM: _altitudeM,
          headingDegrees: _currentHeadingDegrees,
          force: force,
        );
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (_isAppInForeground && permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine ||
          (!_isAppInForeground && permission != LocationPermission.always)) {
        debugPrint('Location sharing paused: location permission unavailable.');
        if (mounted) {
          setState(() {
            _locationStatus = 'GPS permission required';
            _liveLocationSyncError = true;
          });
        }
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Device location services are off.');
      }
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
      if (!mounted || !_shareLiveLocationEnabled) return;
      _handlePosition(position);
      if ((_lastAcceptedGpsTimestamp?.isBefore(position.timestamp) ?? true) ||
          !_hasRecentGpsFix ||
          _currentPosition == null) {
        throw StateError('Could not obtain an accurate current GPS fix.');
      }
      await _publishCloudLocation(
        point: _currentPosition!,
        speedKmh: _currentSpeedKmh,
        altitudeM: _altitudeM,
        headingDegrees: _currentHeadingDegrees,
        force: force,
      );
    } on TimeoutException catch (error) {
      _reportLocationRefreshFailure(error);
    } on PlatformException catch (error) {
      _reportLocationRefreshFailure(error);
    } on MissingPluginException catch (error) {
      _reportLocationRefreshFailure(error);
    } on LocationServiceDisabledException catch (error) {
      _reportLocationRefreshFailure(error);
    } on PermissionDeniedException catch (error) {
      _reportLocationRefreshFailure(error);
    } on PositionUpdateException catch (error) {
      _reportLocationRefreshFailure(error);
    } on StateError catch (error) {
      _reportLocationRefreshFailure(error);
    } on UnsupportedError catch (error) {
      _reportLocationRefreshFailure(error);
    } finally {
      _locationRefreshInProgress = false;
      if (_pendingLocationBump &&
          mounted &&
          _shareLiveLocationEnabled &&
          _locationWatchPolicy.isWatchedAt(DateTime.now())) {
        _pendingLocationBump = false;
        unawaited(_refreshSharedLocation(force: true));
      } else {
        _pendingLocationBump = false;
      }
    }
  }

  void _reportLocationRefreshFailure(Object error) {
    debugPrint('Location sharing refresh failed: $error');
    if (mounted) {
      setState(() {
        _locationStatus = 'GPS unavailable';
        _liveLocationSyncError = true;
      });
    }
  }

  void _advanceSessionClock() {
    _elapsedSeconds =
        _recordingRestoredSeconds + _sessionStopwatch.elapsed.inSeconds;
  }

  Future<void> _fetchRecordingWeather(_SkiZone zone, int generation) async {
    try {
      final weather = await const WeatherService().fetch(
        zone.weatherPoint.latitude,
        zone.weatherPoint.longitude,
        elevationM: zone.weatherElevationM,
      );
      if (mounted &&
          _isRecording &&
          generation == _recordingWeatherGeneration) {
        _recordingWeather = weather;
      }
    } on Exception catch (error) {
      debugPrint('Session weather unavailable: $error');
    }
  }

  Future<void> _refreshBattery() async {
    try {
      if (kIsWeb &&
          await _battery.batteryState.timeout(const Duration(seconds: 5)) ==
              BatteryState.unknown) {
        if (mounted) _batteryPercentNotifier.value = null;
        return;
      }
      final level = await _battery.batteryLevel.timeout(
        const Duration(seconds: 5),
      );
      if (mounted) {
        _batteryPercentNotifier.value = level >= 0 && level <= 100
            ? level
            : null;
      }
    } on PlatformException catch (error) {
      debugPrint('Battery unavailable: $error');
      if (mounted) _batteryPercentNotifier.value = null;
    } on MissingPluginException catch (error) {
      debugPrint('Battery unavailable: $error');
      if (mounted) _batteryPercentNotifier.value = null;
    } on TimeoutException catch (error) {
      debugPrint('Battery unavailable: $error');
      if (mounted) _batteryPercentNotifier.value = null;
    } on UnsupportedError catch (error) {
      debugPrint('Battery unavailable: $error');
      if (mounted) _batteryPercentNotifier.value = null;
    }
  }

  Future<void> _ensureLocationTracking() async {
    if (!_shouldTrackLocation) {
      _stopLocationTracking();
      return;
    }

    final profile = locationStreamProfile(
      recording: _isRecording,
      highAccuracyWhenIdle: _selectedZone.id == 'bucharest_test',
    );
    final shouldRequestBackgroundPermission =
        defaultTargetPlatform == TargetPlatform.android &&
        _shareLiveLocationEnabled &&
        !_hasBackgroundLocationPermission &&
        !_backgroundLocationPermissionPrompted;
    if (_locationRequestStarted &&
        _locationRequestProfile == profile &&
        !shouldRequestBackgroundPermission) {
      return;
    }

    _locationRetryTimer?.cancel();
    final generation = ++_locationRequestGeneration;
    _locationRequestStarted = true;
    _locationRequestProfile = profile;

    final previousSubscription = _positionSubscription;
    _positionSubscription = null;
    if (previousSubscription != null) {
      await previousSubscription.cancel();
      if (!mounted || generation != _locationRequestGeneration) return;
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted || generation != _locationRequestGeneration) return;
      if (!serviceEnabled) {
        _locationRequestStarted = false;
        _locationRequestProfile = null;
        _updateLocationState(() => _locationStatus = 'GPS unavailable');
        debugPrint('Location setup stopped: device location services are off.');
        _scheduleLocationRetry();
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (!mounted || generation != _locationRequestGeneration) return;
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine ||
          (defaultTargetPlatform == TargetPlatform.android &&
              _shareLiveLocationEnabled &&
              permission == LocationPermission.whileInUse &&
              !_backgroundLocationPermissionPrompted)) {
        if (defaultTargetPlatform == TargetPlatform.android &&
            _shareLiveLocationEnabled &&
            permission == LocationPermission.whileInUse) {
          _backgroundLocationPermissionPrompted = true;
          await _saveBackgroundLocationPrompted();
          if (!mounted || generation != _locationRequestGeneration) return;
        }
        permission = await Geolocator.requestPermission();
      }
      if (!mounted || generation != _locationRequestGeneration) return;
      if (defaultTargetPlatform == TargetPlatform.android) {
        _hasBackgroundLocationPermission =
            permission == LocationPermission.always;
        if (_shareLiveLocationEnabled &&
            permission == LocationPermission.whileInUse) {
          _backgroundLocationPermissionPrompted = true;
          await _saveBackgroundLocationPrompted();
          if (!mounted || generation != _locationRequestGeneration) return;
        }
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        _locationRequestStarted = false;
        _locationRequestProfile = null;
        _updateLocationState(
          () => _locationStatus =
              permission == LocationPermission.deniedForever ||
                  permission == LocationPermission.unableToDetermine
              ? 'GPS permission required'
              : 'GPS permission denied',
        );
        debugPrint('Location setup stopped: permission is $permission.');
        return;
      }

      if (defaultTargetPlatform == TargetPlatform.android &&
          _isRecording &&
          permission == LocationPermission.whileInUse &&
          !_recordingBackgroundNoticeShown) {
        _recordingBackgroundNoticeShown = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'For background location access, choose "Allow all the time" in Android settings.',
            ),
            duration: const Duration(seconds: 12),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => unawaited(_openBackgroundLocationSettings()),
            ),
          ),
        );
      }

      _updateLocationState(() {
        _locationStatus = 'GPS WAIT';
      });
      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: _locationSettings(
              highAccuracy: profile.highAccuracy,
            ),
          ).listen(
            (position) {
              if (generation == _locationRequestGeneration &&
                  _shouldTrackLocation) {
                _locationRetryAttempt = 0;
                _handlePosition(position);
              }
            },
            onError: (Object error) {
              if (generation == _locationRequestGeneration) {
                _handleLocationStreamError(error);
              }
            },
            onDone: () {
              if (generation == _locationRequestGeneration &&
                  _shouldTrackLocation) {
                _handleLocationStreamError(
                  StateError('Location stream ended unexpectedly.'),
                );
              }
            },
          );
      _gpsFallbackTimer = Timer(const Duration(seconds: 15), () {
        if (!_hasRealGpsFix && _shouldTrackLocation) {
          _updateLocationState(() => _locationStatus = 'GPS unavailable');
        }
      });
    } catch (error) {
      if (!mounted || generation != _locationRequestGeneration) return;
      _locationRequestStarted = false;
      _locationRequestProfile = null;
      debugPrint('Location setup failed: $error');
      _updateLocationState(() => _locationStatus = 'GPS unavailable');
      _scheduleLocationRetry();
    }
  }

  LocationSettings _locationSettings({required bool highAccuracy}) {
    final accuracy = _isRecording
        ? LocationAccuracy.bestForNavigation
        : highAccuracy
        ? LocationAccuracy.high
        : LocationAccuracy.low;
    final distanceFilter = highAccuracy ? 4 : 25;

    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        intervalDuration: Duration(seconds: highAccuracy ? 1 : 20),
        foregroundNotificationConfig: _isRecording
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Ski location tracking active',
                notificationText:
                    'Location updates continue while the screen is locked.',
                notificationChannelName: 'Live Location Sharing',
                enableWakeLock: true,
                setOngoing: true,
                color: _champagne,
              )
            : null,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: accuracy,
        activityType: ActivityType.fitness,
        distanceFilter: distanceFilter,
        pauseLocationUpdatesAutomatically: !highAccuracy,
      );
    }
    return LocationSettings(accuracy: accuracy, distanceFilter: distanceFilter);
  }

  Future<void> _refreshBackgroundLocationPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (!mounted) return;
      final hasPermission = permission == LocationPermission.always;
      if (_hasBackgroundLocationPermission != hasPermission) {
        setState(() => _hasBackgroundLocationPermission = hasPermission);
      }
    } catch (error) {
      debugPrint('Background location permission check failed: $error');
    }
  }

  Future<void> _openBackgroundLocationSettings() async {
    try {
      final opened = await Geolocator.openAppSettings();
      if (!opened) debugPrint('Could not open location permission settings.');
    } catch (error) {
      debugPrint('Could not open location permission settings: $error');
    }
  }

  void _stopLocationTracking() {
    _locationRequestGeneration++;
    _locationRequestStarted = false;
    _locationRequestProfile = null;
    _locationRetryTimer?.cancel();
    _locationRetryAttempt = 0;
    _gpsFallbackTimer?.cancel();
    final subscription = _positionSubscription;
    _positionSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _handlePosition(Position position) {
    final point = LatLng(position.latitude, position.longitude);
    final previousPosition = _currentPosition;
    final previousTimestamp = _lastAcceptedGpsTimestamp;
    final assessment = assessGpsFix(
      point: point,
      timestamp: position.timestamp,
      accuracyMeters: position.accuracy,
      previousPoint: previousPosition,
      previousTimestamp: _lastTrackAnchorTimestamp,
      previousFixTimestamp: previousTimestamp,
      previousAnchorAccuracyMeters: _lastTrackAnchorAccuracyM,
    );
    if (!assessment.accepted) return;

    final mapIndex = _resortIndex;
    if (mapIndex != null && !_mapResortSelection.manuallyMoved) {
      final previousMapResort = _mapResortSelection.active?.id;
      _mapResortSelection.observeGps(mapIndex, point);
      if (previousMapResort != _mapResortSelection.active?.id) {
        _scheduleResortViewportUpdate();
      }
    }
    _updateGpsResort(point);
    final nearbyResort = _resortIndex?.nearest(point);
    if (_resortIndex != null) {
      _telemetrySelection.observeGps(nearbyResort);
      _syncTelemetryResort();
    }

    final recordSample =
        _isRecording && _sessionRecording.acceptsSample(position.timestamp);
    if (recordSample && nearbyResort != null) {
      _considerRecordingResort(nearbyResort);
    }
    final resumeAnchor = recordSample && _sessionRecording.needsResumeAnchor;
    _gpsFallbackTimer?.cancel();
    final altitudeM = position.altitude.isFinite ? position.altitude : null;
    final headingDegrees = position.heading.isFinite
        ? position.heading
        : _currentHeadingDegrees;
    _lastAcceptedGpsTimestamp = position.timestamp;
    _lastAcceptedGpsAccuracyM = position.accuracy;
    if (!assessment.isStationary) {
      _lastTrackAnchorTimestamp = position.timestamp;
      _lastTrackAnchorAccuracyM = position.accuracy;
    }
    if (assessment.isStationary) {
      if (resumeAnchor) {
        _recordPosition(
          isRecording: true,
          position: position,
          altitudeM: altitudeM,
          speedKmh: 0,
          startsNewSegment: true,
        );
      }
      _applyLiveLocationSample(
        point: previousPosition!,
        speedKmh: 0,
        altitudeM: null,
        headingDegrees: headingDegrees,
        startsNewTrackSegment: resumeAnchor,
        recordSample: recordSample,
      );
      return;
    }

    if (previousPosition == null ||
        assessment.startsNewSegment ||
        assessment.movementMeters > 0 ||
        resumeAnchor) {
      _recordPosition(
        isRecording: recordSample,
        position: position,
        altitudeM: altitudeM,
        speedKmh: assessment.speedKmh,
        startsNewSegment: assessment.startsNewSegment || resumeAnchor,
      );
    }
    _applyLiveLocationSample(
      point: point,
      speedKmh: assessment.speedKmh,
      altitudeM: altitudeM,
      headingDegrees: headingDegrees,
      startsNewTrackSegment: assessment.startsNewSegment || resumeAnchor,
      recordSample: recordSample,
    );
  }

  void _recordPosition({
    required bool isRecording,
    required Position position,
    required double? altitudeM,
    required double speedKmh,
    bool startsNewSegment = false,
  }) {
    final point = _sessionRecording.record(
      isRecording: isRecording,
      position: position,
      altitudeM: altitudeM,
      speedKmh: speedKmh,
      startsNewSegment: startsNewSegment,
    );
    if (point != null) _telemetryTrack.add(point);
    final id = _recordingBufferId;
    if (point != null && id != null) {
      final elapsed =
          _recordingRestoredSeconds + _sessionStopwatch.elapsed.inSeconds;
      _queueRecordingWrite((store) => store.append(id, point, elapsed));
    }
  }

  void _handleLocationStreamError(Object error) {
    final subscription = _positionSubscription;
    _positionSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    _locationRequestStarted = false;
    _locationRequestProfile = null;
    _gpsFallbackTimer?.cancel();
    debugPrint('Location stream failed: $error');
    _updateLocationState(() {
      _hasRealGpsFix = false;
      _locationStatus = 'GPS unavailable';
    });
    _scheduleLocationRetry();
  }

  void _scheduleLocationRetry() {
    if (_isRecording && mounted) {
      final delay = locationRetryDelay(_locationRetryAttempt);
      _locationRetryAttempt = math.min(_locationRetryAttempt + 1, 4);
      _locationRetryTimer?.cancel();
      _locationRetryTimer = Timer(delay, () {
        if (mounted && _isRecording) unawaited(_ensureLocationTracking());
      });
    }
  }

  void _retryLiveGps() {
    _stopLocationTracking();
    unawaited(_ensureLocationTracking());
  }

  void _applyLiveLocationSample({
    required LatLng point,
    required double speedKmh,
    required double? altitudeM,
    required double headingDegrees,
    bool startsNewTrackSegment = false,
    required bool recordSample,
  }) {
    if (!mounted) return;
    final previousPosition = _currentPosition;
    final previousAltitudeM = _lastAltitudeM;
    final movementMeters = previousPosition == null || startsNewTrackSegment
        ? 0.0
        : const Distance().as(LengthUnit.Meter, previousPosition, point);

    _updateLocationState(() {
      _currentPosition = point;
      _hasRealGpsFix = true;
      _locationStatus = 'LIVE GPS';
      _currentSpeedKmh = speedKmh;
      _currentHeadingDegrees = headingDegrees;
      if (altitudeM != null) _altitudeM = altitudeM.round();

      if (recordSample) {
        if (_currentTrackSegments.isEmpty || startsNewTrackSegment) {
          _currentTrackSegments.add([point]);
          _currentTrackPoints.add(point);
          _trackRevision++;
        } else if (movementMeters > 0) {
          _totalDistanceKm += movementMeters / 1000;
          if (altitudeM != null && previousAltitudeM != null) {
            final elevationChange = altitudeM - previousAltitudeM;
            if (elevationChange >= 3) {
              _uphillSegmentMeters += elevationChange.round();
              _isUphill = true;
            } else if (elevationChange <= -3) {
              if (_isUphill && _uphillSegmentMeters >= 45) _liftsTaken++;
              _isUphill = false;
              _uphillSegmentMeters = 0;
              _verticalDropM += (-elevationChange).round();
              _downhillDistanceKm += movementMeters / 1000;
            } else if (speedKmh > 2) {
              _downhillDistanceKm += movementMeters / 1000;
            }
          } else if (speedKmh > 2) {
            _downhillDistanceKm += movementMeters / 1000;
          }
          _currentTrackSegments.last.add(point);
          _currentTrackPoints.add(point);
          _trackRevision++;
        }

        if (_currentSpeedKmh > _maxSpeedKmh) {
          _maxSpeedKmh = _currentSpeedKmh;
        }
      }

      if (altitudeM != null) _lastAltitudeM = altitudeM;
    });
  }

  Future<void> _publishCloudLocation({
    required LatLng point,
    required double speedKmh,
    required int altitudeM,
    required double headingDegrees,
    bool force = false,
  }) async {
    if (!_shareLiveLocationEnabled || !_hasRecentGpsFix) return;
    final now = DateTime.now();
    if (!force && !_locationWatchPolicy.isDueAt(now)) return;

    final today = _SessionDataService.calculateDailyStats(_sessions, now);
    final currentStats = <String, Object?>{
      'dateKey': _dateKey(now),
      'downhillDistanceKm':
          today.downhillDistanceKm + (_isRecording ? _downhillDistanceKm : 0),
      'verticalDropM':
          today.verticalDropM + (_isRecording ? _verticalDropM : 0),
      'maxSpeedKmh': math.max(
        today.maxSpeedKmh,
        _isRecording ? _maxSpeedKmh : 0,
      ),
    };
    final generation = _liveLocationChangeGeneration;
    final silent = _automaticLiveSharing;
    final write = _presenceWrites.dispatch(() async {
      try {
        await _repository.publishLocation(
          uid: widget.user.uid,
          latitude: point.latitude,
          longitude: point.longitude,
          speedKmh: speedKmh,
          altitudeM: altitudeM,
          headingDegrees: headingDegrees,
          todayStats: currentStats,
        );
        if (generation == _liveLocationChangeGeneration &&
            _shareLiveLocationEnabled) {
          _locationWatchPolicy.lastPublishedAt = DateTime.now();
          _lastLocationAttemptAt = null;
          if (mounted && _liveLocationSyncError) {
            setState(() => _liveLocationSyncError = false);
          }
        }
      } on FirebaseException catch (error) {
        _reportPresenceWriteFailure(
          'share live location',
          error,
          generation,
          silent,
        );
      } on PlatformException catch (error) {
        _reportPresenceWriteFailure(
          'share live location',
          error,
          generation,
          silent,
        );
      } on MissingPluginException catch (error) {
        _reportPresenceWriteFailure(
          'share live location',
          error,
          generation,
          silent,
        );
      } on TimeoutException catch (error) {
        _reportPresenceWriteFailure(
          'share live location',
          error,
          generation,
          silent,
        );
      }
    });
    await write;
  }

  Future<void> _clearCloudLocation({bool silent = false}) async {
    _locationWatchPolicy.lastPublishedAt = null;
    if (_shareLiveLocationEnabled) return;
    final generation = _liveLocationChangeGeneration;
    final clearLocation = _presenceWrites.dispatch(() async {
      try {
        await _repository.clearLocation(widget.user.uid);
        if (mounted &&
            generation == _liveLocationChangeGeneration &&
            _liveLocationSyncError) {
          setState(() => _liveLocationSyncError = false);
        }
      } on FirebaseException catch (error) {
        _reportPresenceWriteFailure(
          'stop location sharing',
          error,
          generation,
          silent,
        );
      } on PlatformException catch (error) {
        _reportPresenceWriteFailure(
          'stop location sharing',
          error,
          generation,
          silent,
        );
      } on MissingPluginException catch (error) {
        _reportPresenceWriteFailure(
          'stop location sharing',
          error,
          generation,
          silent,
        );
      } on TimeoutException catch (error) {
        _reportPresenceWriteFailure(
          'stop location sharing',
          error,
          generation,
          silent,
        );
      }
    });
    await clearLocation;
  }

  void _reportPresenceWriteFailure(
    String operation,
    Object error,
    int generation,
    bool silent,
  ) {
    if (silent || !mounted || generation != _liveLocationChangeGeneration) {
      debugPrint('Firebase $operation failed: $error');
      if (mounted && generation == _liveLocationChangeGeneration) {
        setState(() => _liveLocationSyncError = true);
      }
      return;
    }
    setState(() => _liveLocationSyncError = true);
    _reportCloudError(operation, error);
  }

  Future<void> _signOut() async {
    try {
      _explicitSignOutInProgress = true;
      debugPrint('Explicit sign-out requested from the account UI.');
      await _accountLoadFuture;
      if (_isRecording) {
        await _toggleRecording();
        if (_isRecording) {
          throw StateError('The recording could not be saved locally.');
        }
      }
      _liveLocationChangeGeneration++;
      _shareLiveLocationEnabled = false;
      _liveLocationHeartbeatTimer?.cancel();
      _stopWatchingFriend();
      await _watchWriteQueue;
      await _persistCurrentAccount();
      await _clearCloudLocation();
      debugPrint(
        'Calling FirebaseAuth.signOut after account save; '
        'signedIn=${FirebaseAuth.instance.currentUser != null}.',
      );
      await GoogleAuthService.signOut();
    } on StateError catch (error) {
      debugPrint('Sign out failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on FirebaseAuthException catch (error) {
      debugPrint('Sign out failed (${error.code}): ${error.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sign out. Please try again.'),
          ),
        );
      }
    } finally {
      _explicitSignOutInProgress = false;
    }
  }

  Widget _buildAccountTab() {
    final season = _currentSeasonSummary();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 140),
      children: [
        const Text(
          'ME',
          style: TextStyle(
            color: _champagne,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'PERSONAL RECORDS',
          style: TextStyle(
            color: _ivory,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 9),
        GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.65,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _PersonalRecordTile(
              icon: Icons.bolt,
              label: 'MAX SPEED',
              value:
                  '${_personalRecords.bestMaxSpeedKmh.toStringAsFixed(1)} km/h',
            ),
            _PersonalRecordTile(
              icon: Icons.route,
              label: 'LONGEST RUN',
              value:
                  '${_personalRecords.longestRunDistanceKm.toStringAsFixed(2)} km',
            ),
            _PersonalRecordTile(
              icon: Icons.south_east,
              label: 'BIGGEST VERTICAL DAY',
              value: '${_personalRecords.greatestVerticalDropM} m',
            ),
            _PersonalRecordTile(
              icon: Icons.landscape_outlined,
              label: 'SEASON VERTICAL · RUNS',
              value: '${season.verticalMeters} m · ${season.runs}',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xBE1B2845), Color(0xC40B0E1A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: _champagne.withValues(alpha: 0.16),
                foregroundColor: _champagne,
                child: const Icon(Icons.person_outline),
              ),
              title: Text(
                _profileUsername,
                style: const TextStyle(
                  color: _ivory,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '${widget.user.email ?? ''}\n${KrvrRank.forCount(_qualifyingActivityCount).label}',
                style: const TextStyle(color: _mutedSlate),
              ),
              trailing: const Icon(Icons.chevron_right, color: _champagne),
              onTap: _accountDeletionInProgress || _accountDeletionBusy
                  ? null
                  : _showMyAccount,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: _slatePanel.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.logout, color: _mutedSlate),
              title: const Text('Sign out', style: TextStyle(color: _ivory)),
              trailing: const Icon(Icons.chevron_right, color: _mutedSlate),
              onTap: _accountDeletionBusy ? null : _signOut,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF21191A),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.32)),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Delete Account',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: const Text(
                'Permanently remove your account and accessible data',
                style: TextStyle(color: _mutedSlate, fontSize: 11),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: Colors.redAccent,
              ),
              onTap: _accountDeletionBusy ? null : _deleteAccount,
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Deleting your account removes your accessible data. Friend references and sent invitations stored under other accounts cannot be removed by this app.',
            style: TextStyle(color: _mutedSlate, fontSize: 11, height: 1.4),
          ),
        ),
      ],
    );
  }

  Future<void> _runStravaAction(Future<void> Function() action) async {
    try {
      await action();
    } on StateError catch (error) {
      _reportStravaActionError('Strava', error);
    } on Exception catch (error) {
      _reportStravaActionError('Strava', error);
    }
  }

  void _reportStravaActionError(String action, Object error) {
    debugPrint('$action failed: $error');
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$action: $error')));
    }
  }

  Future<void> _retryStravaUpload(String sessionId, StravaUpload item) async {
    if (item.error == stravaUploadOutcomeUnknown) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Check Strava first'),
          content: const Text(
            'The previous upload may already have succeeded. Check Strava before retrying to avoid a duplicate.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retry anyway'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _runStravaAction(() => _strava.retry(sessionId));
  }

  Future<void> _deleteAccount() async {
    if (_accountDeletionBusy) return;
    final controller = TextEditingController();
    var passwordVisible = false;
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _slatePanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.4)),
        ),
        title: const Text('Delete Account?', style: TextStyle(color: _ivory)),
        content: StatefulBuilder(
          builder: (context, setDialogState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Your accessible account data and login will be deleted. Friend references and sent invitations in other accounts may remain. This cannot be undone. Enter your password to continue.',
                  style: TextStyle(color: _mutedSlate),
                ),
                TextField(
                  controller: controller,
                  obscureText: !passwordVisible,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(color: _ivory),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    labelStyle: const TextStyle(color: _mutedSlate),
                    enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: _mutedSlate),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: _champagne),
                    ),
                    suffixIcon: IconButton(
                      tooltip: passwordVisible
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: () => setDialogState(
                        () => passwordVisible = !passwordVisible,
                      ),
                      icon: Icon(
                        passwordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: _mutedSlate,
                        semanticLabel: passwordVisible
                            ? 'Hide password'
                            : 'Show password',
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: _mutedSlate),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || !mounted) return;
    setState(() => _accountDeletionBusy = true);
    try {
      await _accountLoadFuture;
      final email = widget.user.email;
      if (email == null || email.isEmpty) {
        throw StateError(
          'This account has no email address for reauthentication.',
        );
      }
      await widget.user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
      if (!mounted) return;
      setState(() {
        _accountDeletionInProgress = true;
        _selectedTab = 0;
        _selectedHomeSection = _HomeSection.me;
      });
      _sessionTimer?.cancel();
      _sessionStopwatch.stop();
      _sessionRecording.stop();
      _isRecording = false;
      _liveLocationChangeGeneration++;
      _shareLiveLocationEnabled = false;
      _liveLocationHeartbeatTimer?.cancel();
      _stopWatchingFriend();
      _stopLocationTracking();
      await _recordingBufferReady;
      if (_supportsRecordingBuffer && _recordingStore == null) {
        throw StateError('Local recording storage is unavailable.');
      }
      await _recordingWrites;
      await _recordingStore?.clearAccount(_activeAccountKey);
      await _stravaInitialization;
      await _strava.clearAccountData();
      await _watchWriteQueue;
      await _presenceWrites.pending;
      await _accountStorage.clearAccount(
        _activeAccountKey,
        preferenceKeys: [
          _liveLocationOptInPreferenceKey,
          _backgroundLocationPromptPreferenceKey,
        ],
      );
      await _repository.deleteOwnedData(widget.user.uid);
      await widget.user.delete();
    } on Object catch (error, stackTrace) {
      debugPrint('Account deletion failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Account deletion incomplete: $error. Retry or sign out; some data may already have been deleted.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _accountDeletionBusy = false);
    }
  }

  void _updateLocationState(
    VoidCallback update, {
    bool publishMapSnapshot = true,
  }) {
    if (!mounted) return;
    if (_isAppInForeground && (_selectedTab == 0 || _selectedTab == 1)) {
      setState(update);
    } else {
      update();
    }
    if (publishMapSnapshot && _isAppInForeground) _publishLiveMapSnapshot();
  }

  void _publishLiveMapSnapshot() {
    final previous = _liveMapSnapshot.value;
    final accuracyM = _hasRealGpsFix ? _lastAcceptedGpsAccuracyM : null;
    if (previous.position == _currentPosition &&
        previous.accuracyM == accuracyM &&
        previous.locationStatus == _locationStatus &&
        previous.hasRealGpsFix == _hasRealGpsFix &&
        previous.trackRevision == _trackRevision) {
      return;
    }
    _liveMapSnapshot.value = _LiveMapSnapshot(
      position: _currentPosition,
      accuracyM: accuracyM,
      trackSegments: _currentTrackSegments,
      telemetryTrackSegments: _telemetryTrack.segments,
      trackRevision: _trackRevision,
      locationStatus: _locationStatus,
      hasRealGpsFix: _hasRealGpsFix,
    );
  }

  @override
  void dispose() {
    _resetMapFeatureSelection();
    WidgetsBinding.instance.removeObserver(this);
    _strava.dispose();
    _stopWatchingFriend();
    unawaited(_locationWatchSubscription?.cancel());
    unawaited(_authStateSubscription?.cancel());
    _sessionTimer?.cancel();
    _sessionStopwatch.stop();
    final recordingStore = _recordingStore;
    if (recordingStore != null) {
      final transition =
          _recordingTransitionCompletion?.future ?? Future<void>.value();
      unawaited(
        transition
            .then((_) => _recordingWrites)
            .then((_) => recordingStore.close())
            .catchError((Object error, StackTrace stack) {
              debugPrint('Could not close recording storage: $error\n$stack');
            }),
      );
    }
    _homeWeatherTimer?.cancel();
    _batteryTimer?.cancel();
    unawaited(_batterySubscription?.cancel());
    _mapLibreLoadTimeout?.cancel();
    _mapboxTerrainDiagnosticTimer?.cancel();
    _mapLibreLiveUpdateTimer?.cancel();
    _friendCameraQueue.dispose();
    _resetMapboxGestures();
    _mapInteractionGate.dispose();
    _friendProjectionTimer?.cancel();
    _fallbackFollowAnimation?.dispose();
    _resortViewportTimer?.cancel();
    _resortData.dispose();
    _friendPresenceExpiryTimer?.cancel();
    _liveLocationHeartbeatTimer?.cancel();
    _incomingBumpTimer?.cancel();
    _stopLocationTracking();
    unawaited(_friendLinksSubscription?.cancel());
    unawaited(_incomingFriendInvitesSubscription?.cancel());
    for (final subscription in _friendProfileSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    for (final subscription in _friendGrantSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    for (final subscription in _friendPhotoSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    for (final subscription in _friendPresenceSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    _mapLibreStyleReady = false;
    _mapLibreSourceIds.clear();
    _selectedSkiCategory.dispose();
    _favoriteResortIds.dispose();
    _liveMapSnapshot.dispose();
    _navigationPlanNotifier.dispose();
    _friendMarkersNotifier.dispose();
    _selectedFriendNotifier.dispose();
    _selectedFriendPinNotifier.dispose();
    _watchRequestFailed.dispose();
    _selectedFriendMapboxOffset.dispose();
    _cloudSyncStatusNotifier.dispose();
    _batteryPercentNotifier.dispose();
    _selectedTabNotifier.dispose();
    _updateController.dispose();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String _formatSessionDate(DateTime dateTime) {
    final date = dateTime.toLocal();
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} ${_months[date.month - 1]} ${date.year} • $hour:$minute';
  }

  _SkiSession _matchSessionResort(_SkiSession session) {
    final points = session.historyPoints.isNotEmpty
        ? session.historyPoints.map((point) => point.position).toList()
        : session.trackPoints;
    final resort = _resortIndex?.matchTrack(points);
    return resort == null ? session : session.withResort(resort);
  }

  void _showSessionDetail(_SkiSession session, {bool allowDelete = true}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) => _SessionDetailSheet(
        session: session,
        onDelete: () => _deleteSession(session),
        allowDelete: allowDelete,
      ),
    );
  }

  Future<void> _deleteSession(_SkiSession session) async {
    try {
      await _recordingBufferReady;
      if (_supportsRecordingBuffer && _recordingStore == null) {
        throw StateError('Local recording storage is unavailable.');
      }
      await _stravaInitialization;
      await _strava.discardSession(
        session.completedAt.toUtc().microsecondsSinceEpoch.toString(),
      );
      final startedAt = session.startedAt;
      if (startedAt != null) {
        await _recordingStore?.delete(
          startedAt.toUtc().microsecondsSinceEpoch.toString(),
          _activeAccountKey,
        );
      }
    } on StateError catch (error) {
      _reportStravaActionError('Could not delete session', error);
      return;
    } on Exception catch (error) {
      _reportStravaActionError('Could not delete session', error);
      return;
    }
    if (!mounted) return;
    setState(() {
      _sessions.removeWhere(
        (savedSession) =>
            savedSession.completedAt.isAtSameMomentAs(session.completedAt),
      );
      _personalRecords = _PersonalRecords.empty;
      _refreshAccountAggregates();
    });
    unawaited(_persistCurrentAccount());
  }

  Future<_AccountProfile> _editAccountProfile() async {
    await _accountLoadFuture;
    if (!mounted) {
      return _AccountProfile(
        username: _profileUsername,
        avatarIndex: _profileAvatarIndex,
        photoBytes: _profilePhotoBytes,
        birthDate: _profileBirthDate,
      );
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AccountEditorSheet(
        username: _profileUsername,
        avatarIndex: _profileAvatarIndex,
        photoBytes: _profilePhotoBytes,
        birthDate: _profileBirthDate,
        onSave: _saveAccountProfile,
      ),
    );
    return _AccountProfile(
      username: _profileUsername,
      avatarIndex: _profileAvatarIndex,
      photoBytes: _profilePhotoBytes,
      birthDate: _profileBirthDate,
    );
  }

  Future<void> _checkForUpdates({bool manual = false}) async {
    if (!mounted) return;
    if (_updateController.isDownloading) {
      if (manual) {
        await _showUpdateDialog(
          _updateController.release!,
          _updateController.currentVersion!,
        );
      }
      return;
    }
    if (_isCheckingForUpdates) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('An update check is already running.')),
        );
      }
      return;
    }
    _isCheckingForUpdates = true;
    if (manual) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checking GitHub for updates...')),
      );
    }
    try {
      final preferences = await _accountStorage.openPreferences();
      if (!mounted) return;

      final now = DateTime.now();
      final storedCheckMillis = preferences?.getInt(
        'github_update_last_check_ms',
      );
      final storedCheckAt = storedCheckMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(storedCheckMillis);
      final storedAttemptMillis = preferences?.getInt(
        'github_update_last_attempt_ms',
      );
      final storedAttemptAt = storedAttemptMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(storedAttemptMillis);
      final lastCheckAt = _lastUpdateCheckAt == null
          ? storedCheckAt
          : storedCheckAt == null || _lastUpdateCheckAt!.isAfter(storedCheckAt)
          ? _lastUpdateCheckAt
          : storedCheckAt;
      final lastAttemptAt = _lastUpdateAttemptAt == null
          ? storedAttemptAt
          : storedAttemptAt == null ||
                _lastUpdateAttemptAt!.isAfter(storedAttemptAt)
          ? _lastUpdateAttemptAt
          : storedAttemptAt;
      if (!manual &&
          lastCheckAt != null &&
          now.difference(lastCheckAt) < _updateCheckCooldown) {
        return;
      }

      if (!manual &&
          lastAttemptAt != null &&
          now.difference(lastAttemptAt) < _updateCheckRetryCooldown) {
        return;
      }

      _lastUpdateAttemptAt = now;
      try {
        await preferences?.setInt(
          'github_update_last_attempt_ms',
          now.millisecondsSinceEpoch,
        );
      } on PlatformException catch (error) {
        debugPrint('Could not persist update-check attempt: $error');
      }

      final packageInfo = await PackageInfo.fromPlatform();
      final release = await _githubUpdateService.fetchLatestRelease();
      if (!mounted) return;
      _lastUpdateCheckAt = DateTime.now();
      try {
        await preferences?.setInt(
          'github_update_last_check_ms',
          _lastUpdateCheckAt!.millisecondsSinceEpoch,
        );
      } on PlatformException catch (error) {
        debugPrint('Could not persist update-check time: $error');
      }
      if (!mounted) return;
      final status = GitHubUpdateService.evaluateUpdate(
        release: release,
        currentVersion: packageInfo.version,
        currentBuildNumber: packageInfo.buildNumber,
      );
      if (status != GitHubUpdateStatus.available) {
        if (manual ||
            (status == GitHubUpdateStatus.incompatibleBuild &&
                _isAppInForeground)) {
          final message = switch (status) {
            GitHubUpdateStatus.noRelease =>
              'No published GitHub release found.',
            GitHubUpdateStatus.upToDate =>
              'You are up to date (v${packageInfo.version}+${packageInfo.buildNumber}).',
            GitHubUpdateStatus.incompatibleBuild => 'The newer release has an incompatible build number and cannot update this installation.',
            GitHubUpdateStatus.available => throw StateError(
              'An available update must be shown in the update dialog.',
            ),
          };
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
        return;
      }

      if (!manual && !_isAppInForeground) return;
      final availableRelease = release!;
      final promptKey =
          '${availableRelease.tagName}|${availableRelease.hasApk ? 'apk' : 'no-apk'}';
      final lastPromptedKey = preferences?.getString(
        'github_update_last_prompted_tag',
      );
      if (!manual &&
          (lastPromptedKey == promptKey ||
              _lastUpdatePromptedKey == promptKey)) {
        return;
      }
      if (!manual) {
        _lastUpdatePromptedKey = promptKey;
        try {
          await preferences?.setString(
            'github_update_last_prompted_tag',
            promptKey,
          );
        } on PlatformException catch (error) {
          debugPrint('Could not persist update prompt state: $error');
        }
      }
      await _showUpdateDialog(
        availableRelease,
        '${packageInfo.version}+${packageInfo.buildNumber}',
      );
    } on Object catch (error, stackTrace) {
      debugPrint('GitHub update check failed: $error\n$stackTrace');
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is GitHubUpdateException
                  ? error.message
                  : 'Could not check for updates. Please try again.',
            ),
          ),
        );
      }
    } finally {
      _isCheckingForUpdates = false;
    }
  }

  Future<void> _showUpdateDialog(
    GitHubRelease release,
    String currentVersion,
  ) async {
    if (!mounted || _isUpdateDialogShowing) return;
    _updateController.prepare(release, currentVersion);
    _isUpdateDialogShowing = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => GitHubUpdateDialog(
          release: release,
          currentVersion: currentVersion,
          canInstall:
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
          controller: _updateController,
          onInstall: (onProgress) async {
            try {
              await _downloadAndInstallRelease(release, onProgress: onProgress);
              if (mounted && !_isUpdateDialogShowing) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Android installer opened. Confirm installation to finish updating.',
                    ),
                  ),
                );
              }
            } on Object catch (error) {
              if (mounted && !_isUpdateDialogShowing) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      error is GitHubUpdateException
                          ? error.message
                          : 'Update failed. Open My Account to try again.',
                    ),
                  ),
                );
              }
              rethrow;
            }
          },
        ),
      );
    } finally {
      _isUpdateDialogShowing = false;
    }
  }

  Future<void> _downloadAndInstallRelease(
    GitHubRelease release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw const GitHubUpdateException(
        'APK updates can only be installed on Android.',
      );
    }

    final apk = await _githubUpdateService.downloadApk(
      release,
      onProgress: onProgress,
    );
    final result = await OpenFilex.open(apk.path);
    if (result.type != ResultType.done) {
      throw GitHubUpdateException(
        'Could not open the Android installer: ${result.message}. '
        'Allow this app to install unknown apps in Android settings, then retry.',
      );
    }
  }

  void _showMyAccount() {
    Widget buildAccount(BuildContext context) => _MyAccountScreen(
      user: widget.user,
      profile: _AccountProfile(
        username: _profileUsername,
        avatarIndex: _profileAvatarIndex,
        photoBytes: _profilePhotoBytes,
        birthDate: _profileBirthDate,
      ),
      cloudSyncStatus: _cloudSyncStatusNotifier,
      strava: _strava,
      onEditProfile: _editAccountProfile,
      onCheckForUpdates: () => _checkForUpdates(manual: true),
      updateController: _updateController,
      onSignOut: _signOut,
      qualifyingActivities: _qualifyingActivityCount,
    );
    Navigator.of(context).push(
      Theme.of(context).platform == TargetPlatform.android
          ? MaterialPageRoute<void>(builder: buildAccount)
          : PageRouteBuilder<void>(
              transitionDuration: const Duration(milliseconds: 200),
              reverseTransitionDuration: const Duration(milliseconds: 200),
              pageBuilder: (context, _, _) => buildAccount(context),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position:
                              Tween<Offset>(
                                begin: const Offset(0.035, 0),
                                end: Offset.zero,
                              ).animate(
                                CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutCubic,
                                ),
                              ),
                          child: child,
                        ),
                      ),
            ),
    );
  }

  Future<void> _saveAccountProfile(
    String username,
    int avatarIndex,
    Uint8List? photoBytes,
    DateTime? birthDate,
  ) async {
    await _accountLoadFuture;
    final cleanedUsername = username.trim();
    if (!mounted) return;

    setState(() {
      _profileUsername = cleanedUsername;
      _profileAvatarIndex = avatarIndex;
      _profilePhotoBytes = photoBytes;
      _profileBirthDate = birthDate;
      _refreshAccountAggregates();
      _friendMarkersNotifier.value = _createFriendMarkers();
    });
    await _persistCurrentAccount();
  }

  void _showFriendDetails(_Friend friend) =>
      _showFriendDetailsByUid(friend.uid);

  void _queueSelectedFriendProjection() {
    if (!mounted ||
        !_isAppInForeground ||
        _selectedTab != 2 ||
        !_useMapLibre ||
        _mapLibreFailed ||
        _selectedFriendUid == null ||
        _mapLibreController == null) {
      return;
    }
    _friendProjectionPending = true;
    if (_friendProjectionRunning || _friendProjectionTimer != null) return;
    _friendProjectionTimer = Timer(const Duration(milliseconds: 40), () {
      _friendProjectionTimer = null;
      if (_friendProjectionPending) unawaited(_projectSelectedFriend());
    });
  }

  Future<void> _projectSelectedFriend() async {
    _friendProjectionRunning = true;
    try {
      _friendProjectionPending = false;
      final uid = _selectedFriendUid;
      final friend = uid == null ? null : _liveFriendWithUid(uid);
      final controller = _mapLibreController;
      if (!mounted ||
          !_isAppInForeground ||
          friend == null ||
          controller == null ||
          _selectedTab != 2) {
        return;
      }
      final generation = _friendSelectionGeneration;
      try {
        final screen = await controller.map.pixelForCoordinate(
          mapbox.Point(
            coordinates: mapbox.Position(
              friend.position.longitude,
              friend.position.latitude,
            ),
          ),
        );
        if (!mounted ||
            !_isAppInForeground ||
            generation != _friendSelectionGeneration ||
            !identical(controller, _mapLibreController) ||
            _selectedTab != 2) {
          return;
        }
        if (!screen.x.isFinite || !screen.y.isFinite) {
          throw StateError('Mapbox returned an invalid friend position.');
        }
        final wasHidden = _selectedFriendMapboxOffset.value == null;
        _selectedFriendMapboxOffset.value = Offset(screen.x, screen.y);
        if (wasHidden) {
          unawaited(_refreshMapLibreSources(includeMap: false));
        }
      } on PlatformException catch (error) {
        _reportFriendProjectionFailure(error, generation, controller);
      } on MissingPluginException catch (error) {
        _reportFriendProjectionFailure(error, generation, controller);
      } on StateError catch (error) {
        _reportFriendProjectionFailure(error, generation, controller);
      }
    } finally {
      _friendProjectionRunning = false;
      if (_friendProjectionPending) _queueSelectedFriendProjection();
    }
  }

  void _reportFriendProjectionFailure(
    Object error,
    int generation,
    _MapboxStyleAdapter controller,
  ) {
    debugPrint('Could not position selected friend on map: $error');
    if (!mounted ||
        generation != _friendSelectionGeneration ||
        !identical(controller, _mapLibreController)) {
      return;
    }
    if (_selectedFriendMapboxOffset.value != null) {
      _selectedFriendMapboxOffset.value = null;
      unawaited(_refreshMapLibreSources(includeMap: false));
    }
  }

  void _clearSelectedFriend() {
    _mapboxTapGeneration++;
    if (_selectedFriendUid == null) return;
    _stopWatchingFriend();
    _friendProjectionTimer?.cancel();
    _friendProjectionTimer = null;
    _friendProjectionPending = false;
    _deferredFriendTarget = null;
    _friendCameraQueue.cancel();
    _fallbackFollowAnimation?.stop();
    final controller = _mapLibreController;
    if (_useMapLibre && !_mapLibreFailed && controller != null) {
      unawaited(_cancelFriendCameraAnimation(controller));
    }
    _friendSelectionGeneration++;
    _selectedFriendMapboxOffset.value = null;
    setState(() {
      _friendCameraFollow.clear();
      _selectedFriendNotifier.value = null;
      _selectedFriendPinNotifier.value = null;
      _friendMarkersNotifier.value = _createFriendMarkers();
    });
    unawaited(_refreshMapLibreSources(includeMap: false));
  }

  Future<void> _cancelFriendCameraAnimation(
    _MapboxStyleAdapter controller,
  ) async {
    try {
      await controller.map.cancelCameraAnimation();
    } on PlatformException catch (error) {
      debugPrint('Could not stop friend camera animation: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Could not stop friend camera animation: $error');
    }
  }

  void _showFriendDetailsByUid(String uid) {
    _clearSelectedMapFeature();
    final entry = _buildDailyLeaderboard()
        .where((item) => item.uid == uid)
        .firstOrNull;
    if (entry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This person is no longer on your friends list.'),
        ),
      );
      return;
    }
    final friend = _liveFriendWithUid(uid);
    if (friend == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This friend’s location is no longer available.'),
        ),
      );
      return;
    }
    _mapboxTapGeneration++;
    if (_selectedFriendUid != uid) {
      _friendCameraQueue.cancel();
      final controller = _mapLibreController;
      if (controller != null) {
        unawaited(_cancelFriendCameraAnimation(controller));
      }
      _friendSelectionGeneration++;
      _selectedFriendMapboxOffset.value = null;
      setState(() {
        _friendCameraFollow.select(uid, friend.position, friend.lastSeenAt);
        _selectedFriendNotifier.value = friend;
        _selectedFriendPinNotifier.value = friend;
        _watchRequestFailed.value = false;
        _friendMarkersNotifier.value = _createFriendMarkers();
      });
      unawaited(_refreshMapLibreSources(includeMap: false));
    }
    _centerOnFriend(friend);
    _queueSelectedFriendProjection();
    _requestFriendWatch(uid);
  }

  void _requestFriendWatch(String uid) {
    if (!_isAppInForeground || _selectedTab != 2 || !_friendIds.contains(uid)) {
      return;
    }
    if (_outgoingWatchUid != null && _outgoingWatchUid != uid) {
      _stopWatchingFriend();
    }
    _watchRequestDebounce?.cancel();
    _watchRequestDebounce = Timer(
      _watchRequestThrottle.delayAt(DateTime.now()),
      () {
        if (!mounted ||
            !_isAppInForeground ||
            _selectedTab != 2 ||
            _selectedFriendUid != uid ||
            !_friendIds.contains(uid)) {
          return;
        }
        _watchRequestThrottle.lastSentAt = DateTime.now();
        _outgoingWatchUid = uid;
        _watchRequestFailed.value = false;
        _watchWriteQueue = _watchWriteQueue.then((_) async {
          try {
            await _repository.requestLocationWatch(uid, widget.user.uid);
          } on FirebaseException catch (error) {
            debugPrint('Location watch request failed: $error');
            if (mounted && _outgoingWatchUid == uid) {
              _watchRequestFailed.value = true;
            }
          }
        });
      },
    );
  }

  void _stopWatchingFriend() {
    _watchRequestDebounce?.cancel();
    final uid = _outgoingWatchUid;
    _outgoingWatchUid = null;
    if (uid == null) return;
    _watchWriteQueue = _watchWriteQueue.then((_) async {
      try {
        await _repository.cancelLocationWatch(uid, widget.user.uid);
      } on FirebaseException catch (error) {
        debugPrint('Could not revoke location watch: $error');
      }
    });
  }

  void _centerOnFriend(_Friend friend) {
    _cancelMapEntryCentering();
    final changingTab = _selectedTab != 2;
    if (changingTab) {
      _prepareMapEntry(target: friend.position);
      setState(() => _selectedTab = 2);
      unawaited(_ensureLocationTracking());
    }
    _followSelectedFriend(friend);
  }

  void _followSelectedFriend(_Friend friend, {LatLng? cameraTarget}) {
    if (!mounted || _selectedTab != 2 || _selectedFriendUid != friend.uid) {
      return;
    }
    if (_mapInteractionGate.busy) {
      _deferredFriendTarget = (uid: friend.uid, target: friend.position);
      return;
    }
    _friendCameraQueue.request(cameraTarget ?? friend.position);
  }

  Future<void> _animateFallbackFriendCamera(LatLng target) async {
    _fallbackFollowStart = _mapController.camera.center;
    _fallbackFollowTarget = target;
    var animation = _fallbackFollowAnimation;
    if (animation == null) {
      animation = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 450),
      )..addListener(_tickFallbackFriendCamera);
      _fallbackFollowAnimation = animation;
    }
    try {
      await animation.forward(from: 0).orCancel;
    } on TickerCanceled {
      // A manual gesture or a screen change cancels the follow animation.
    }
  }

  Future<void> _easeCameraToFriend(
    _MapboxStyleAdapter controller,
    LatLng target,
  ) async {
    try {
      await controller.map.easeTo(
        friendFollowCameraOptions(target),
        mapbox.MapAnimationOptions(duration: 450),
      );
    } on PlatformException catch (error) {
      debugPrint('Could not follow friend on Mapbox: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Could not follow friend on Mapbox: $error');
    }
  }

  void _tickFallbackFriendCamera() {
    final animation = _fallbackFollowAnimation;
    final start = _fallbackFollowStart;
    final target = _fallbackFollowTarget;
    if (!mounted ||
        !_fallbackMapReady ||
        _selectedTab != 2 ||
        _selectedFriendUid == null ||
        animation == null ||
        start == null ||
        target == null) {
      animation?.stop();
      return;
    }
    final t = Curves.easeOutCubic.transform(animation.value);
    final longitudeDelta =
        (target.longitude - start.longitude + 540) % 360 - 180;
    final longitude = (start.longitude + longitudeDelta * t + 540) % 360 - 180;
    _mapController.move(
      LatLng(
        start.latitude + (target.latitude - start.latitude) * t,
        longitude,
      ),
      _mapController.camera.zoom,
    );
  }

  void _navigateToFriend(_Friend friend) {
    _cancelMapEntryCentering();
    if (_selectedTab != 2) {
      _prepareMapEntry();
      setState(() => _selectedTab = 2);
      unawaited(_ensureLocationTracking());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startNavigation(friend.position, friend.username);
      });
      return;
    }
    _startNavigation(friend.position, friend.username);
  }

  _FeatureApproach? _nearestFeature(
    LatLng from, {
    required bool lifts,
    String? excludingId,
  }) {
    _FeatureApproach? nearest;
    for (final feature in _mapFeatures) {
      if (feature.isLift != lifts || feature.id == excludingId) continue;
      for (final segment in feature.segments) {
        for (final point in segment) {
          final distance = const Distance().as(LengthUnit.Meter, from, point);
          if (nearest == null || distance < nearest.distanceMeters) {
            nearest = _FeatureApproach(
              feature: feature,
              point: point,
              distanceMeters: distance,
            );
          }
        }
      }
    }
    return nearest;
  }

  void _startNavigation(
    LatLng requestedTarget,
    String destinationName, {
    _MapFeature? targetFeature,
  }) {
    final start = _currentPosition ?? _mapViewCenter;
    final targetApproach = targetFeature == null
        ? null
        : _nearestPointOnFeature(requestedTarget, targetFeature);
    final target = targetApproach?.point ?? requestedTarget;
    final intermediate = <_FeatureApproach>[];
    final directDistance = const Distance().as(LengthUnit.Meter, start, target);
    var mappedRouteAvailable = true;

    if (targetFeature == null) {
      final lift = _nearestFeature(start, lifts: true);
      final piste = _nearestFeature(target, lifts: false);
      mappedRouteAvailable =
          (lift != null && lift.distanceMeters <= 1800) ||
          (piste != null && piste.distanceMeters <= 1400);
      if (lift != null && lift.distanceMeters <= 1800) {
        intermediate.add(lift);
      }
      if (piste != null &&
          piste.distanceMeters <= 1400 &&
          piste.feature.id != lift?.feature.id) {
        intermediate.add(piste);
      }
    } else {
      final approach = _nearestFeature(
        start,
        lifts: !targetFeature.isLift,
        excludingId: targetFeature.id,
      );
      if (approach != null && approach.distanceMeters <= 1800) {
        intermediate.add(approach);
      }
    }

    var cursor = start;
    var totalDistance = 0.0;
    final routePoints = <LatLng>[start];
    final steps = <_NavigationStep>[];
    final highlightedFeatures = <_MapFeature>[];
    for (final approach in intermediate) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        cursor,
        approach.point,
      );
      if (distance < 70) continue;
      totalDistance += distance;
      routePoints.add(approach.point);
      steps.add(
        _NavigationStep(
          title: approach.feature.isLift
              ? 'Take ${approach.feature.typeLabel.toLowerCase()} ${approach.feature.number} · ${approach.feature.displayName}'
              : 'Ski piste ${approach.feature.number} · ${approach.feature.displayName}',
          detail:
              '${_formatNavigationDistance(distance)} toward ${_bearingLabel(cursor, approach.point)}',
          icon: approach.feature.isLift ? Icons.cable : Icons.downhill_skiing,
        ),
      );
      highlightedFeatures.add(approach.feature);
      cursor = approach.point;
    }

    final finalDistance = const Distance().as(LengthUnit.Meter, cursor, target);
    totalDistance += finalDistance;
    if (targetFeature != null) {
      steps.add(
        _NavigationStep(
          title:
              'Navigate to ${targetFeature.isLift ? 'lift' : 'piste'} ${targetFeature.number} · ${targetFeature.displayName}',
          detail:
              '${_formatNavigationDistance(finalDistance)} toward ${_bearingLabel(cursor, target)}',
          icon: targetFeature.isLift ? Icons.cable : Icons.downhill_skiing,
        ),
      );
      highlightedFeatures.add(targetFeature);
    } else {
      if (!mappedRouteAvailable) {
        steps.add(
          const _NavigationStep(
            title: 'No lift/piste route available in local data',
            detail: 'The friend is outside mapped ski terrain',
            icon: Icons.info_outline,
          ),
        );
      }
      steps.add(
        _NavigationStep(
          title: 'Continue to $destinationName',
          detail:
              '${_formatNavigationDistance(finalDistance)} toward ${_bearingLabel(cursor, target)}',
          icon: Icons.flag_outlined,
        ),
      );
    }
    routePoints.add(target);

    final routePolylines = <Polyline>[];
    for (final feature in highlightedFeatures) {
      for (final segment in feature.segments) {
        routePolylines.add(
          Polyline(
            points: segment,
            color: _alpineBlue.withValues(alpha: 0.9),
            strokeWidth: 6,
          ),
        );
      }
    }
    routePolylines
      ..add(
        Polyline(
          points: routePoints,
          color: _champagne.withValues(alpha: 0.28),
          strokeWidth: 10,
        ),
      )
      ..add(Polyline(points: routePoints, color: _champagne, strokeWidth: 4));

    final zoom = directDistance > 8000
        ? 12.2
        : directDistance > 4000
        ? 13.2
        : 14.5;
    final center = targetFeature == null
        ? LatLng(
            (start.latitude + target.latitude) / 2,
            (start.longitude + target.longitude) / 2,
          )
        : target;
    _navigationPlanNotifier.value = _NavigationPlan(
      destinationName: destinationName,
      distanceMeters: totalDistance,
      steps: steps,
      polylines: routePolylines,
      markers: [
        Marker(
          point: start,
          width: 30,
          height: 30,
          child: const _RoutePointMarker(isStart: true),
        ),
        Marker(
          point: target,
          width: 30,
          height: 30,
          child: const _RoutePointMarker(isStart: false),
        ),
      ],
    );
    if (_useMapLibre && !_mapLibreFailed) {
      _moveMapLibreCamera(center, zoom);
      unawaited(_refreshMapLibreSources());
    } else {
      _mapController.move(center, zoom);
    }
  }

  _FeatureApproach? _nearestPointOnFeature(LatLng from, _MapFeature feature) {
    _FeatureApproach? nearest;
    for (final segment in feature.segments) {
      for (final point in segment) {
        final distance = const Distance().as(LengthUnit.Meter, from, point);
        if (nearest == null || distance < nearest.distanceMeters) {
          nearest = _FeatureApproach(
            feature: feature,
            point: point,
            distanceMeters: distance,
          );
        }
      }
    }
    return nearest;
  }

  void _showPisteLiftStatus() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _PisteLiftStatusSheet(
        features: _mapFeatures,
        isLoading: _osmStatus.startsWith('Loading'),
        onNavigate: (feature) {
          Navigator.of(sheetContext).pop();
          final start = _currentPosition ?? _mapViewCenter;
          final approach = _nearestPointOnFeature(start, feature);
          _startNavigation(
            approach?.point ?? start,
            feature.displayName,
            targetFeature: feature,
          );
        },
      ),
    );
  }

  void _handleMapFeatureTap(_MapFeature? feature) {
    if (feature == null) {
      _clearSelectedMapFeature();
      _clearSelectedFriend();
      return;
    }
    _selectMapFeature(feature);
  }

  void _selectMapFeature(_MapFeature feature) {
    if (!mounted) return;
    _mapboxTapGeneration++;
    setState(() {
      _selectedMapFeature = feature;
      _selectedMapPolylines = _selectedFeaturePolylines(
        feature,
        _selectedSkiCategory.value,
      );
    });
    unawaited(_refreshMapLibreSources());
  }

  Widget _buildSelectedFriendCard() {
    return ValueListenableBuilder<_Friend?>(
      valueListenable: _selectedFriendPinNotifier,
      builder: (context, friend, child) {
        if (friend == null) return const SizedBox.shrink();
        return ValueListenableBuilder<bool>(
          valueListenable: _watchRequestFailed,
          builder: (context, failed, child) => LiveFriendSelectionCard(
            username: friend.username,
            lastSeenAt: friend.lastSeenAt,
            avatar: _AlpineAvatar(
              username: friend.username,
              avatarIndex: friend.avatarIndex,
              photoBytes: friend.photoBytes,
              size: 36,
            ),
            watchRequestFailed: failed,
            onRefresh: () => _requestFriendWatch(friend.uid),
            onClose: _clearSelectedFriend,
            onNavigate: () => _navigateToFriend(friend),
          ),
        );
      },
    );
  }

  void _resetMapFeatureSelection() {
    _mapboxTapGeneration++;
    _selectedMapFeature = null;
    _selectedMapPolylines = [];
  }

  void _clearSelectedMapFeature() {
    if (!mounted) return;
    if (_selectedMapFeature == null && _selectedMapPolylines.isEmpty) {
      _resetMapFeatureSelection();
      return;
    }
    setState(_resetMapFeatureSelection);
    unawaited(_refreshMapLibreSources());
  }

  Widget _buildMapFeatureCallout(_MapFeature feature) => SkiMapFeatureCallout(
    feature: feature,
    region: _selectedZone.id == 'ischgl' ? feature.sector : _selectedZone.name,
    typeLabel: feature.typeLabel,
    color: feature.isLift
        ? _champagne
        : _colorForDifficulty(feature.difficulty),
    onClose: _clearSelectedMapFeature,
  );

  void _clearNavigation() {
    _navigationPlanNotifier.value = null;
    unawaited(_refreshMapLibreSources());
  }

  Future<void> _showAddFriendDialog() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (context) => AddFriendDialog(
        onSearch: _findFriend,
        onSendInvite: _addFriend,
        avatarBuilder: (context, result) => _AlpineAvatar(
          username: result.username,
          avatarIndex: result.avatarIndex,
          photoBytes: _friendPhotoCache.bytes(result.uid),
          size: 52,
        ),
      ),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Friend invite sent.')));
    }
  }

  Future<FriendSearchResult?> _findFriend(String username) async {
    final cleanedName = username.trim();
    if (cleanedName.toLowerCase() == _profileUsername.toLowerCase()) {
      throw StateError('You cannot add your own account.');
    }
    final result = await _repository.findUserProfile(cleanedName);
    if (result?.uid == widget.user.uid) {
      throw StateError('You cannot invite your own account.');
    }
    return result;
  }

  Future<void> _addFriend(FriendSearchResult result) =>
      _repository.sendFriendInvite(
        senderUid: widget.user.uid,
        recipientUid: result.uid,
        senderName: _profileUsername,
        senderEmail: widget.user.email,
      );

  Future<void> _respondToFriendInvite(
    FriendInvite invite, {
    required bool accept,
  }) async {
    final senderUid = invite.senderUid.trim();
    if (senderUid.isEmpty || senderUid == widget.user.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This friend invite is invalid.')),
      );
      return;
    }
    if (!_friendInviteActionIds.add(senderUid)) return;
    setState(() {});

    try {
      if (accept) {
        await _repository.acceptFriendInvite(
          recipientUid: widget.user.uid,
          senderUid: senderUid,
        );
      } else {
        await _repository.declineFriendInvite(
          recipientUid: widget.user.uid,
          senderUid: senderUid,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept ? 'Friend invite accepted.' : 'Friend invite declined.',
          ),
        ),
      );
    } on FirebaseException catch (error) {
      _reportCloudError(
        accept ? 'accept friend invite' : 'decline friend invite',
        error,
      );
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _friendInviteActionIds.remove(senderUid));
    }
  }

  Widget _buildDashboardTab() {
    return ValueListenableBuilder<_LiveMapSnapshot>(
      valueListenable: _liveMapSnapshot,
      builder: (context, live, child) => TelemetryDashboard(
        isRecording: _isRecording,
        isPaused: _isSessionPaused,
        routeMap: TelemetryRouteMap(
          position: live.position,
          fallbackCenter: _telemetrySelection.active?.position,
          resortId: _telemetrySelection.active?.id,
          preferResortCenter: _telemetrySelection.manuallySelected,
          focusRevision: _telemetrySelection.focusRevision,
          trackSegments: live.telemetryTrackSegments,
          trackRevision: live.trackRevision,
          features: _telemetryFeatures,
          is3DEnabled: _is3DEnabled,
        ),
        mapDataError: _telemetryMapError,
        speedKmh: _currentSpeedKmh,
        maxSpeedKmh: _maxSpeedKmh,
        duration: _formatDuration(_elapsedSeconds),
        distanceKm: _totalDistanceKm,
        downhillKm: _downhillDistanceKm,
        verticalM: _verticalDropM,
        lifts: _liftsTaken,
        pisteCount: _telemetryFeatures
            .where((feature) => !feature.isLift)
            .length,
        liftCount: _telemetryFeatures.where((feature) => feature.isLift).length,
        altitudeM: _altitudeM,
        onStartStop: _toggleRecording,
        onPauseResume: _toggleSessionPause,
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR SESSIONS',
                    style: TextStyle(
                      color: _ivory,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'A record of your time on the mountain',
                    style: TextStyle(fontSize: 12, color: _mutedSlate),
                  ),
                ],
              ),
              _FrostedGlass(
                borderRadius: BorderRadius.circular(14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  '${_sessions.length} ${_sessions.length == 1 ? 'SESSION' : 'SESSIONS'}',
                  style: const TextStyle(
                    color: _champagne,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: _sessions.isEmpty
                ? Center(
                    child: SizedBox(
                      width: double.infinity,
                      child: _LuxurySurface(
                        padding: const EdgeInsets.all(28),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history, color: _champagne, size: 34),
                            SizedBox(height: 14),
                            Text(
                              'No sessions yet',
                              style: TextStyle(
                                color: _ivory,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Complete a ski session and your mountain stats will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _mutedSlate,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: _sessions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final session = _sessions[index];
                      return _HistorySessionCard(
                        session: session,
                        index: _sessions.length - index,
                        dateLabel: _formatSessionDate(session.completedAt),
                        durationLabel: _formatDuration(session.durationSeconds),
                        onTap: () => _showSessionDetail(session),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeOverviewTab() {
    final hour = DateTime.now().hour;
    final greeting = hour < 5
        ? 'Good night, skier'
        : hour < 12
        ? 'Good morning, skier'
        : hour < 17
        ? 'Good afternoon, skier'
        : hour < 21
        ? 'Good evening, skier'
        : 'Good night, skier';
    final todayDistance =
        _todayStats.downhillDistanceKm +
        (_isRecording ? _downhillDistanceKm : 0);
    final todayVertical =
        _todayStats.verticalDropM + (_isRecording ? _verticalDropM : 0);
    final todayMaxSpeed = math.max(
      _todayStats.maxSpeedKmh,
      _isRecording ? _maxSpeedKmh : 0,
    );
    final latestSession = _sessions.isEmpty ? null : _sessions.first;
    final savedResort = _savedWeatherResort;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
      children: [
        Text(
          greeting,
          style: const TextStyle(
            color: _ivory,
            fontSize: 25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            fontFamily: krvrDisplayFontFamily,
          ),
        ),
        const SizedBox(height: 4),
        if (_gpsResort != null)
          Text(
            _gpsResort!.name,
            style: const TextStyle(color: _mutedSlate, fontSize: 12),
          ),
        if (_gpsResort != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xD9233862),
                  Color(0xC9141B32),
                  Color(0xD90C1020),
                ],
                stops: [0, 0.48, 1],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: FutureBuilder<WeatherSnapshot>(
              future: _homeWeatherFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Row(
                    children: [
                      const Icon(Icons.cloud_off_outlined, color: _mutedSlate),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Mountain weather unavailable',
                          style: TextStyle(color: _ivory),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Retry weather',
                        onPressed: () => setState(
                          () => _homeWeatherFuture = _fetchHomeWeather(
                            _zoneForResort(_gpsResort!),
                          ),
                        ),
                        icon: const Icon(Icons.refresh, color: _champagne),
                      ),
                    ],
                  );
                }
                final weather = snapshot.data;
                return Row(
                  children: [
                    const Icon(Icons.terrain, color: _champagne, size: 23),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MOUNTAIN CONDITIONS · ${_gpsResort?.country ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _mutedSlate,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.65,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (weather == null)
                            const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _champagne,
                              ),
                            )
                          else
                            Text(
                              '${weather.condition}  ·  ${weather.snowDepth == null ? '—' : '${(weather.snowDepth! * 100).round()} cm snow'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _ivory,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      weather?.temperature == null
                          ? '—°'
                          : '${weather!.temperature!.round()}°',
                      style: const TextStyle(
                        color: _ivory,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
        if (_homeWeatherResortId != null) ...[
          const SizedBox(height: 16),
          if (savedResort != null)
            HomeWeatherCard(
              resort: savedResort,
              weather: _savedWeatherFuture,
              onOpen: () => _openSavedWeather(savedResort),
              onRetry: () => setState(() => _requestSavedWeather(savedResort)),
            )
          else
            _LuxurySurface(
              borderRadius: BorderRadius.circular(20),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.push_pin_outlined, color: _champagne),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _resortIndex == null && _resortIndexError == null
                          ? 'Loading saved resort…'
                          : 'Saved resort unavailable',
                      style: const TextStyle(color: _ivory),
                    ),
                  ),
                  if (_resortIndexError != null)
                    IconButton(
                      tooltip: 'Retry resort index',
                      onPressed: () async {
                        await _loadResortIndex();
                        if (mounted) _ensureSavedWeather();
                      },
                      icon: const Icon(Icons.refresh, color: _champagne),
                    ),
                  IconButton(
                    tooltip: 'Remove saved weather',
                    onPressed:
                        _accountDeletionInProgress || _accountDeletionBusy
                        ? null
                        : _removeSavedWeather,
                    icon: const Icon(Icons.close, color: _mutedSlate),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 14),
        KrvrGlassPressEffect(
          builder: (context, pressed) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              unawaited(HapticFeedback.lightImpact());
              _startSessionFromHome();
            },
            child: KrvrLiquidGlassSurface(
              variant: KrvrLiquidGlassVariant.button,
              borderRadius: BorderRadius.circular(19),
              blur: true,
              highContrast: true,
              pressed: pressed,
              child: SizedBox(
                height: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _isRecording ? Icons.speed : Icons.play_arrow_rounded,
                      color: _isRecording ? _alpineBlue : _champagne,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isRecording ? 'VIEW LIVE TELEMETRY' : 'START SESSION',
                      style: TextStyle(
                        color: _ivory,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          "TODAY'S ACTIVITY",
          style: TextStyle(
            color: _champagne,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 9),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: _slatePanel.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Row(
            children: [
              _HomeActivityValue(
                icon: Icons.route,
                value: '${todayDistance.toStringAsFixed(2)} km',
                label: 'DOWNHILL',
              ),
              _HomeActivityValue(
                icon: Icons.south_east,
                value: '$todayVertical m',
                label: 'VERTICAL',
              ),
              _HomeActivityValue(
                icon: Icons.bolt,
                value: '${todayMaxSpeed.toStringAsFixed(0)} km/h',
                label: 'TOP SPEED',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _slatePanel.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'LATEST SESSION',
                style: TextStyle(
                  color: _champagne,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              if (latestSession == null)
                const Text(
                  'Your first recorded run will appear here.',
                  style: TextStyle(color: _mutedSlate, fontSize: 12),
                )
              else
                Text(
                  '${latestSession.zoneName} · ${latestSession.downhillDistanceKm.toStringAsFixed(2)} km downhill · ${latestSession.verticalDropM} m vertical',
                  style: const TextStyle(
                    color: _ivory,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFriendsTab() {
    final leaderboard = _buildDailyLeaderboard();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FRIENDS',
                            style: TextStyle(
                              color: _ivory,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Friends · Today on Snow',
                            style: TextStyle(color: _mutedSlate, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    _MapActionChip(
                      icon: Icons.person_add_alt_1,
                      label: 'Add Friend',
                      active: true,
                      onTap: () => unawaited(_showAddFriendDialog()),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildPendingInvitesSection(),
                const SizedBox(height: 10),
                _buildLiveLocationSharingCard(),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'FRIEND LEADERBOARD',
                    style: TextStyle(
                      color: _ivory,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                Text(
                  '${leaderboard.length} RIDERS',
                  style: const TextStyle(
                    color: _mutedSlate,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 112),
          sliver: leaderboard.isEmpty
              ? SliverToBoxAdapter(
                  child: _LuxurySurface(
                    padding: const EdgeInsets.all(16),
                    child: const Text(
                      'Your friends’ daily mountain stats will appear here.',
                      style: TextStyle(color: _mutedSlate, fontSize: 12),
                    ),
                  ),
                )
              : SliverList.builder(
                  itemCount: leaderboard.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _LeaderboardCard(
                      entry: leaderboard[index],
                      rank: index + 1,
                      friend: _liveFriendWithUid(leaderboard[index].uid),
                      onTap: () =>
                          _showFriendDetailsByUid(leaderboard[index].uid),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildPendingInvitesSection() {
    return _LuxurySurface(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'PENDING INVITES',
                  style: TextStyle(
                    color: _ivory,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _champagne.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _champagne.withValues(alpha: 0.14)),
                ),
                child: Text(
                  '${_pendingFriendInvites.length}',
                  style: const TextStyle(
                    color: _champagne,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_pendingFriendInvitesLoading)
            const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _champagne,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Checking for friend invites…',
                  style: TextStyle(color: _mutedSlate, fontSize: 11),
                ),
              ],
            )
          else if (_pendingFriendInvites.isEmpty &&
              _pendingFriendInvitesError == null)
            const Row(
              children: [
                Icon(
                  Icons.mark_email_read_outlined,
                  color: _mutedSlate,
                  size: 17,
                ),
                SizedBox(width: 8),
                Text(
                  'No pending invites right now.',
                  style: TextStyle(color: _mutedSlate, fontSize: 11),
                ),
              ],
            ),
          if (_pendingFriendInvitesError case final error?)
            Padding(
              padding: EdgeInsets.only(
                top: _pendingFriendInvites.isEmpty ? 0 : 4,
                bottom: _pendingFriendInvites.isEmpty ? 0 : 8,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    color: _warmAmber,
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error,
                      style: const TextStyle(
                        color: _mutedSlate,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _watchIncomingFriendInvites(retry: true),
                    child: const Text(
                      'Retry',
                      style: TextStyle(color: _champagne, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          for (final invite in _pendingFriendInvites)
            _buildPendingFriendInviteCard(invite),
        ],
      ),
    );
  }

  Widget _buildLiveLocationSharingCard() {
    final status = _liveLocationSyncError
        ? _shareLiveLocationEnabled
              ? 'On · Location sync failed'
              : 'Off · Could not confirm update'
        : !_shareLiveLocationEnabled
        ? 'Off · Mutual friends cannot see your location'
        : _hasRecentGpsFix
        ? defaultTargetPlatform == TargetPlatform.android &&
                  !_hasBackgroundLocationPermission
              ? 'On · Background location permission unavailable'
              : 'On · Sharing with mutual friends'
        : 'On · Waiting for an accurate GPS fix';
    return _LuxurySurface(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _shareLiveLocationEnabled
                      ? _champagne.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.06),
                ),
                child: Icon(
                  _shareLiveLocationEnabled
                      ? Icons.location_on_outlined
                      : Icons.location_off_outlined,
                  color: _shareLiveLocationEnabled ? _champagne : _mutedSlate,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Share Live Location',
                      style: TextStyle(
                        color: _ivory,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      status,
                      style: TextStyle(
                        color: _shareLiveLocationEnabled && _hasRecentGpsFix
                            ? _liveLocationSyncError
                                  ? _warmAmber
                                  : _alpineBlue
                            : _mutedSlate,
                        fontSize: 10,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _shareLiveLocationEnabled,
                activeThumbColor: _champagne,
                activeTrackColor: _warmAmber.withValues(alpha: 0.55),
                onChanged: (enabled) {
                  unawaited(_setLiveLocationSharingEnabled(enabled));
                },
              ),
            ],
          ),
          if (_shareLiveLocationEnabled)
            const Padding(
              padding: EdgeInsets.only(left: 49, right: 8, top: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Updates every 10 minutes, or more often while watched. Background updates depend on Android and location permissions.',
                  style: TextStyle(
                    color: _mutedSlate,
                    fontSize: 9,
                    height: 1.3,
                  ),
                ),
              ),
            ),
          if (_shareLiveLocationEnabled &&
              defaultTargetPlatform == TargetPlatform.android &&
              !_hasBackgroundLocationPermission)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => unawaited(_openBackgroundLocationSettings()),
                icon: const Icon(Icons.settings_outlined, size: 14),
                label: const Text(
                  'Allow all the time in Android settings',
                  style: TextStyle(fontSize: 10),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _champagne,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPendingFriendInviteCard(FriendInvite invite) {
    final isWorking = _friendInviteActionIds.contains(invite.senderUid);
    final name = invite.displayName;
    final detail = invite.senderEmail != null && invite.senderEmail != name
        ? invite.senderEmail!
        : 'UID ${invite.senderUid}';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
      decoration: BoxDecoration(
        color: _obsidian.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _champagne.withValues(alpha: 0.12),
              border: Border.all(color: _champagne.withValues(alpha: 0.14)),
            ),
            child: const Icon(
              Icons.person_outline,
              color: _champagne,
              size: 19,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ivory,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _warmAmber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'PENDING',
                        style: TextStyle(
                          color: _warmAmber,
                          fontSize: 7,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _mutedSlate, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: isWorking
                ? null
                : () {
                    unawaited(_respondToFriendInvite(invite, accept: false));
                  },
            style: TextButton.styleFrom(
              foregroundColor: _mutedSlate,
              minimumSize: const Size(54, 38),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const Text('Decline', style: TextStyle(fontSize: 9)),
          ),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: isWorking
                ? null
                : () {
                    unawaited(_respondToFriendInvite(invite, accept: true));
                  },
            style: FilledButton.styleFrom(
              backgroundColor: _champagne,
              foregroundColor: _obsidian,
              minimumSize: const Size(58, 38),
              padding: const EdgeInsets.symmetric(horizontal: 7),
            ),
            child: isWorking
                ? const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _obsidian,
                    ),
                  )
                : const Text(
                    'Accept',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }

  _Friend? _liveFriendWithUid(String uid) {
    for (final friend in _friends) {
      if (friend.uid == uid) return friend;
    }
    return null;
  }

  Widget _buildMapTab() {
    final styleGeneration = _mapStyleGeneration;
    final styleUri = _mapLibreStyleString;
    if (_mapboxViewportGeneration != styleGeneration) {
      _mapboxViewportGeneration = styleGeneration;
      _mapboxInitialViewport = mapbox.CameraViewportState(
        center: mapbox.Point(
          coordinates: mapbox.Position(
            _mapViewCenter.longitude,
            _mapViewCenter.latitude,
          ),
        ),
        zoom: _mapViewZoom ?? _selectedZone.zoom,
        bearing: _mapViewBearing,
        pitch: _mapViewTilt,
      );
    }
    return Listener(
      onPointerDown: (_) => _cancelMapEntryCentering(),
      onPointerSignal: (_) => _cancelMapEntryCentering(),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF101A34), Color(0xFF17213C), Color(0xFF0B1020)],
            stops: [0, 0.52, 1],
          ),
        ),
        child: Stack(
          children: [
            if (!_useMapLibre && _showReliefContours)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _AlpineReliefPainter()),
                ),
              ),
            Positioned.fill(
              child: _useMapLibre && !_mapLibreFailed
                  ? RepaintBoundary(
                      child: mapbox.MapWidget(
                        key: ValueKey(styleGeneration),
                        viewport: _mapboxInitialViewport,
                        styleUri: styleUri,
                        onMapCreated: (controller) {
                          if (_mapStyleGeneration == styleGeneration) {
                            _handleMapLibreCreated(controller);
                          }
                        },
                        onStyleLoadedListener: (_) {
                          if (_mapStyleGeneration == styleGeneration) {
                            _resetMapLibreLiveRevisions();
                            _slopesSourceGuard.reset();
                            _mapboxTerrainDiagnosticTimer?.cancel();
                            _mapLibreStyleEpoch++;
                            _mapLibreStyleLoaded = true;
                            _mapLibreStyleReady = false;
                            unawaited(_handleMapLibreStyleLoaded());
                          }
                        },
                        onCameraChangeListener: (event) {
                          if (_mapStyleGeneration == styleGeneration) {
                            _handleMapLibreCameraMove(event.cameraState);
                          }
                        },
                        onMapIdleListener: (_) {
                          if (_mapStyleGeneration == styleGeneration) {
                            _handleMapLibreCameraIdle();
                          }
                        },
                        onMapLoadErrorListener: (event) {
                          debugPrint('Mapbox map load error: ${event.message}');
                          if (_mapStyleGeneration == styleGeneration &&
                              event.type == mapbox.MapLoadErrorType.STYLE) {
                            _fallbackFromMapLibre(
                              'Mapbox style failed: ${event.message}',
                            );
                          }
                        },
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (!_useMapLibre || _mapLibreFailed)
              Positioned.fill(
                child: RepaintBoundary(
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _mapViewCenter,
                      initialZoom: (_mapViewZoom ?? _selectedZone.zoom).clamp(
                        4.0,
                        17.5,
                      ),
                      minZoom: 4,
                      maxZoom: 17.5,
                      backgroundColor: Colors.transparent,
                      onTap: (_, _) {
                        _clearSelectedMapFeature();
                        _clearSelectedFriend();
                      },
                      onMapEvent: (event) {
                        if (isManualLiveFriendPan(event)) {
                          _clearSelectedFriend();
                        }
                      },
                      onMapReady: () {
                        if (!mounted || _useMapLibre) return;
                        _fallbackMapReady = true;
                        if (_selectedTab != 2) return;
                        final selected = _selectedFriendUid;
                        final friend = selected == null
                            ? null
                            : _liveFriendWithUid(selected);
                        if (friend != null) _followSelectedFriend(friend);
                      },
                      onPositionChanged: (camera, hasGesture) {
                        _mapViewCenter = camera.center;
                        _mapViewZoom = camera.zoom;
                        if (hasGesture) _pendingManualResortMove = true;
                        _scheduleResortViewportUpdate();
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName:
                            'com.example.flutter_application_ski',
                      ),
                      MarkerLayer(markers: _fallbackResortMarkers),
                      Positioned.fill(
                        child: ValueListenableBuilder<SkiMapCategory?>(
                          valueListenable: _selectedSkiCategory,
                          builder: (context, category, child) => Stack(
                            fit: StackFit.expand,
                            children: [
                              PolylineLayer(
                                polylines: _mapGlowPolylines,
                                simplificationTolerance: 0.8,
                              ),
                              SkiMapSelectableLayer(
                                onTap: _handleMapFeatureTap,
                                polylines: _mapPolylines,
                              ),
                              IgnorePointer(
                                child: PolylineLayer<_MapFeature>(
                                  polylines: _selectedMapPolylines,
                                  simplificationTolerance: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Builder(
                        builder: (context) => MarkerLayer(
                          markers: _skiLabelMarkers(MapCamera.of(context)),
                        ),
                      ),
                      Positioned.fill(
                        child: ValueListenableBuilder<_LiveMapSnapshot>(
                          valueListenable: _liveMapSnapshot,
                          builder: (context, live, child) => Stack(
                            fit: StackFit.expand,
                            children: [
                              if (live.trackSegments.any(
                                (segment) => segment.length > 1,
                              ))
                                PolylineLayer(
                                  simplificationTolerance: 0.8,
                                  polylines: [
                                    for (final segment in live.trackSegments)
                                      if (segment.length > 1)
                                        Polyline(
                                          points: segment,
                                          color: _champagne.withValues(
                                            alpha: 0.3,
                                          ),
                                          strokeWidth: 8,
                                        ),
                                    for (final segment in live.trackSegments)
                                      if (segment.length > 1)
                                        Polyline(
                                          points: segment,
                                          color: _champagne,
                                          strokeWidth: 4,
                                        ),
                                  ],
                                ),
                              if (live.position != null &&
                                  live.accuracyM != null)
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: live.position!,
                                      radius: math.max(
                                        8,
                                        math.min(live.accuracyM!, 200),
                                      ),
                                      useRadiusInMeter: true,
                                      color: _alpineBlue.withValues(alpha: 0.1),
                                      borderColor: _alpineBlue.withValues(
                                        alpha: 0.65,
                                      ),
                                      borderStrokeWidth: 1.5,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ValueListenableBuilder<List<Marker>>(
                          valueListenable: _friendMarkersNotifier,
                          builder: (context, markers, child) =>
                              MarkerLayer(markers: markers),
                        ),
                      ),
                      Positioned.fill(
                        child: ValueListenableBuilder<_NavigationPlan?>(
                          valueListenable: _navigationPlanNotifier,
                          builder: (context, plan, child) {
                            if (plan == null) return const SizedBox.shrink();
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                PolylineLayer(
                                  polylines: plan.polylines,
                                  simplificationTolerance: 0.8,
                                ),
                                MarkerLayer(markers: plan.markers),
                              ],
                            );
                          },
                        ),
                      ),
                      Positioned.fill(
                        child: ValueListenableBuilder<_LiveMapSnapshot>(
                          valueListenable: _liveMapSnapshot,
                          builder: (context, live, child) => MarkerLayer(
                            markers: [
                              if (live.position case final position?)
                                userLocationFallbackMarker(
                                  position,
                                  _profileUsername,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_useMapLibre && !_mapLibreFailed && _selectedFriendUid != null)
              Positioned.fill(
                child: ValueListenableBuilder<_Friend?>(
                  valueListenable: _selectedFriendNotifier,
                  builder: (context, friend, child) {
                    if (friend == null) return const SizedBox.shrink();
                    return ValueListenableBuilder<Offset?>(
                      valueListenable: _selectedFriendMapboxOffset,
                      child: RepaintBoundary(
                        child: LiveFriendMapPin(
                          key: ValueKey(friend.uid),
                          username: friend.username,
                          avatar: _AlpineAvatar(
                            username: friend.username,
                            avatarIndex: friend.avatarIndex,
                            photoBytes: friend.photoBytes,
                            size: 38,
                          ),
                          isLive: friend.isLive,
                          selected: true,
                          onTap: () => _showFriendDetailsByUid(friend.uid),
                        ),
                      ),
                      builder: (context, offset, child) {
                        if (offset == null) return const SizedBox.shrink();
                        return Stack(
                          children: [
                            Positioned(
                              left: offset.dx - liveFriendPinExtent / 2,
                              top: offset.dy - liveFriendPinExtent,
                              child: child!,
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            Positioned.fill(child: MapEdgeZoom(onZoom: _zoomMap)),
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Expanded(
                    child: ResortSearch(
                      index: _resortIndex,
                      error: _resortIndexError,
                      onSelected: _selectIndexedResort,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FavoriteResortsButton(
                    index: _resortIndex,
                    currentResort: _selectedIndexedResort ?? _gpsResort,
                    favoriteIds: _favoriteResortIds,
                    enabled:
                        _accountLoaded &&
                        !_accountDeletionInProgress &&
                        !_accountDeletionBusy,
                    onToggle: _toggleFavoriteResort,
                    onOpenMap: _selectIndexedResort,
                    onOpenWeather: _openFavoriteWeather,
                  ),
                ],
              ),
            ),
            Positioned(
              top: 64,
              left: 16,
              right: 16,
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Toggle map perspective',
                      child: _MapActionChip(
                        icon: Icons.view_in_ar,
                        label: _is3DEnabled ? '3D' : '2D',
                        active: _is3DEnabled,
                        onTap: () => unawaited(_toggleMapPerspective()),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _MapActionChip(
                      icon: Icons.explore,
                      label: 'N',
                      active: false,
                      onTap: _resetMapBearing,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 112,
              left: 16,
              child: ValueListenableBuilder<_LiveMapSnapshot>(
                valueListenable: _liveMapSnapshot,
                builder: (context, live, child) => _MapActionChip(
                  icon: live.hasRealGpsFix
                      ? Icons.gps_fixed
                      : Icons.gps_not_fixed,
                  label: live.locationStatus,
                  active: live.hasRealGpsFix,
                  onTap: _retryLiveGps,
                ),
              ),
            ),
            Positioned(
              top: 112,
              right: 16,
              child: _MapActionChip(
                icon: Icons.my_location,
                label: 'My location',
                active: false,
                onTap: _centerOnActiveZone,
              ),
            ),
            Positioned(
              top: 160,
              left: 16,
              child: _MapActionChip(
                icon: Icons.list_alt,
                label: 'Pistes & Lifts',
                active: false,
                onTap: _showPisteLiftStatus,
              ),
            ),
            if (!_useMapLibre || _mapLibreFailed)
              Positioned(
                top: 160,
                right: 16,
                child: _MapActionChip(
                  icon: Icons.terrain,
                  label: _showReliefContours ? 'Contours ON' : 'Contours OFF',
                  active: _showReliefContours,
                  onTap: () => setState(
                    () => _showReliefContours = !_showReliefContours,
                  ),
                ),
              ),
            Positioned(
              top: _selectedMapFeature == null ? 204 : 294,
              left: 16,
              child: ValueListenableBuilder<SkiMapCategory?>(
                valueListenable: _selectedSkiCategory,
                builder: (context, category, child) => SkiMapCategorySelector(
                  selected: category,
                  onSelected: _selectSkiCategory,
                ),
              ),
            ),
            MapAttribution(
              above: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<_NavigationPlan?>(
                    valueListenable: _navigationPlanNotifier,
                    builder: (context, plan, child) => plan == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _NavigationGuideCard(
                              plan: plan,
                              onClear: _clearNavigation,
                              onStart: () =>
                                  unawaited(_ensureLocationTracking()),
                            ),
                          ),
                  ),
                  if (_selectedMapFeature != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildMapFeatureCallout(_selectedMapFeature!),
                    ),
                  if (_selectedFriendUid != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: _buildSelectedFriendCard(),
                      ),
                    ),
                  if ((!_useMapLibre || _mapLibreFailed) &&
                      _mapFailureReason != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: _obsidian.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          '${_mapFailureReason!} Showing the fallback map.',
                          style: const TextStyle(color: _ivory, fontSize: 11),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _suspendMapTab() {
    _clearSelectedMapFeature();
    _stopWatchingFriend();
    _friendCameraQueue.cancel();
    _fallbackFollowAnimation?.stop();
    final controller = _mapLibreController;
    if (controller != null) unawaited(_cancelFriendCameraAnimation(controller));
    _cancelMapEntryCentering();
    _deferredFriendTarget = null;
    _mapboxTapGeneration++;
    _friendProjectionTimer?.cancel();
    _friendProjectionTimer = null;
    _friendProjectionPending = false;
    _resortViewportGeneration++;
    _resortViewportTimer?.cancel();
    _mapLibreLiveUpdateTimer?.cancel();
    _mapLibreLoadTimeout?.cancel();
    _mapboxTerrainDiagnosticTimer?.cancel();
    _mapInteractionGate.reset();
    _mapInteractionGate.begin('tab-hidden');
    if (!_isAppInForeground) _mapInteractionGate.begin('background');
  }

  void _resumeMapTab(int generation) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _selectedTab != 2 ||
          generation != _tabTransitionGeneration) {
        return;
      }
      _mapInteractionGate.end('tab-hidden');
      if (!_isAppInForeground) return;
      if (_visibleResortsDirty) _applyVisibleResortDatasets();
      if (_mapLibreStyleReady) {
        _startMapLibreLiveUpdates();
        unawaited(_refreshMapLibreSources());
        final controller = _mapLibreController;
        if (controller != null) _scheduleTerrainDiagnostic(controller);
      } else if (_mapLibreController != null) {
        _startMapLibreLoadTimeout();
      }
      _scheduleResortViewportUpdate();
      // Keep the camera as the user left it; lock-in resumes on the next
      // friend movement.
      if (_selectedFriendUid != null) _queueSelectedFriendProjection();
    });
  }

  void _selectMainTab(int index) {
    if (_accountDeletionInProgress || _accountDeletionBusy) return;
    if (index == _selectedTab) return;
    unawaited(HapticFeedback.selectionClick());
    final initialMapEntry = index == 2 && !_didInitialCameraSetup;
    if (initialMapEntry) {
      final uid = _selectedFriendUid;
      final friend = uid == null ? null : _liveFriendWithUid(uid);
      _prepareMapEntry(target: friend?.position);
    }
    _selectedTab = index;
    final generation = _tabTransitionGeneration;
    if (!_shouldTrackLocation) _stopLocationTracking();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _selectedTab != index ||
          generation != _tabTransitionGeneration) {
        return;
      }
      if (index == 1) _syncTelemetryResort();
      if (index == 2 && _selectedFriendUid != null) {
        _requestFriendWatch(_selectedFriendUid!);
      }
      if (index == 0 && _selectedHomeSection == _HomeSection.home) {
        _refreshHomeWeather();
      }
      if (_shouldTrackLocation) {
        if (initialMapEntry &&
            _selectedFriendUid == null &&
            !_hasRecentGpsFix) {
          unawaited(_centerMapOnEntry());
        } else {
          unawaited(_ensureLocationTracking());
        }
      } else {
        _stopLocationTracking();
      }
    });
  }

  Widget _buildHomeTab() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: HomeSectionBar(
          selectedIndex: _selectedHomeSection.index,
          enabled: !_accountDeletionInProgress && !_accountDeletionBusy,
          onSelected: (index) {
            final section = _HomeSection.values[index];
            if (section == _selectedHomeSection) return;
            setState(() => _selectedHomeSection = section);
            if (section == _HomeSection.home) {
              _refreshHomeWeather();
            }
            if (_shouldTrackLocation) {
              unawaited(_ensureLocationTracking());
            } else {
              _stopLocationTracking();
            }
          },
        ),
      ),
      Expanded(
        child: switch (_selectedHomeSection) {
          _HomeSection.home => _buildHomeOverviewTab(),
          _HomeSection.friends => _buildFriendsTab(),
          _HomeSection.weather => WeatherScreen(
            name: _selectedZone.name,
            location: _selectedZone.weatherLocation,
            latitude: _selectedZone.weatherPoint.latitude,
            longitude: _selectedZone.weatherPoint.longitude,
            elevationM: _selectedZone.weatherElevationM,
            resortIndex: _resortIndex,
            resortIndexError: _resortIndexError,
            initialResort: _weatherSelectedResort,
            onResortSelected: (resort) =>
                setState(() => _weatherSelectedResort = resort),
            homeResortId: _homeWeatherResortId,
            onToggleHome: _toggleSavedWeather,
            homePinEnabled:
                _accountLoaded &&
                !_accountDeletionInProgress &&
                !_accountDeletionBusy,
          ),
          _HomeSection.me => _buildAccountTab(),
        },
      ),
    ],
  );

  Widget _buildNonMapTab(int index) {
    final tab = switch (index) {
      0 => _buildHomeTab(),
      1 => _buildDashboardTab(),
      3 =>
        _sessions.isEmpty
            ? _buildHistoryTab()
            : HistoryScreen(
                extraCardBuilder: (session) => AnimatedBuilder(
                  animation: _strava,
                  builder: (context, _) {
                    final id = _strava.externalId(session.id);
                    final item = _strava.uploads
                        .where((item) => item.externalId == id)
                        .firstOrNull;
                    if (item == null) return const SizedBox.shrink();
                    return ListTile(
                      title: Text('Strava: ${item.status.name}'),
                      subtitle: item.error == null ? null : Text(item.error!),
                      trailing:
                          item.status == StravaUploadStatus.pending ||
                              item.status == StravaUploadStatus.failed
                          ? TextButton(
                              onPressed: () => unawaited(
                                _retryStravaUpload(session.id, item),
                              ),
                              child: const Text('Retry'),
                            )
                          : null,
                    );
                  },
                ),
                sessions: _sessions
                    .map(
                      (session) => HistorySession(
                        id: session.completedAt
                            .toUtc()
                            .microsecondsSinceEpoch
                            .toString(),
                        name: session.zoneName,
                        dateLabel: _formatSessionDate(session.completedAt),
                        durationLabel: _formatDuration(session.durationSeconds),
                        distanceKm: session.totalDistanceKm,
                        simplifiedRouteSegments:
                            session.simplifiedRouteSegments,
                        downhillDistanceKm: session.downhillDistanceKm,
                        verticalDropM: session.verticalDropM,
                        averageSpeedKmh: session.averageSpeedKmh,
                        maxSpeedKmh: session.maxSpeedKmh,
                        route: session.trackPoints,
                        samples: session.historyPoints,
                        runs: session.runs,
                        downhillSeconds: session.downhillSeconds,
                        movingSeconds: session.movingSeconds,
                        elapsedSeconds:
                            session.startedAt == null ||
                                session.completedAt.isBefore(session.startedAt!)
                            ? null
                            : session.completedAt
                                  .difference(session.startedAt!)
                                  .inSeconds,
                        weather: session.weather,
                        onDetails: () =>
                            _showSessionDetail(session, allowDelete: false),
                        onDelete: () => _deleteSession(session),
                      ),
                    )
                    .toList(),
              ),
      _ => const SizedBox.shrink(),
    };
    return SpaceBackground(child: RepaintBoundary(child: tab));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_midnight, _obsidian],
            ),
          ),
        ),
        title: const Text.rich(
          TextSpan(
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: _ivory,
              fontFamily: krvrDisplayFontFamily,
            ),
            children: [
              TextSpan(
                text: 'K',
                style: TextStyle(color: _champagne),
              ),
              TextSpan(text: 'rvr'),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _FrostedGlass(
              borderRadius: BorderRadius.circular(18),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tint: _slatePanel.withValues(alpha: 0.72),
              child: Row(
                children: [
                  const Icon(
                    Icons.battery_charging_full,
                    size: 16,
                    color: _champagne,
                  ),
                  const SizedBox(width: 4),
                  ValueListenableBuilder<int?>(
                    valueListenable: _batteryPercentNotifier,
                    builder: (context, batteryPercent, child) => Text(
                      batteryPercent == null ? '--' : '$batteryPercent%',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ivory,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RetainedTabStack(
            selectedIndex: _selectedTabNotifier,
            keepOnReselect: const {2},
            builders: [
              (_) => _buildNonMapTab(0),
              (_) => _buildNonMapTab(1),
              (_) => _buildMapTab(),
              (_) => _buildNonMapTab(3),
            ],
          ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_obsidian, Colors.transparent],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: RepaintBoundary(
        child: ValueListenableBuilder<int>(
          valueListenable: _selectedTabNotifier,
          builder: (context, selected, child) => _FloatingPillNavigationBar(
            selectedIndex: selected,
            destinations: const [
              _PillNavItem(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home_outlined,
                label: 'Home',
              ),
              _PillNavItem(
                icon: Icons.speed_outlined,
                selectedIcon: Icons.speed_outlined,
                label: 'Telemetry',
              ),
              _PillNavItem(
                icon: Icons.map_outlined,
                selectedIcon: Icons.map_outlined,
                label: 'Map',
              ),
              _PillNavItem(
                icon: Icons.history_outlined,
                selectedIcon: Icons.history_outlined,
                label: 'History',
              ),
            ],
            onSelected: _selectMainTab,
          ),
        ),
      ),
    );
  }
}

class _FloatingPillNavigationBar extends StatefulWidget {
  final int selectedIndex;
  final List<_PillNavItem> destinations;
  final ValueChanged<int> onSelected;

  const _FloatingPillNavigationBar({
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  @override
  State<_FloatingPillNavigationBar> createState() =>
      _FloatingPillNavigationBarState();
}

class _FloatingPillNavigationBarState
    extends State<_FloatingPillNavigationBar> {
  int? _pressedIndex;

  @override
  Widget build(BuildContext context) {
    const accent = SpacePalette.orange;
    final selectedIndex = widget.selectedIndex;
    final destinations = widget.destinations;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 7),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: KrvrLiquidGlassSurface(
          variant: KrvrLiquidGlassVariant.tabBar,
          borderRadius: BorderRadius.circular(36),
          blur: true,
          highContrast: selectedIndex != 2,
          backgroundGradient: selectedIndex == 2 ? krvrMapTabBarGradient : null,
          child: SizedBox(
            height: 74,
            child: AccentReflection(
              selectedIndex: selectedIndex,
              itemCount: destinations.length,
              accent: accent,
              horizontalInset: 7,
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: DraggableGlassTabStrip(
                  selectedIndex: selectedIndex,
                  itemCount: destinations.length,
                  onSelected: widget.onSelected,
                  pressed: _pressedIndex != null,
                  activeTint: selectedIndex == 2 ? accent : null,
                  child: Row(
                    children: [
                      for (var index = 0; index < destinations.length; index++)
                        Expanded(
                          child: _PillNavButton(
                            item: destinations[index],
                            selected: index == selectedIndex,
                            accent: accent,
                            onTap: () => widget.onSelected(index),
                            onPressedChanged: (pressed) {
                              final next = pressed ? index : null;
                              if (_pressedIndex != next) {
                                setState(() => _pressedIndex = next);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillNavButton extends StatelessWidget {
  final _PillNavItem item;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final ValueChanged<bool> onPressedChanged;

  const _PillNavButton({
    required this.item,
    required this.selected,
    required this.accent,
    required this.onTap,
    required this.onPressedChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onPressedChanged(true),
        onTapUp: (_) => onPressedChanged(false),
        onTapCancel: () => onPressedChanged(false),
        onTap: onTap,
        child: AnimatedContainer(
          duration: krvrGlassMotionDuration(
            context,
            const Duration(milliseconds: 180),
          ),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(29),
            color: selected
                ? Colors.transparent
                : Colors.white.withValues(alpha: 0.001),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.04 : 1,
                duration: krvrGlassMotionDuration(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: Curves.easeOutCubic,
                child: Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 20,
                  color: selected ? Colors.white : const Color(0xFFE6ECF5),
                  shadows: [
                    const Shadow(color: Color(0x8C000000), blurRadius: 4),
                    if (selected)
                      Shadow(
                        color: accent.withValues(alpha: 0.45),
                        blurRadius: 8,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: krvrGlassMotionDuration(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: Curves.easeOutCubic,
                style: TextStyle(
                  color: selected ? Colors.white : const Color(0xFFE6ECF5),
                  fontSize: 9,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  letterSpacing: selected ? 0.2 : 0,
                  shadows: const [
                    Shadow(color: Color(0x8C000000), blurRadius: 4),
                  ],
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LuxuryScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _LuxuryScaleButton({required this.child, required this.onTap});

  @override
  State<_LuxuryScaleButton> createState() => _LuxuryScaleButtonState();
}

class _LuxuryScaleButtonState extends State<_LuxuryScaleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        unawaited(HapticFeedback.lightImpact());
        widget.onTap();
      },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: krvrGlassMotionDuration(
          context,
          const Duration(milliseconds: 160),
        ),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _MapActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _MapActionChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return KrvrGlassPressEffect(
      builder: (context, pressed) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(HapticFeedback.lightImpact());
          onTap();
        },
        child: _FrostedGlass(
          borderRadius: BorderRadius.circular(14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          pressed: pressed,
          tint: active
              ? _champagne.withValues(alpha: 0.12)
              : _charcoal.withValues(alpha: 0.76),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: active ? _champagne : _alpineBlue),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? _ivory : _mutedSlate,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlpineAvatar extends StatelessWidget {
  final String username;
  final int avatarIndex;
  final Uint8List? photoBytes;
  final double size;

  const _AlpineAvatar({
    required this.username,
    required this.avatarIndex,
    required this.photoBytes,
    required this.size,
  });

  String _initials() {
    final parts = username.trim().split(RegExp(r'\s+'));
    final initials = parts
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.substring(0, 1).toUpperCase())
        .join();
    return initials.isEmpty ? 'S' : initials;
  }

  Widget _presetAvatar() {
    final color = _avatarColors[avatarIndex % _avatarColors.length];
    if (avatarIndex % 4 == 3) {
      return Container(
        color: color,
        alignment: Alignment.center,
        child: Text(
          _initials(),
          style: TextStyle(
            color: _ivory,
            fontSize: size * 0.34,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      );
    }
    return Container(
      color: color,
      alignment: Alignment.center,
      child: Icon(
        _avatarIcons[avatarIndex % _avatarIcons.length],
        color: _ivory,
        size: size * 0.52,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fallback = _presetAvatar();
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.045),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _alpineBlue.withValues(alpha: 0.24),
        border: Border.all(
          color: _alpineBlue.withValues(alpha: 0.72),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _alpineBlue.withValues(alpha: 0.22),
            blurRadius: size * 0.22,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipOval(
        child: photoBytes == null
            ? fallback
            : Image.memory(
                photoBytes!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      ),
    );
  }
}

class _LeaderboardCard extends StatelessWidget {
  final FriendLeaderboardEntry entry;
  final int rank;
  final _Friend? friend;
  final VoidCallback onTap;

  const _LeaderboardCard({
    required this.entry,
    required this.rank,
    required this.friend,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isPodium = rank <= 3;
    final rankColor = isPodium ? _champagne : _mutedSlate;
    return Semantics(
      button: true,
      label: 'View ${entry.username}, ${_friendLocationStatus(friend)}',
      child: _LuxuryScaleButton(
        onTap: onTap,
        child: _LuxurySurface(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          borderRadius: BorderRadius.circular(17),
          accent: isPodium ? _champagne : null,
          child: Row(
            children: [
              SizedBox(
                width: 27,
                child: Text(
                  rank.toString().padLeft(2, '0'),
                  style: TextStyle(
                    color: rankColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              _AlpineAvatar(
                username: entry.username,
                avatarIndex: entry.avatarIndex,
                photoBytes: entry.photoBytes,
                size: 42,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ivory,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _friendLocationStatus(friend),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _mutedSlate,
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: _friendLocationStatus(friend),
                child: Icon(
                  friend == null
                      ? Icons.location_off_outlined
                      : friend!.isLive
                      ? Icons.my_location
                      : Icons.history,
                  color: friend == null
                      ? _mutedSlate
                      : friend!.isLive
                      ? _alpineBlue
                      : _champagne,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${entry.downhillDistanceKm.toStringAsFixed(1)} km',
                    style: TextStyle(
                      color: isPodium ? _champagne : _ivory,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${entry.verticalDropM} m  ·  ${entry.maxSpeedKmh.toStringAsFixed(0)} km/h',
                    style: const TextStyle(
                      color: _mutedSlate,
                      fontSize: 8,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigationGuideCard extends StatelessWidget {
  final _NavigationPlan plan;
  final VoidCallback onClear;
  final VoidCallback onStart;

  const _NavigationGuideCard({
    required this.plan,
    required this.onClear,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _charcoal.withValues(alpha: 0.97),
            _slatePanel.withValues(alpha: 0.96),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.navigation, color: _champagne, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TO ${plan.destinationName.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ivory,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Text(
                _formatNavigationDistance(plan.distanceMeters),
                style: const TextStyle(
                  color: _champagne,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Tooltip(
                message: 'Clear route',
                child: _LuxuryScaleButton(
                  onTap: onClear,
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.close, color: _mutedSlate, size: 18),
                  ),
                ),
              ),
            ],
          ),
          const Text(
            'Approximate guidance · piste status is not live',
            style: TextStyle(color: _mutedSlate, fontSize: 10),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < plan.steps.length; index++) ...[
            if (index > 0) const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(plan.steps[index].icon, color: _alpineBlue, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.steps[index].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ivory,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        plan.steps[index].detail,
                        style: const TextStyle(
                          color: _mutedSlate,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: onStart,
                  child: const Text('Start guidance'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextButton(
                  onPressed: onClear,
                  child: const Text('Close route'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PisteLiftStatusSheet extends StatelessWidget {
  final List<_MapFeature> features;
  final bool isLoading;
  final ValueChanged<_MapFeature> onNavigate;

  const _PisteLiftStatusSheet({
    required this.features,
    required this.isLoading,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final orderedFeatures = sortSkiMapFeatures(features);
    final pistes = orderedFeatures.where((feature) => !feature.isLift).length;
    final lifts = orderedFeatures.length - pistes;
    return SafeArea(
      top: false,
      child: Container(
        height: size.height * 0.84,
        margin: const EdgeInsets.fromLTRB(8, 24, 8, 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_charcoal, _obsidian],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  const Icon(Icons.terrain, color: _champagne),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pistes & Lifts',
                          style: TextStyle(
                            color: _ivory,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'GeoJSON map data · operational status may change',
                          style: TextStyle(color: _mutedSlate, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: _mutedSlate),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  isLoading
                      ? 'Loading piste and lift data…'
                      : '${orderedFeatures.any((feature) => feature.sector.contains('Samnaun')) ? 'Ischgl + Samnaun' : 'Ischgl'}  ·  $pistes piste routes  ·  $lifts lifts  ·  Status is not live',
                  style: const TextStyle(
                    color: _alpineBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.10)),
            Expanded(
              child: isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: _champagne),
                    )
                  : orderedFeatures.isEmpty
                  ? const Center(
                      child: Text(
                        'No piste or lift features were found.',
                        style: TextStyle(color: _mutedSlate),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: orderedFeatures.length,
                      itemBuilder: (context, index) {
                        final feature = orderedFeatures[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                          decoration: BoxDecoration(
                            color: _slatePanel.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.09),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                feature.isLift
                                    ? Icons.cable
                                    : Icons.downhill_skiing,
                                color: feature.isLift
                                    ? _champagne
                                    : _colorForDifficulty(feature.difficulty),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${feature.number} · ${feature.displayName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _ivory,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${feature.sector}  ·  ${feature.typeLabel}  ·  Status: ${feature.statusLabel}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _mutedSlate,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              _LuxuryScaleButton(
                                onTap: () => onNavigate(feature),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [_champagne, _warmAmber],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.navigation,
                                        size: 14,
                                        color: _obsidian,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Navigate',
                                        style: TextStyle(
                                          color: _obsidian,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyAccountScreen extends StatefulWidget {
  final User user;
  final _AccountProfile profile;
  final ValueListenable<_CloudSyncStatus> cloudSyncStatus;
  final StravaService strava;
  final Future<_AccountProfile> Function() onEditProfile;
  final Future<void> Function() onCheckForUpdates;
  final GitHubUpdateController updateController;
  final Future<void> Function() onSignOut;
  final int qualifyingActivities;

  const _MyAccountScreen({
    required this.user,
    required this.profile,
    required this.cloudSyncStatus,
    required this.strava,
    required this.onEditProfile,
    required this.onCheckForUpdates,
    required this.updateController,
    required this.onSignOut,
    required this.qualifyingActivities,
  });

  @override
  State<_MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<_MyAccountScreen> {
  late _AccountProfile _profile = widget.profile;
  KrvrRank get _rank => KrvrRank.forCount(widget.qualifyingActivities);
  final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  Future<void> _editProfile() async {
    final updatedProfile = await widget.onEditProfile();
    if (mounted) setState(() => _profile = updatedProfile);
  }

  Future<void> _confirmSignOut() async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _slatePanel,
        title: const Text('Sign out?'),
        content: const Text(
          'Your ski history is saved to your account and will be available when you sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Sign Out',
              style: TextStyle(color: _intermediateCoral),
            ),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !mounted) return;
    Navigator.of(context).pop();
    await widget.onSignOut();
  }

  String _syncLabel(_CloudSyncStatus status) => switch (status) {
    _CloudSyncStatus.checking => 'Checking Cloud Firestore',
    _CloudSyncStatus.syncing => 'Syncing account data',
    _CloudSyncStatus.synced => 'Account data synced',
    _CloudSyncStatus.issue => 'Sync issue · latest save may be pending',
  };

  Color _syncColor(_CloudSyncStatus status) => switch (status) {
    _CloudSyncStatus.checking => _mutedSlate,
    _CloudSyncStatus.syncing => _champagne,
    _CloudSyncStatus.synced => _alpineBlue,
    _CloudSyncStatus.issue => _intermediateCoral,
  };

  IconData _syncIcon(_CloudSyncStatus status) => switch (status) {
    _CloudSyncStatus.checking => Icons.cloud_outlined,
    _CloudSyncStatus.syncing => Icons.cloud_sync_outlined,
    _CloudSyncStatus.synced => Icons.cloud_done_outlined,
    _CloudSyncStatus.issue => Icons.cloud_off_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _obsidian,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'MY ACCOUNT',
          style: TextStyle(
            color: _ivory,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            fontFamily: krvrDisplayFontFamily,
          ),
        ),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_midnight, _obsidian],
            ),
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_deepNight, _obsidian, _midnight],
            stops: [0, 0.56, 1],
          ),
        ),
        child: SafeArea(
          top: false,
          child: RepaintBoundary(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
              children: [
                _LuxurySurface(
                  borderRadius: BorderRadius.circular(22),
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      _AlpineAvatar(
                        username: _profile.username,
                        avatarIndex: _profile.avatarIndex,
                        photoBytes: _profile.photoBytes,
                        size: 58,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _profile.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _ivory,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _rank.label.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _champagne,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () => showRankInfoDialog(
                                    context,
                                    widget.qualifyingActivities,
                                  ),
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: _mutedSlate,
                                        width: 1,
                                      ),
                                    ),
                                    child: const Text(
                                      '?',
                                      style: TextStyle(
                                        color: _mutedSlate,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _LuxuryScaleButton(
                        onTap: () => unawaited(_editProfile()),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: const Icon(
                            Icons.edit_outlined,
                            color: _ivory,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _LuxurySurface(
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ACCOUNT DETAILS',
                        style: TextStyle(
                          color: _champagne,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _AccountDetailRow(
                        label: 'EMAIL',
                        value: widget.user.email ?? 'No email address',
                        icon: Icons.mail_outline,
                      ),
                      const SizedBox(height: 14),
                      _AccountDetailRow(
                        label: 'DATE OF BIRTH',
                        value: _profile.birthDate == null
                            ? 'Not set'
                            : '${MaterialLocalizations.of(context).formatMediumDate(_profile.birthDate!)} · '
                                  '${ageInYears(_profile.birthDate!, DateTime.now())} years',
                        icon: Icons.cake_outlined,
                      ),
                      const SizedBox(height: 8),
                      PasswordResetAction(
                        email: widget.user.email,
                        supportsPassword: widget.user.providerData.any(
                          (provider) => provider.providerId == 'password',
                        ),
                        sendResetEmail: (email) async {
                          final auth = FirebaseAuth.instance;
                          if (auth.currentUser?.uid != widget.user.uid) {
                            throw FirebaseAuthException(
                              code: 'user-token-expired',
                            );
                          }
                          await auth.sendPasswordResetEmail(email: email);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                StravaAccountCard(service: widget.strava),
                const SizedBox(height: 14),
                RepaintBoundary(
                  child: ValueListenableBuilder<_CloudSyncStatus>(
                    valueListenable: widget.cloudSyncStatus,
                    builder: (context, status, child) => _LuxurySurface(
                      borderRadius: BorderRadius.circular(18),
                      padding: const EdgeInsets.all(15),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutCubic,
                        child: Row(
                          key: ValueKey(status),
                          children: [
                            Icon(
                              _syncIcon(status),
                              color: _syncColor(status),
                              size: 21,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'CLOUD SYNC',
                                    style: TextStyle(
                                      color: _mutedSlate,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _syncLabel(status),
                                    style: TextStyle(
                                      color: _syncColor(status),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _LuxuryScaleButton(
                  onTap: () => unawaited(widget.onCheckForUpdates()),
                  child: _LuxurySurface(
                    borderRadius: BorderRadius.circular(16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.system_update_alt_rounded,
                          color: _champagne,
                          size: 20,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: widget.updateController,
                            builder: (context, _) {
                              final update = widget.updateController;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    update.isDownloading
                                        ? 'UPDATE IN PROGRESS'
                                        : 'CHECK FOR UPDATES',
                                    style: const TextStyle(
                                      color: _ivory,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FutureBuilder<PackageInfo>(
                                    future: _packageInfo,
                                    builder: (context, snapshot) => Text(
                                      update.isDownloading
                                          ? update.totalBytes > 0
                                                ? update.receivedBytes >=
                                                          update.totalBytes
                                                      ? 'Preparing installer · tap for details'
                                                      : 'Downloading ${(100 * update.receivedBytes / update.totalBytes).clamp(0, 100).round()}% · tap for details'
                                                : 'Downloading update · tap for details'
                                          : update.errorMessage != null
                                          ? 'Update failed · tap to check again'
                                          : snapshot.hasData
                                          ? 'Krvr v${snapshot.data!.version}+${snapshot.data!.buildNumber} · check GitHub Releases'
                                          : 'Check GitHub Releases for a newer APK',
                                      style: const TextStyle(
                                        color: _mutedSlate,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: _champagne.withValues(alpha: 0.75),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _LuxurySurface(
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LEGAL',
                        style: TextStyle(
                          color: _champagne,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Terms & Conditions'),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: _champagne,
                        ),
                        onTap: () => showLegalDocumentSheet(
                          context,
                          title: 'Terms & Conditions',
                          text: kTermsAndConditionsText,
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Privacy Policy'),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: _champagne,
                        ),
                        onTap: () => showLegalDocumentSheet(
                          context,
                          title: 'Privacy Policy',
                          text: kPrivacyPolicyText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _LuxuryScaleButton(
                  onTap: () => unawaited(_confirmSignOut()),
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF4A222B), Color(0xFF29171D)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _intermediateCoral.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          color: _intermediateCoral,
                          size: 18,
                        ),
                        SizedBox(width: 9),
                        Text(
                          'SIGN OUT',
                          style: TextStyle(
                            color: _ivory,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GitHubUpdateController extends ChangeNotifier {
  GitHubRelease? release;
  String? currentVersion;
  bool isDownloading = false;
  int receivedBytes = 0;
  int totalBytes = -1;
  String? errorMessage;
  bool installerOpened = false;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void prepare(GitHubRelease selectedRelease, String installedVersion) {
    if (isDownloading) return;
    if (release?.tagName != selectedRelease.tagName ||
        release?.apkAssetUrl != selectedRelease.apkAssetUrl) {
      receivedBytes = 0;
      totalBytes = -1;
      errorMessage = null;
      installerOpened = false;
    }
    release = selectedRelease;
    currentVersion = installedVersion;
    _notify();
  }

  Future<void> start(
    GitHubRelease selectedRelease,
    String installedVersion,
    Future<void> Function(void Function(int, int)) install,
  ) async {
    if (isDownloading) return;
    release = selectedRelease;
    currentVersion = installedVersion;
    isDownloading = true;
    receivedBytes = 0;
    totalBytes = -1;
    errorMessage = null;
    installerOpened = false;
    _notify();
    try {
      await install((received, total) {
        receivedBytes = received;
        totalBytes = total;
        _notify();
      });
      installerOpened = true;
    } on Object catch (error, stackTrace) {
      debugPrint('Update installation failed: $error\n$stackTrace');
      errorMessage = error is GitHubUpdateException
          ? error.message
          : 'Update failed. Please try again.';
    } finally {
      isDownloading = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class GitHubUpdateDialog extends StatefulWidget {
  const GitHubUpdateDialog({
    super.key,
    required this.release,
    required this.currentVersion,
    required this.canInstall,
    required this.controller,
    required this.onInstall,
  });

  final GitHubRelease release;
  final String currentVersion;
  final bool canInstall;
  final GitHubUpdateController controller;
  final Future<void> Function(
    void Function(int receivedBytes, int totalBytes) onProgress,
  )
  onInstall;

  @override
  State<GitHubUpdateDialog> createState() => _GitHubUpdateDialogState();
}

class _GitHubUpdateDialogState extends State<GitHubUpdateDialog> {
  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final update = widget.controller;
      final notes = widget.release.body.isEmpty
          ? 'No release notes were provided.'
          : widget.release.body.length <= 3200
          ? widget.release.body
          : '${widget.release.body.substring(0, 3200)}\n\n[Release notes trimmed]';
      final progress = update.totalBytes > 0
          ? (update.receivedBytes / update.totalBytes)
                .clamp(0.0, 1.0)
                .toDouble()
          : null;

      return AlertDialog(
        backgroundColor: _slatePanel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: _champagne.withValues(alpha: 0.42)),
        ),
        title: const Row(
          children: [
            Icon(Icons.system_update_alt_rounded, color: _champagne),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Update available',
                style: TextStyle(color: _ivory, fontSize: 17),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 430),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${widget.currentVersion}  →  ${widget.release.tagName}',
                  style: const TextStyle(
                    color: _champagne,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.release.name != widget.release.tagName) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.release.name,
                    style: const TextStyle(color: _ivory, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 14),
                const Text(
                  'RELEASE NOTES',
                  style: TextStyle(
                    color: _mutedSlate,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  notes,
                  style: const TextStyle(
                    color: _ivory,
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
                if (!widget.canInstall) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'In-app APK installation is only available on Android.',
                    style: TextStyle(color: _warmAmber, fontSize: 11),
                  ),
                ] else if (!widget.release.hasApk) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'This release does not include an APK asset yet.',
                    style: TextStyle(color: _warmAmber, fontSize: 11),
                  ),
                ],
                if (update.isDownloading) ...[
                  const SizedBox(height: 18),
                  LinearProgressIndicator(
                    value: progress,
                    color: _champagne,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    update.totalBytes > 0
                        ? '${_formatSize(update.receivedBytes)} / ${_formatSize(update.totalBytes)}'
                        : '${_formatSize(update.receivedBytes)} downloaded',
                    style: const TextStyle(color: _mutedSlate, fontSize: 10),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    update.totalBytes > 0 &&
                            update.receivedBytes >= update.totalBytes
                        ? 'Preparing the Android installer…'
                        : 'Android will ask you to confirm installation.',
                    style: const TextStyle(color: _mutedSlate, fontSize: 10),
                  ),
                ],
                if (update.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    update.errorMessage!,
                    style: const TextStyle(
                      color: _intermediateCoral,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
                if (update.installerOpened) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Android installer opened. Confirm installation to finish updating.',
                    style: TextStyle(color: _ivory, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              update.isDownloading
                  ? 'Hide'
                  : update.installerOpened
                  ? 'Close'
                  : 'Later',
              style: const TextStyle(color: _mutedSlate),
            ),
          ),
          FilledButton(
            onPressed:
                !update.isDownloading &&
                    widget.canInstall &&
                    widget.release.hasApk
                ? () => unawaited(
                    update.start(
                      widget.release,
                      widget.currentVersion,
                      widget.onInstall,
                    ),
                  )
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: _champagne,
              foregroundColor: _obsidian,
              disabledBackgroundColor: _mutedSlate.withValues(alpha: 0.2),
            ),
            child: Text(
              update.isDownloading
                  ? 'Downloading…'
                  : !widget.canInstall
                  ? 'Android only'
                  : widget.release.hasApk
                  ? 'Update Now'
                  : 'APK unavailable',
            ),
          ),
        ],
      );
    },
  );
}

class _AccountDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _AccountDetailRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _mutedSlate, size: 17),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _mutedSlate,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                value,
                style: const TextStyle(
                  color: _ivory,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountEditorSheet extends StatefulWidget {
  final String username;
  final int avatarIndex;
  final Uint8List? photoBytes;
  final DateTime? birthDate;
  final Future<void> Function(
    String username,
    int avatarIndex,
    Uint8List? photoBytes,
    DateTime? birthDate,
  )
  onSave;

  const _AccountEditorSheet({
    required this.username,
    required this.avatarIndex,
    required this.photoBytes,
    required this.birthDate,
    required this.onSave,
  });

  @override
  State<_AccountEditorSheet> createState() => _AccountEditorSheetState();
}

class _AccountEditorSheetState extends State<_AccountEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameController;
  late int _avatarIndex;
  Uint8List? _photoBytes;
  DateTime? _birthDate;
  bool _isPickingPhoto = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(text: widget.username);
    _avatarIndex = widget.avatarIndex;
    _photoBytes = widget.photoBytes;
    _birthDate = widget.birthDate;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _isPickingPhoto = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 84,
        maxWidth: 900,
        maxHeight: 900,
      );
      if (!mounted) return;
      if (photo == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No gallery photo selected. Choose an alpine avatar instead.',
            ),
          ),
        );
        return;
      }

      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
      });
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gallery is unavailable. Choose a preset avatar instead.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      await widget.onSave(
        _usernameController.text.trim(),
        _avatarIndex,
        _photoBytes,
        _birthDate,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          14,
          14,
          MediaQuery.viewInsetsOf(context).bottom + 14,
        ),
        child: _FrostedGlass(
          borderRadius: BorderRadius.circular(24),
          padding: const EdgeInsets.all(20),
          tint: _charcoal.withValues(alpha: 0.97),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MY ACCOUNT',
                    style: TextStyle(
                      color: _champagne,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _AlpineAvatar(
                        username: _usernameController.text,
                        avatarIndex: _avatarIndex,
                        photoBytes: _photoBytes,
                        size: 68,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _photoBytes == null
                              ? 'Choose a gallery photo or an alpine avatar.'
                              : 'Profile photo selected.',
                          style: const TextStyle(
                            color: _mutedSlate,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Choose photo from gallery',
                        onPressed: _isPickingPhoto ? null : _pickPhoto,
                        icon: _isPickingPhoto
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _champagne,
                                ),
                              )
                            : const Icon(
                                Icons.photo_library_outlined,
                                color: _champagne,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    children: List.generate(4, (index) {
                      return GestureDetector(
                        onTap: () => setState(() {
                          _avatarIndex = index;
                          _photoBytes = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  _avatarIndex == index && _photoBytes == null
                                  ? _champagne
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: _AlpineAvatar(
                            username: _usernameController.text,
                            avatarIndex: index,
                            photoBytes: null,
                            size: 42,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _usernameController,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(color: _ivory),
                    decoration: _accountInputDecoration(
                      'Username',
                      Icons.person_outline,
                    ),
                    validator: (value) =>
                        value == null || value.trim().length < 2
                        ? 'Enter a username with at least 2 characters.'
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  BirthDateField(
                    date: _birthDate,
                    enabled: !_isSaving,
                    onChanged: (date) => setState(() => _birthDate = date),
                    decoration: _accountInputDecoration(
                      'Date of birth (optional)',
                      Icons.cake_outlined,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: _champagne,
                        foregroundColor: _obsidian,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('Save account'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _accountInputDecoration(String label, IconData icon) =>
    InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _mutedSlate),
      prefixIcon: Icon(icon, color: _alpineBlue),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _champagne),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _intermediateCoral),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _intermediateCoral),
      ),
    );

class _AlpineReliefPainter extends CustomPainter {
  static final Paint _ridgePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1
    ..color = Colors.white.withValues(alpha: 0.09);
  static final Paint _secondaryRidgePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8
    ..color = Colors.white.withValues(alpha: 0.055);
  static Size? _cachedSize;
  static List<ui.Path> _ridgePaths = const [];
  static List<ui.Path> _secondaryRidgePaths = const [];

  @override
  void paint(Canvas canvas, Size size) {
    if (_cachedSize != size) _cachePaths(size);
    for (final path in _ridgePaths) {
      canvas.drawPath(path, _ridgePaint);
    }
    for (final path in _secondaryRidgePaths) {
      canvas.drawPath(path, _secondaryRidgePaint);
    }
  }

  static void _cachePaths(Size size) {
    final ridgePaths = <ui.Path>[];
    final secondaryRidgePaths = <ui.Path>[];
    for (
      double y = -_reliefStep;
      y <= size.height + _reliefStep;
      y += _reliefStep
    ) {
      final path = ui.Path();
      final secondaryPath = ui.Path();
      for (double x = 0; x <= size.width; x += 16) {
        final wave =
            math.sin((x * 0.018) + (y * 0.025)) * 14 +
            math.cos((x * 0.009) - (y * 0.012)) * 8;
        final secondaryWave =
            math.sin((x * 0.013) - (y * 0.018)) * 9 +
            math.cos((x * 0.022) + (y * 0.011)) * 5;
        if (x == 0) {
          path.moveTo(x, y + wave);
          secondaryPath.moveTo(x, y + _reliefStep / 2 + secondaryWave);
        } else {
          path.lineTo(x, y + wave);
          secondaryPath.lineTo(x, y + _reliefStep / 2 + secondaryWave);
        }
      }
      ridgePaths.add(path);
      secondaryRidgePaths.add(secondaryPath);
    }
    _cachedSize = size;
    _ridgePaths = ridgePaths;
    _secondaryRidgePaths = secondaryRidgePaths;
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HomeActivityValue extends StatelessWidget {
  const _HomeActivityValue({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Icon(icon, size: 17, color: _champagne),
        const SizedBox(height: 7),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _ivory,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: _mutedSlate,
            fontSize: 8,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ],
    ),
  );
}

class _PersonalRecordTile extends StatelessWidget {
  const _PersonalRecordTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: _slatePanel.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _champagne.withValues(alpha: 0.15)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, color: _champagne, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _mutedSlate,
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.35,
                ),
              ),
            ),
          ],
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _ivory,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _FrostedGlass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final bool pressed;

  const _FrostedGlass({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding = EdgeInsets.zero,
    this.tint,
    this.pressed = false,
  });

  @override
  Widget build(BuildContext context) {
    return KrvrLiquidGlassSurface(
      variant: KrvrLiquidGlassVariant.button,
      borderRadius: borderRadius,
      padding: padding,
      highContrast: true,
      tint: tint,
      pressed: pressed,
      child: child,
    );
  }
}

class _LuxurySurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? accent;

  const _LuxurySurface({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color:
              accent?.withValues(alpha: 0.14) ??
              Colors.white.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
          BoxShadow(
            color: _champagne.withValues(alpha: 0.045),
            blurRadius: 20,
            spreadRadius: -7,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius.subtract(
          const BorderRadius.all(Radius.circular(2)),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xBE0B1020),
                      Color(0xB814203B),
                      Color(0xC4141B2D),
                      Color(0xC0181426),
                    ],
                    stops: [0, 0.34, 0.72, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.86, -0.92),
                    radius: 1.15,
                    colors: [
                      _champagne.withValues(alpha: 0.10),
                      _champagne.withValues(alpha: 0.02),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.34, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.9, 0.95),
                    radius: 1.1,
                    colors: [
                      _glacierCyan.withValues(alpha: 0.12),
                      _glacierCyan.withValues(alpha: 0.02),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.32, 1],
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
            Positioned(
              top: 0,
              left: 22,
              right: 22,
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistorySessionCard extends StatelessWidget {
  final _SkiSession session;
  final int index;
  final String dateLabel;
  final String durationLabel;
  final VoidCallback onTap;

  const _HistorySessionCard({
    required this.session,
    required this.index,
    required this.dateLabel,
    required this.durationLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _LuxuryScaleButton(
      onTap: onTap,
      child: _LuxurySurface(
        borderRadius: BorderRadius.circular(20),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SESSION ${index.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          color: _champagne,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        dateLabel,
                        style: const TextStyle(
                          color: _mutedSlate,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        session.zoneName,
                        style: const TextStyle(
                          color: _champagne,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'DURATION',
                      style: TextStyle(
                        color: _mutedSlate,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      durationLabel,
                      style: const TextStyle(
                        color: _ivory,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.7,
              crossAxisSpacing: 10,
              mainAxisSpacing: 8,
              children: [
                _HistoryMetric(
                  label: 'AVERAGE SPEED',
                  value: '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _HistoryMetric(
                  label: 'MAX SPEED',
                  value: '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _HistoryMetric(
                  label: 'VERTICAL DROP',
                  value: '${session.verticalDropM} m',
                ),
                _HistoryMetric(
                  label: 'LIFTS TAKEN',
                  value: '${session.liftsTaken}',
                ),
                _HistoryMetric(
                  label: 'DOWNHILL DISTANCE',
                  value: '${session.downhillDistanceKm.toStringAsFixed(2)} km',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HistoryMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _mutedSlate,
            fontSize: 9,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _ivory,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

LatLng _centerOfTrack(List<LatLng> points) {
  if (points.isEmpty) return const LatLng(46.975, 10.290);

  var south = points.first.latitude;
  var north = points.first.latitude;
  var west = points.first.longitude;
  var east = points.first.longitude;
  for (final point in points.skip(1)) {
    south = math.min(south, point.latitude);
    north = math.max(north, point.latitude);
    west = math.min(west, point.longitude);
    east = math.max(east, point.longitude);
  }
  return LatLng((south + north) / 2, (west + east) / 2);
}

class _SessionDetailSheet extends StatelessWidget {
  final _SkiSession session;
  final VoidCallback onDelete;
  final bool allowDelete;

  const _SessionDetailSheet({
    required this.session,
    required this.onDelete,
    this.allowDelete = true,
  });

  @override
  Widget build(BuildContext context) {
    final trackSegments = session.historyPoints.isEmpty
        ? (session.trackPoints.isEmpty
              ? const <List<LatLng>>[]
              : [session.trackPoints])
        : historyRouteSegments(session.historyPoints);
    final points = trackSegments.expand((segment) => segment).toList();
    final startedAt =
        session.startedAt ??
        (session.historyPoints.isNotEmpty
            ? session.historyPoints.first.time
            : session.completedAt.subtract(
                Duration(seconds: session.durationSeconds),
              ));
    final timeline = _buildSessionTimeline(session, startedAt);
    final downhillRunNumber = <SkiActivitySegment, int>{};
    var runNumber = 0;
    for (final segment in session.activitySegments) {
      if (segment.type == SkiActivityType.downhill) {
        downhillRunNumber[segment] = ++runNumber;
      }
    }
    Future<void> confirmDelete() async {
      final shouldDelete = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: _charcoal,
          title: const Text('Delete session?', style: TextStyle(color: _ivory)),
          content: const Text(
            'This session and its route will be removed from this account.',
            style: TextStyle(color: _mutedSlate),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'Delete',
                style: TextStyle(color: _intermediateCoral),
              ),
            ),
          ],
        ),
      );
      if (shouldDelete == true && context.mounted) {
        Navigator.of(context).pop();
        onDelete();
      }
    }

    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          decoration: BoxDecoration(
            color: _charcoal,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SESSION DETAILS',
                          style: TextStyle(
                            color: _champagne,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${session.completedAt.day}.${session.completedAt.month}.${session.completedAt.year}',
                          style: const TextStyle(
                            color: _mutedSlate,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: _ivory),
                    tooltip: 'Close session details',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'RECORDED ROUTE  ·  ${points.length} GPS POINTS',
                  style: const TextStyle(
                    color: _mutedSlate,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              SizedBox(
                height: 245,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF1A2A38),
                          Color(0xFF263B4B),
                          Color(0xFF162431),
                        ],
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _AlpineReliefPainter()),
                        ),
                        Positioned.fill(
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: _centerOfTrack(points),
                              initialZoom: 13.2,
                              initialCameraFit: points.length > 1
                                  ? CameraFit.bounds(
                                      bounds: LatLngBounds.fromPoints(points),
                                      padding: const EdgeInsets.all(24),
                                      minZoom: 11.5,
                                      maxZoom: 17.5,
                                    )
                                  : null,
                              minZoom: 11.5,
                              maxZoom: 17.5,
                              backgroundColor: Colors.transparent,
                            ),
                            children: [
                              if (trackSegments.any(
                                (segment) => segment.length > 1,
                              ))
                                PolylineLayer(
                                  simplificationTolerance: 0.8,
                                  polylines: [
                                    for (final segment in trackSegments)
                                      if (segment.length > 1)
                                        Polyline(
                                          points: segment,
                                          color: _champagne.withValues(
                                            alpha: 0.3,
                                          ),
                                          strokeWidth: 8,
                                        ),
                                    for (final segment in trackSegments)
                                      if (segment.length > 1)
                                        Polyline(
                                          points: segment,
                                          color: _champagne,
                                          strokeWidth: 4,
                                        ),
                                  ],
                                ),
                              if (points.isNotEmpty)
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: points.first,
                                      width: 30,
                                      height: 30,
                                      child: const _RoutePointMarker(
                                        isStart: true,
                                      ),
                                    ),
                                    if (points.length > 1)
                                      Marker(
                                        point: points.last,
                                        width: 30,
                                        height: 30,
                                        child: const _RoutePointMarker(
                                          isStart: false,
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        if (points.length < 2)
                          const Center(
                            child: Text(
                              'No recorded route is available',
                              style: TextStyle(color: _ivory),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  children: [
                    const _SessionSectionTitle(title: 'SPLITS / RUNS'),
                    if (session.activitySegments.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'Run splits will appear when GPS altitude and piste data are available.',
                          style: TextStyle(color: _mutedSlate, fontSize: 11),
                        ),
                      )
                    else
                      for (final segment in session.activitySegments)
                        _ActivitySegmentTile(
                          segment: segment,
                          runNumber: downhillRunNumber[segment],
                        ),
                    const SizedBox(height: 10),
                    const _SessionSectionTitle(title: 'ACTIVITY TIMELINE'),
                    for (final event in timeline)
                      _SessionTimelineTile(event: event),
                    const SizedBox(height: 10),
                    GridView.count(
                      crossAxisCount: 2,
                      childAspectRatio: 2.4,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 8,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _HistoryMetric(
                          label: 'AVERAGE SPEED',
                          value:
                              '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                        ),
                        _HistoryMetric(
                          label: 'MAX SPEED',
                          value:
                              '${session.maxSpeedKmh.toStringAsFixed(1)} km/h',
                        ),
                        _HistoryMetric(
                          label: 'VERTICAL DROP',
                          value: '${session.verticalDropM} m',
                        ),
                        _HistoryMetric(
                          label: 'LIFTS TAKEN',
                          value: '${session.liftsTaken}',
                        ),
                        _HistoryMetric(
                          label: 'DOWNHILL DISTANCE',
                          value:
                              '${session.downhillDistanceKm.toStringAsFixed(2)} km',
                        ),
                        _HistoryMetric(
                          label: 'DURATION',
                          value: _formatSessionDuration(
                            session.durationSeconds,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (allowDelete)
                TextButton.icon(
                  onPressed: confirmDelete,
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: const Text('Delete session'),
                  style: TextButton.styleFrom(
                    foregroundColor: _intermediateCoral,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

List<_SessionTimelineEvent> _buildSessionTimeline(
  _SkiSession session,
  DateTime startedAt,
) {
  final events = <_SessionTimelineEvent>[
    _SessionTimelineEvent(
      time: startedAt,
      title: 'Start',
      detail: session.zoneName,
      icon: Icons.play_circle_outline,
      color: _champagne,
    ),
  ];
  for (final segment in session.activitySegments) {
    final isDownhill = segment.type == SkiActivityType.downhill;
    events.add(
      _SessionTimelineEvent(
        time: segment.startedAt,
        title: isDownhill ? 'Downhill' : (segment.liftName ?? 'Uphill'),
        detail: isDownhill
            ? (segment.pisteName ?? 'Unmapped piste')
            : '${segment.distanceKm.toStringAsFixed(2)} km ascent',
        icon: isDownhill ? Icons.downhill_skiing : Icons.cable,
        color: isDownhill ? _alpineBlue : _champagne,
      ),
    );
  }
  for (var index = 1; index < session.historyPoints.length; index++) {
    final previous = session.historyPoints[index - 1];
    final point = session.historyPoints[index];
    final gap = point.time.difference(previous.time);
    if (gap > const Duration(minutes: 1)) {
      events.add(
        _SessionTimelineEvent(
          time: previous.time,
          title: 'Pause',
          detail: '${gap.inMinutes} min gap in recorded activity',
          icon: Icons.pause_circle_outline,
          color: _mutedSlate,
        ),
      );
    }
  }
  events
    ..add(
      _SessionTimelineEvent(
        time: session.completedAt,
        title: 'Finish',
        detail: _formatSessionDuration(session.durationSeconds),
        icon: Icons.flag_outlined,
        color: _intermediateCoral,
      ),
    )
    ..sort((first, second) => first.time.compareTo(second.time));
  return events;
}

class _SessionTimelineEvent {
  const _SessionTimelineEvent({
    required this.time,
    required this.title,
    required this.detail,
    required this.icon,
    required this.color,
  });

  final DateTime time;
  final String title;
  final String detail;
  final IconData icon;
  final Color color;
}

class _SessionSectionTitle extends StatelessWidget {
  const _SessionSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      title,
      style: const TextStyle(
        color: _champagne,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
      ),
    ),
  );
}

class _ActivitySegmentTile extends StatelessWidget {
  const _ActivitySegmentTile({required this.segment, this.runNumber});

  final SkiActivitySegment segment;
  final int? runNumber;

  @override
  Widget build(BuildContext context) {
    final isDownhill = segment.type == SkiActivityType.downhill;
    final title = isDownhill
        ? 'Run ${runNumber ?? ''}${segment.pisteRef == null ? '' : ' · ${segment.pisteRef}'}'
        : (segment.liftName ?? 'Uphill');
    final detail = isDownhill
        ? (segment.pisteName ?? 'Piste not matched')
        : 'Ascent segment';
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: _slatePanel.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(
        children: [
          Icon(
            isDownhill ? Icons.downhill_skiing : Icons.cable,
            color: isDownhill ? _alpineBlue : _champagne,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ivory,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _mutedSlate, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${segment.distanceKm.toStringAsFixed(2)} km\n${segment.verticalMeters} m',
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _champagne,
              fontSize: 9,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionTimelineTile extends StatelessWidget {
  const _SessionTimelineTile({required this.event});

  final _SessionTimelineEvent event;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      children: [
        SizedBox(
          width: 42,
          child: Text(
            '${event.time.hour.toString().padLeft(2, '0')}:${event.time.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(
              color: _mutedSlate,
              fontSize: 9,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        Icon(event.icon, color: event.color, size: 15),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            '${event.title} · ${event.detail}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _ivory, fontSize: 10),
          ),
        ),
      ],
    ),
  );
}

String _formatSessionDuration(int totalSeconds) {
  final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
  final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}

class _RoutePointMarker extends StatelessWidget {
  final bool isStart;

  const _RoutePointMarker({required this.isStart});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isStart ? _champagne : _alpineBlue,
        shape: BoxShape.circle,
        border: Border.all(color: _ivory, width: 2),
        boxShadow: [
          BoxShadow(
            color: (isStart ? _champagne : _alpineBlue).withValues(alpha: 0.45),
            blurRadius: 8,
          ),
        ],
      ),
      child: Icon(
        isStart ? Icons.play_arrow : Icons.flag,
        color: _obsidian,
        size: 17,
      ),
    );
  }
}
