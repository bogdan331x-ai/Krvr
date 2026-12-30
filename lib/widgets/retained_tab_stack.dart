import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class RetainedTabStack extends StatelessWidget {
  const RetainedTabStack({
    required this.selectedIndex,
    required this.builders,
    this.keepOnReselect = const {},
    super.key,
  });

  final ValueListenable<int> selectedIndex;
  final List<WidgetBuilder> builders;

  /// Tabs that are not rebuilt just because they are selected again.
  final Set<int> keepOnReselect;

  @override
  Widget build(BuildContext context) {
    final children = [
      for (var index = 0; index < builders.length; index++)
        _RetainedTab(
          key: ValueKey(index),
          index: index,
          selectedIndex: selectedIndex,
          refreshOnReselect: !keepOnReselect.contains(index),
          builder: builders[index],
        ),
    ];
    return ValueListenableBuilder<int>(
      valueListenable: selectedIndex,
      builder: (context, selected, child) => IndexedStack(
        index: selected,
        children: [
          for (var index = 0; index < children.length; index++)
            TickerMode(enabled: index == selected, child: children[index]),
        ],
      ),
    );
  }
}

class _RetainedTab extends StatefulWidget {
  const _RetainedTab({
    required this.index,
    required this.selectedIndex,
    required this.refreshOnReselect,
    required this.builder,
    super.key,
  });

  final int index;
  final ValueListenable<int> selectedIndex;
  final bool refreshOnReselect;
  final WidgetBuilder builder;

  @override
  State<_RetainedTab> createState() => _RetainedTabState();
}

class _RetainedTabState extends State<_RetainedTab> {
  late bool _visited;
  bool _pendingVisit = false;

  @override
  void initState() {
    super.initState();
    _visited = widget.selectedIndex.value == widget.index;
    widget.selectedIndex.addListener(_selectionChanged);
  }

  @override
  void didUpdateWidget(covariant _RetainedTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      oldWidget.selectedIndex.removeListener(_selectionChanged);
      widget.selectedIndex.addListener(_selectionChanged);
      _selectionChanged();
    }
  }

  void _selectionChanged() {
    if (widget.selectedIndex.value != widget.index) return;
    if (_pendingVisit || (_visited && !widget.refreshOnReselect)) return;
    _pendingVisit = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingVisit = false;
      if (!mounted || widget.selectedIndex.value != widget.index) return;
      setState(() => _visited = true);
    });
  }

  @override
  void dispose() {
    widget.selectedIndex.removeListener(_selectionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _visited ? widget.builder(context) : const SizedBox.expand();
}
