import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

double mapZoomAfterDelta(
  double zoom,
  double delta, {
  required double maxZoom,
}) => (zoom + delta).clamp(4.0, maxZoom);

class MapEdgeZoom extends StatefulWidget {
  const MapEdgeZoom({super.key, required this.onZoom});

  final ValueChanged<double> onZoom;

  @override
  State<MapEdgeZoom> createState() => _MapEdgeZoomState();
}

class _MapEdgeZoomState extends State<MapEdgeZoom> {
  Timer? _timer;
  double _pendingDelta = 0;

  void _queue(double delta) {
    _pendingDelta = (_pendingDelta + delta).clamp(-1.0, 1.0);
    if (_timer != null) return;
    _flush();
  }

  void _flush() {
    final delta = _pendingDelta;
    _pendingDelta = 0;
    if (delta != 0) widget.onZoom(delta);
    _timer = Timer(const Duration(milliseconds: 100), () {
      _timer = null;
      if (_pendingDelta != 0) _flush();
    });
  }

  Widget _edge({required bool vertical}) => Listener(
    onPointerSignal: (event) {
      if (event is PointerScrollEvent) {
        final delta = event.scrollDelta.dy != 0
            ? event.scrollDelta.dy
            : event.scrollDelta.dx;
        _queue(-delta / 150);
      }
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: vertical
          ? (details) => _queue(-details.delta.dy / 100)
          : null,
      onHorizontalDragUpdate: vertical
          ? null
          : (details) => _queue(details.delta.dx / 100),
    ),
  );

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        top: 32,
        bottom: 32,
        left: 0,
        width: 32,
        child: _edge(vertical: true),
      ),
      Positioned(
        top: 32,
        bottom: 32,
        right: 0,
        width: 32,
        child: _edge(vertical: true),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: 32,
        child: _edge(vertical: false),
      ),
      Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        height: 32,
        child: _edge(vertical: false),
      ),
    ],
  );
}
