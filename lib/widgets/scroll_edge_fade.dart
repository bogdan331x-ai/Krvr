import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class EdgeFadeScrollBehavior extends MaterialScrollBehavior {
  const EdgeFadeScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final indicator = super.buildOverscrollIndicator(context, child, details);
    if (axisDirectionToAxis(details.direction) != Axis.vertical) {
      return indicator;
    }
    return ScrollEdgeFade(child: indicator);
  }
}

class ScrollEdgeFade extends StatefulWidget {
  const ScrollEdgeFade({super.key, required this.child});

  final Widget child;

  @override
  State<ScrollEdgeFade> createState() => _ScrollEdgeFadeState();
}

class _ScrollEdgeFadeState extends State<ScrollEdgeFade> {
  bool _fadeTop = false;
  bool _fadeBottom = false;

  void _update(ScrollMetrics metrics) {
    final reversed = metrics.axisDirection == AxisDirection.up;
    final fadeTop =
        (reversed ? metrics.extentAfter : metrics.extentBefore) > 0.5;
    final fadeBottom =
        (reversed ? metrics.extentBefore : metrics.extentAfter) > 0.5;
    if (_fadeTop == fadeTop && _fadeBottom == fadeBottom) return;
    setState(() {
      _fadeTop = fadeTop;
      _fadeBottom = fadeBottom;
    });
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) _update(notification.metrics);
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth == 0) _update(notification.metrics);
            return false;
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) {
              final fraction = bounds.height <= 0
                  ? 0.0
                  : math.min(20 / bounds.height, 0.5);
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _fadeTop ? Colors.transparent : Colors.white,
                  Colors.white,
                  Colors.white,
                  _fadeBottom ? Colors.transparent : Colors.white,
                ],
                stops: [
                  0,
                  _fadeTop ? fraction : 0,
                  _fadeBottom ? 1 - fraction : 1,
                  1,
                ],
              ).createShader(bounds);
            },
            child: widget.child,
          ),
        ),
      );
}
