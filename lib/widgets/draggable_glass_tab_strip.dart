import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../ui/liquid_glass.dart';

class DraggableGlassTabStrip extends StatefulWidget {
  const DraggableGlassTabStrip({
    super.key,
    required this.selectedIndex,
    required this.itemCount,
    required this.onSelected,
    required this.child,
    this.pressed = false,
  }) : assert(itemCount > 1),
       assert(selectedIndex >= 0 && selectedIndex < itemCount);

  final int selectedIndex;
  final int itemCount;
  final ValueChanged<int> onSelected;
  final Widget child;
  final bool pressed;

  @override
  State<DraggableGlassTabStrip> createState() => _DraggableGlassTabStripState();
}

class _DraggableGlassTabStripState extends State<DraggableGlassTabStrip>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  bool _dragging = false;
  double _dragStartX = 0;
  double _dragStartPosition = 0;
  int _snapGeneration = 0;
  int? _pointer;

  /// Smoothed finger travel in slots per update, signed by direction.
  double _dragVelocity = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant DraggableGlassTabStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      _snapGeneration++;
      _dragging = false;
      _moveTo(widget.selectedIndex);
    }
  }

  void _moveTo(int index) {
    final target = index.toDouble();
    final duration = krvrGlassMotionDuration(
      context,
      const Duration(milliseconds: 260),
    );
    if (duration == Duration.zero) {
      _position.value = target;
    } else {
      _position.animateTo(
        target,
        duration: duration,
        curve: krvrGlassSnapCurve,
      );
    }
  }

  void _startDrag(DragStartDetails details) {
    _snapGeneration++;
    _position.stop();
    _dragVelocity = 0;
    _dragStartX = details.localPosition.dx;
    _dragStartPosition = _position.value;
    setState(() => _dragging = true);
  }

  void _updateDrag(DragUpdateDetails details, double slotWidth) {
    if (!_dragging || slotWidth <= 0) return;
    _dragVelocity = _dragVelocity * 0.6 + (details.delta.dx / slotWidth) * 0.4;
    _position.value =
        (_dragStartPosition +
                (details.localPosition.dx - _dragStartX) / slotWidth)
            .clamp(0.0, widget.itemCount - 1.0);
  }

  void _finishDrag({required bool cancelled}) {
    if (!_dragging) return;
    final target = cancelled
        ? widget.selectedIndex
        : _position.value.round().clamp(0, widget.itemCount - 1);
    setState(() {
      _dragging = false;
      _dragVelocity = 0;
    });
    _moveTo(target);
    if (cancelled || target == widget.selectedIndex) return;
    final generation = ++_snapGeneration;
    widget.onSelected(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          generation == _snapGeneration &&
          !_dragging &&
          widget.selectedIndex != target) {
        _moveTo(widget.selectedIndex);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _snapGeneration++;
    _position.stop();
    _position.value = widget.selectedIndex.toDouble();
    _dragVelocity = 0;
    if (_dragging) setState(() => _dragging = false);
  }

  /// Signed stretch along the direction of travel, symmetric about the center.
  double get _stretch {
    if (krvrGlassMotionDuration(context, const Duration(seconds: 1)) ==
        Duration.zero) {
      return 0;
    }
    final velocity = _dragging
        ? _dragVelocity * 2.2
        : (_position.isAnimating ? _position.velocity / 16 : 0.0);
    return velocity.clamp(-0.18, 0.18);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final slotWidth = constraints.maxWidth / widget.itemCount;
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: _startDrag,
        onHorizontalDragUpdate: (details) => _updateDrag(details, slotWidth),
        onHorizontalDragEnd: (_) => _finishDrag(cancelled: false),
        onHorizontalDragCancel: () => _finishDrag(cancelled: true),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) => _pointer ??= event.pointer,
          onPointerUp: (event) {
            if (_pointer == event.pointer) _pointer = null;
          },
          onPointerCancel: (event) {
            if (_pointer == event.pointer) {
              _pointer = null;
              _finishDrag(cancelled: true);
            }
          },
          child: AnimatedBuilder(
            animation: _position,
            child: widget.child,
            builder: (context, child) => Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: _position.value * slotWidth + 3,
                  width: (slotWidth - 6).clamp(0.0, double.infinity),
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: AnimatedScale(
                      key: const ValueKey('glass-tab-indicator'),
                      scale: _dragging ? 1.04 : (widget.pressed ? 0.96 : 1),
                      duration: krvrGlassMotionDuration(
                        context,
                        const Duration(milliseconds: 150),
                      ),
                      curve: Curves.easeOutCubic,
                      child: Transform.scale(
                        scaleX: 1 + _stretch.abs(),
                        scaleY: 1 - _stretch.abs() * 0.45,
                        child: KrvrLiquidGlassSurface(
                          variant: KrvrLiquidGlassVariant.pill,
                          borderRadius: BorderRadius.circular(26),
                          pressed: _dragging || widget.pressed,
                          backgroundGradient: krvrTabPillGradient,
                          light: Alignment(
                            (-0.5 + _stretch * 8).clamp(-1.0, 1.0),
                            -1,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(child: child!),
              ],
            ),
          ),
        ),
      );
    },
  );
}
