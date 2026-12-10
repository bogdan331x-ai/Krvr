part of '../main.dart';

const _obsidian = SpacePalette.background;
const _charcoal = Color(0xFF101629);
const _slatePanel = SpacePalette.surface;
const _midnight = SpacePalette.night;
const _deepNight = SpacePalette.background;
const _ivory = SpacePalette.text;
const _mutedSlate = SpacePalette.muted;
const _champagne = SpacePalette.orange;
const _warmAmber = SpacePalette.orangeDeep;
const _glacierCyan = Color(0xFF659DFF);
const _alpineBlue = SpacePalette.blue;
const _easyBlue = Color(0xFF60A5FA);
const _intermediateCoral = Color(0xFFF87171);
const _friendPresenceFreshDuration = Duration(seconds: 30);
const _friendPresenceRetentionDuration = Duration(minutes: 2);
const _liveLocationHeartbeatInterval = Duration(seconds: 10);
const _updateCheckCooldown = Duration(hours: 12);
const _updateCheckRetryCooldown = Duration(minutes: 10);

const _skiZones = [
  _SkiZone(
    id: 'ischgl',
    name: 'Ischgl // Silvretta',
    region: 'Austria / Switzerland',
    description: 'Silvretta Arena piste and lift network',
    center: LatLng(46.974, 10.279),
    zoom: 11.5,
    weatherPoint: LatLng(46.9823, 10.3374),
    weatherElevationM: 2320,
    weatherLocation: 'Idalp · 2,320 m',
    geoJsonAsset: 'assets/data/ischgl_slopes.geojson',
  ),
  _SkiZone(
    id: 'sinaia',
    name: 'Sinaia // Bucegi',
    region: 'Romania',
    description: 'Mapped Valea Dorului and Valea Soarelui ski sector',
    center: LatLng(45.359, 25.495),
    zoom: 12.4,
    weatherPoint: LatLng(45.3534, 25.4898),
    weatherElevationM: 2000,
    weatherLocation: 'Cota 2000 · 2,000 m',
    geoJsonAsset: 'assets/data/sinaia_slopes.geojson',
  ),
  _SkiZone(
    id: 'bucharest_test',
    name: 'Bucharest // Live Test',
    region: 'Romania · GPS test',
    description: 'Use real device GPS or the emulator location',
    center: LatLng(44.4268, 26.1025),
    zoom: 12.5,
    weatherPoint: LatLng(44.4268, 26.1025),
    weatherElevationM: 80,
    weatherLocation: 'Test point · 80 m',
  ),
];

const LatLng _ischglCenter = LatLng(46.975, 10.290);

const _avatarColors = [
  Color(0xFF31566A),
  Color(0xFF66543B),
  Color(0xFF554A70),
  Color(0xFF3B5E52),
];

const _avatarIcons = [
  Icons.downhill_skiing,
  Icons.landscape,
  Icons.snowboarding,
];

const double _reliefStep = 38;

const _directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
