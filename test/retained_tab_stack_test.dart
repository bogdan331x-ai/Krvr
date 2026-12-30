import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_ski/widgets/retained_tab_stack.dart';

class _TabProbe extends StatefulWidget {
  const _TabProbe({required this.label, required this.onInit});

  final String label;
  final VoidCallback onInit;

  @override
  State<_TabProbe> createState() => _TabProbeState();
}

class _TabProbeState extends State<_TabProbe> {
  var count = 0;

  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => count++),
    child: Text(
      '${widget.label}:$count:${TickerMode.valuesOf(context).enabled}',
    ),
  );
}

void main() {
  testWidgets(
    'tabs load after a frame and retain state without shell rebuilds',
    (tester) async {
      final selected = ValueNotifier(0);
      addTearDown(selected.dispose);
      var shellBuilds = 0;
      final inits = [0, 0];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              shellBuilds++;
              return RetainedTabStack(
                selectedIndex: selected,
                builders: [
                  (_) => _TabProbe(label: 'first', onInit: () => inits[0]++),
                  (_) => _TabProbe(label: 'second', onInit: () => inits[1]++),
                ],
              );
            },
          ),
        ),
      );
      expect(inits, [1, 0]);
      await tester.tap(find.text('first:0:true'));
      await tester.pump();

      selected.value = 1;
      await tester.pump();
      expect(inits, [1, 0]);
      await tester.pump();
      expect(inits, [1, 1]);
      await tester.tap(find.text('second:0:true'));
      await tester.pump();

      selected.value = 0;
      await tester.pump();
      expect(find.text('first:1:true'), findsOneWidget);
      expect(find.text('second:1:false', skipOffstage: false), findsOneWidget);
      selected.value = 1;
      await tester.pump();
      expect(find.text('second:1:true'), findsOneWidget);
      expect(inits, [1, 1]);
      expect(shellBuilds, 1);
    },
  );

  testWidgets('a cancelled first visit does not initialize its tab', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    var secondaryInits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RetainedTabStack(
          selectedIndex: selected,
          builders: [
            (_) => const Text('first'),
            (_) => _TabProbe(label: 'second', onInit: () => secondaryInits++),
          ],
        ),
      ),
    );
    selected.value = 1;
    selected.value = 0;
    await tester.pump();
    expect(secondaryInits, 0);
    selected.value = 1;
    await tester.pump();
    await tester.pump();
    expect(secondaryInits, 1);
  });

  testWidgets('a kept tab is not rebuilt when selected again', (tester) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RetainedTabStack(
          selectedIndex: selected,
          keepOnReselect: const {1},
          builders: [
            (_) => const Text('first'),
            (_) {
              builds++;
              return const Text('map');
            },
          ],
        ),
      ),
    );
    for (final index in [1, 0, 1, 0, 1]) {
      selected.value = index;
      await tester.pump();
      await tester.pump();
    }
    expect(builds, 1);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('a visited tab shows cached content before refreshing', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    var value = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RetainedTabStack(
          selectedIndex: selected,
          builders: [(_) => const Text('first'), (_) => Text('value:$value')],
        ),
      ),
    );
    selected.value = 1;
    await tester.pump();
    await tester.pump();
    expect(find.text('value:0'), findsOneWidget);
    selected.value = 0;
    await tester.pump();
    value = 1;
    selected.value = 1;
    await tester.pump();
    expect(find.text('value:0'), findsOneWidget);
    await tester.pump();
    expect(find.text('value:1'), findsOneWidget);
  });
}
