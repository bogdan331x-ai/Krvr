import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';
import '../ui/liquid_glass.dart';

class TelemetryDashboard extends StatefulWidget {
  const TelemetryDashboard({
    super.key,
    required this.isRecording,
    required this.isPaused,
    required this.routeMap,
    required this.speedKmh,
    required this.maxSpeedKmh,
    required this.duration,
    required this.distanceKm,
    required this.downhillKm,
    required this.verticalM,
    required this.lifts,
    required this.pisteCount,
    required this.liftCount,
    required this.altitudeM,
    required this.onStartStop,
    required this.onPauseResume,
    this.mapDataError,
    this.isSatellite = false,
  });

  final bool isRecording;
  final bool isPaused;
  final Widget routeMap;
  final double speedKmh;
  final double maxSpeedKmh;
  final String duration;
  final double distanceKm;
  final double downhillKm;
  final int verticalM;
  final int lifts;
  final int pisteCount;
  final int liftCount;
  final int altitudeM;
  final VoidCallback onStartStop;
  final VoidCallback onPauseResume;
  final String? mapDataError;
  final bool isSatellite;

  @override
  State<TelemetryDashboard> createState() => _TelemetryDashboardState();
}

class _TelemetryDashboardState extends State<TelemetryDashboard> {
  final DraggableScrollableController _sheet = DraggableScrollableController();
  bool _expanded = false;
  double _collapsedSize = 0.5;

  @override
  void initState() {
    super.initState();
    _sheet.addListener(_sheetChanged);
  }

  void _sheetChanged() {
    final expanded = _sheet.size > _collapsedSize + 0.04;
    if (expanded != _expanded) setState(() => _expanded = expanded);
  }

  void _toggleSheet() {
    if (!_sheet.isAttached) return;
    _sheet.animateTo(
      _expanded ? _collapsedSize : 0.82,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _sheet.removeListener(_sheetChanged);
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // An extending Scaffold includes its navigation bar in this padding.
      final bottomClearance = MediaQuery.paddingOf(context).bottom;
      final sheetBottom = bottomClearance + 54;
      final sheetHeight = (constraints.maxHeight - sheetBottom).clamp(
        1.0,
        double.infinity,
      );
      final textScaler = MediaQuery.textScalerOf(context);
      // Allow for both scaled lines in the compact stats row.
      final textGrowth =
          (textScaler.scale(11) - 11).clamp(0.0, double.infinity) +
          (textScaler.scale(14) - 14).clamp(0.0, double.infinity);
      final collapsedHeight = 120 + textGrowth * 1.5;
      _collapsedSize = (collapsedHeight / sheetHeight).clamp(0.0, 0.70);
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.routeMap,
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: sheetBottom + 132,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('telemetry-bottom-gradient'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Color(0x00101629),
                      Color(0xFF101629),
                      Color(0xFF101629),
                    ],
                    stops: [0, 132 / (sheetBottom + 132), 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xDD101629),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  widget.isPaused
                      ? 'SESSION PAUSED'
                      : widget.isRecording
                      ? 'SESSION IN PROGRESS'
                      : 'READY TO RIDE',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xBB101629),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  widget.isSatellite
                      ? 'Imagery © Esri, Maxar, Earthstar Geographics, and the GIS User Community\n'
                            '© OpenStreetMap contributors · Elevation © AWS Terrain Tiles / Mapzen'
                      : '© OpenFreeMap / OpenMapTiles · © OpenStreetMap contributors\n'
                            'Elevation © AWS Terrain Tiles / Mapzen',
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
              ),
            ),
          ),
          if (widget.mapDataError != null)
            Positioned(
              left: 16,
              right: 16,
              top: 90,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xDD101629),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    widget.mapDataError!,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            bottom: sheetBottom,
            child: DraggableScrollableSheet(
              controller: _sheet,
              initialChildSize: _collapsedSize,
              minChildSize: _collapsedSize,
              maxChildSize: 0.82,
              snap: true,
              builder: (context, scrollController) => DecoratedBox(
                key: const ValueKey('telemetry-stats-sheet'),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x33101629),
                      Color(0xF5101629),
                      Color(0xFF101629),
                      Color(0xDD101629),
                    ],
                    stops: [0, 0.11, 0.86, 1],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, sheetConstraints) => SingleChildScrollView(
                    controller: scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: sheetConstraints.maxHeight,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          _expanded ? 24 : 8,
                        ),
                        child: Column(
                          mainAxisAlignment: _expanded
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.end,
                          children: [
                            InkWell(
                              key: const ValueKey('telemetry-sheet-handle'),
                              onTap: _toggleSheet,
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                height: 35,
                                width: double.infinity,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: Colors.white70,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    Icon(
                                      _expanded
                                          ? Icons.expand_more
                                          : Icons.expand_less,
                                      color: Colors.white70,
                                      size: 23,
                                      semanticLabel: _expanded
                                          ? 'Collapse stats'
                                          : 'Expand stats',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Row(
                              key: const ValueKey('telemetry-primary-stats'),
                              children: [
                                _Stat(
                                  label: 'Max speed',
                                  value:
                                      '${widget.maxSpeedKmh.toStringAsFixed(1)} km/h',
                                  boxed: false,
                                ),
                                const _StatDivider(),
                                _Stat(
                                  label: 'Duration',
                                  value: widget.duration,
                                  boxed: false,
                                ),
                                const _StatDivider(),
                                _Stat(
                                  label: 'Distance',
                                  value:
                                      '${widget.distanceKm.toStringAsFixed(2)} km',
                                  boxed: false,
                                ),
                              ],
                            ),
                            if (_expanded) ...[
                              const SizedBox(height: 12),
                              if (widget.pisteCount > 0 || widget.liftCount > 0)
                                Text(
                                  '${widget.pisteCount} pistes · ${widget.liftCount} lifts mapped',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              Row(
                                children: [
                                  _Stat(
                                    label: 'Speed',
                                    value:
                                        '${widget.speedKmh.toStringAsFixed(1)} km/h',
                                  ),
                                  _Stat(
                                    label: 'Vertical drop',
                                    value: '${widget.verticalM} m',
                                  ),
                                  _Stat(
                                    label: 'Lifts taken',
                                    value: '${widget.lifts}',
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  _Stat(
                                    label: 'Downhill dist.',
                                    value:
                                        '${widget.downhillKm.toStringAsFixed(2)} km',
                                  ),
                                  _Stat(
                                    label: 'Altitude',
                                    value: '${widget.altitudeM} m',
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('session-controls-strip'),
            left: 0,
            right: 0,
            bottom: bottomClearance,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: SizedBox(
                height: 48,
                child: _SessionButtons(
                  isRecording: widget.isRecording,
                  isPaused: widget.isPaused,
                  onStartStop: widget.onStartStop,
                  onPauseResume: widget.onPauseResume,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.boxed = true});

  final String label;
  final String value;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
        ],
      ),
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: boxed
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: SpacePalette.surface.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SpacePalette.border),
                ),
                child: content,
              )
            : content,
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();
  @override
  Widget build(BuildContext context) => const SizedBox(
    key: ValueKey('telemetry-stat-divider'),
    width: 1,
    height: 28,
    child: ColoredBox(color: Color(0x66FFFFFF)),
  );
}

class _SessionButtons extends StatefulWidget {
  const _SessionButtons({
    required this.isRecording,
    required this.isPaused,
    required this.onStartStop,
    required this.onPauseResume,
  });

  final bool isRecording;
  final bool isPaused;
  final VoidCallback onStartStop;
  final VoidCallback onPauseResume;

  @override
  State<_SessionButtons> createState() => _SessionButtonsState();
}

class _SessionButtonsState extends State<_SessionButtons>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _split;
  final GlobalKey _leftButtonKey = GlobalKey();
  final GlobalKey _rightButtonKey = GlobalKey();
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _split = AnimationController(
      vsync: this,
      value: widget.isRecording ? 1 : 0,
    );
    WidgetsBinding.instance.addObserver(this);
  }

  bool get _animate =>
      _foreground &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_animate) _split.value = widget.isRecording ? 1 : 0;
  }

  @override
  void didUpdateWidget(covariant _SessionButtons oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isRecording == oldWidget.isRecording) return;
    final target = widget.isRecording ? 1.0 : 0.0;
    if (!_animate) {
      _split.value = target;
    } else {
      _split.animateTo(
        target,
        duration: Duration(
          milliseconds: (380 * (target - _split.value).abs()).round(),
        ),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _split.value = widget.isRecording ? 1 : 0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _split.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    ButtonStyle style() => FilledButton.styleFrom(
      shape: shape,
      backgroundColor: Colors.transparent,
      foregroundColor: SpacePalette.text,
    );
    Widget glassButton({
      required Key key,
      required GlobalKey pressKey,
      required Widget child,
      Color? accent,
      double strength = 1,
    }) => KrvrGlassPressEffect(
      key: pressKey,
      builder: (context, pressed) => DecoratedBox(
        key: key,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: accent == null
              ? null
              : [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.14 * strength),
                    blurRadius: 8,
                  ),
                ],
        ),
        child: KrvrLiquidGlassSurface(
          variant: KrvrLiquidGlassVariant.button,
          borderRadius: BorderRadius.circular(12),
          highContrast: true,
          pressed: pressed,
          tint: accent,
          tintOpacity: 0.18 * strength,
          specularTint: accent == null
              ? null
              : Color.lerp(Colors.white, accent, strength),
          child: child,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _split,
        builder: (context, _) {
          final progress = _split.value;
          final gap = 12.0.clamp(0.0, constraints.maxWidth);
          final width =
              constraints.maxWidth -
              (constraints.maxWidth + gap) * progress / 2;
          final left = glassButton(
            key: const ValueKey('session-left-surface'),
            pressKey: _leftButtonKey,
            accent: SpacePalette.orange,
            strength: progress,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (progress < 1)
                  ExcludeSemantics(
                    key: const ValueKey('session-start-content'),
                    excluding: widget.isRecording,
                    child: IgnorePointer(
                      ignoring: widget.isRecording,
                      child: Opacity(
                        opacity: 1 - progress,
                        child: FilledButton.icon(
                          onPressed: widget.isRecording
                              ? null
                              : widget.onStartStop,
                          style: style(),
                          icon: const Icon(
                            Icons.play_arrow,
                            color: SpacePalette.orange,
                          ),
                          label: const Text('Start Session'),
                        ),
                      ),
                    ),
                  ),
                if (progress > 0)
                  ExcludeSemantics(
                    key: const ValueKey('session-pause-content'),
                    excluding: !widget.isRecording,
                    child: IgnorePointer(
                      ignoring: !widget.isRecording || progress < 0.7,
                      child: Opacity(
                        opacity: progress,
                        child: FilledButton.tonalIcon(
                          onPressed: widget.isRecording
                              ? widget.onPauseResume
                              : null,
                          style: style(),
                          icon: Icon(
                            widget.isPaused ? Icons.play_arrow : Icons.pause,
                            color: SpacePalette.orange,
                          ),
                          label: Text(widget.isPaused ? 'Resume' : 'Pause'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
          Widget right() => ExcludeSemantics(
            excluding: !widget.isRecording,
            child: IgnorePointer(
              ignoring: !widget.isRecording || progress < 0.7,
              child: Opacity(
                opacity: progress,
                child: glassButton(
                  key: const ValueKey('session-right-surface'),
                  pressKey: _rightButtonKey,
                  accent: SpacePalette.red,
                  child: FilledButton.icon(
                    onPressed: widget.isRecording ? widget.onStartStop : null,
                    style: style(),
                    icon: const Icon(Icons.stop, color: SpacePalette.red),
                    label: const Text('Stop'),
                  ),
                ),
              ),
            ),
          );
          if (progress == 1) {
            return Row(
              key: const ValueKey('session-split-row'),
              children: [
                Expanded(child: left),
                SizedBox(width: gap),
                Expanded(child: right()),
              ],
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(left: 0, top: 0, bottom: 0, width: width, child: left),
              if (progress > 0)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: right(),
                ),
            ],
          );
        },
      ),
    );
  }
}
