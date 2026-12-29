import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart' show MapEvent, MapEventSource;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:material_ui/material_ui.dart';

import '../theme/space_theme.dart';

const liveFriendPinExtent = 64.0;

bool isManualLiveFriendPan(MapEvent event) =>
    event.source == MapEventSource.onDrag;

const liveFriendMarkerStyle = maplibre.SymbolLayerProperties(
  iconImage: ['get', 'avatar'],
  iconSize: 0.8,
  iconAnchor: 'bottom',
  iconAllowOverlap: true,
  iconPadding: 3,
);

const liveFriendMarkerFilter = [
  'all',
  [
    '==',
    ['geometry-type'],
    'Point',
  ],
  [
    '==',
    ['get', 'kind'],
    'friend',
  ],
  [
    '!=',
    ['get', 'overlay'],
    true,
  ],
];

Map<String, dynamic> liveFriendMapFeature({
  required String uid,
  required LatLng position,
  required String avatarId,
  required bool hasOverlay,
}) => {
  'type': 'Feature',
  'id': 'friend-$uid',
  'properties': {
    'kind': 'friend',
    'uid': uid,
    'avatar': avatarId,
    'overlay': hasOverlay,
  },
  'geometry': {
    'type': 'Point',
    'coordinates': [position.longitude, position.latitude],
  },
};

class LiveFriendMapPin extends StatefulWidget {
  const LiveFriendMapPin({
    super.key,
    required this.username,
    required this.avatar,
    required this.isLive,
    required this.selected,
    required this.onTap,
  });

  final String username;
  final Widget avatar;
  final bool isLive;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<LiveFriendMapPin> createState() => _LiveFriendMapPinState();
}

class _LiveFriendMapPinState extends State<LiveFriendMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 0.86,
        end: 1.22,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.22,
        end: 1.14,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 60,
    ),
  ]).animate(_controller);
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    if (widget.selected) _controller.forward();
  }

  @override
  void didUpdateWidget(covariant LiveFriendMapPin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected) {
      if (widget.selected) {
        _controller.forward(from: 0);
      } else {
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Select ${widget.username}',
    button: true,
    selected: widget.selected,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        setState(() => _pressed = false);
        if (widget.selected) _controller.forward(from: 0);
        widget.onTap();
      },
      child: SizedBox(
        width: liveFriendPinExtent,
        height: liveFriendPinExtent,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Transform.scale(
              key: const ValueKey('live-friend-pin-scale'),
              alignment: Alignment.bottomCenter,
              scale: _pressed ? 0.86 : (widget.selected ? _scale.value : 1),
              child: child,
            ),
            child: SizedBox(
              width: 42,
              height: 48,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    bottom: 0,
                    child: CustomPaint(
                      size: const Size(12, 9),
                      painter: _PinTipPainter(),
                    ),
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: SpacePalette.surface,
                      border: Border.all(
                        color: widget.selected
                            ? SpacePalette.orangeLight
                            : SpacePalette.text.withValues(alpha: 0.9),
                        width: widget.selected ? 2 : 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              (widget.selected
                                      ? SpacePalette.orangeLight
                                      : Colors.black)
                                  .withValues(
                                    alpha: widget.selected ? 0.35 : 0.3,
                                  ),
                          blurRadius: widget.selected ? 12 : 6,
                          spreadRadius: widget.selected ? 1 : 0,
                        ),
                      ],
                    ),
                    child: ClipOval(child: widget.avatar),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 7,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: widget.isLive
                            ? const Color(0xFF36A768)
                            : SpacePalette.orange,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: SpacePalette.text,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PinTipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = SpacePalette.surface);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LiveFriendSelectionCard extends StatefulWidget {
  const LiveFriendSelectionCard({
    super.key,
    required this.username,
    required this.lastSeenAt,
    required this.avatar,
    required this.onNavigate,
    required this.onRefresh,
    required this.onClose,
    required this.watchRequestFailed,
  });

  final String username;
  final DateTime lastSeenAt;
  final Widget avatar;
  final VoidCallback onNavigate;
  final VoidCallback onRefresh;
  final VoidCallback onClose;
  final bool watchRequestFailed;

  @override
  State<LiveFriendSelectionCard> createState() =>
      _LiveFriendSelectionCardState();
}

class _LiveFriendSelectionCardState extends State<LiveFriendSelectionCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = math.max(
      0,
      DateTime.now().difference(widget.lastSeenAt).inSeconds,
    );
    final relative = seconds < 5
        ? 'just now'
        : seconds < 60
        ? '${seconds}s ago'
        : '${seconds ~/ 60}m ago';
    return Container(
      constraints: const BoxConstraints(maxWidth: 390),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF101629).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          widget.avatar,
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: SpacePalette.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Navigate to friend',
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: widget.onNavigate,
                      icon: const Icon(
                        Icons.navigation,
                        size: 18,
                        color: SpacePalette.orange,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh friend location',
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: widget.onRefresh,
                      icon: const Icon(
                        Icons.refresh,
                        size: 18,
                        color: SpacePalette.text,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close friend card',
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: widget.onClose,
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: SpacePalette.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Last updated · $relative',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SpacePalette.blue,
                    fontSize: 10,
                  ),
                ),
                if (widget.watchRequestFailed)
                  const Text(
                    'Live update unavailable',
                    style: TextStyle(color: SpacePalette.muted, fontSize: 10),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
