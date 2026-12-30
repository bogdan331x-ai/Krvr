import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/ski_map_data.dart';
import 'package:flutter_application_ski/widgets/ski_map_feature_callout.dart';

SkiMapFeature feature({
  String id = 'internal-feature-id',
  String? name,
  String? ref,
  String? pisteRef,
  bool isLift = false,
}) => SkiMapFeature(
  id: id,
  name: name,
  ref: ref,
  pisteRef: pisteRef,
  pisteType: 'downhill',
  difficulty: 'easy',
  segmentDifficulties: const [],
  aerialway: 'gondola',
  status: '',
  isLift: isLift,
  sector: 'Alps',
  segments: const [
    [LatLng(46, 10), LatLng(46.001, 10.001)],
  ],
);

void main() {
  test('titles prefer clean names and accept only short piste references', () {
    expect(
      skiMapCalloutTitle(
        feature(name: 'Tiefenbachbahn', ref: '38', isLift: true),
      ),
      'Tiefenbachbahn · 38',
    );
    expect(skiMapCalloutTitle(feature(pisteRef: '12A')), '12A');
    expect(skiMapCalloutTitle(feature(name: '39', ref: '39')), '39');
    expect(
      skiMapCalloutTitle(feature(ref: 'lift:internal', isLift: true)),
      'Lift',
    );
    expect(skiMapCalloutTitle(feature(ref: '123456789')), 'Piste');
    expect(skiMapCalloutTitle(feature(ref: 'abcdef')), 'Piste');
    expect(skiMapCalloutTitle(feature(id: '123456', ref: '123456')), 'Piste');
  });

  test('titles remove identifiers even when embedded in names', () {
    const hash = '78e5f98d8527df7216b08962f372659abcd4f711';
    const uuid = '550e8400-e29b-41d4-a716-446655440000';
    expect(
      skiMapCalloutTitle(
        feature(id: '$hash-lifts-1', name: 'Lift L-$hash', isLift: true),
      ),
      'Lift',
    );
    expect(
      skiMapCalloutTitle(feature(id: hash, name: 'Lift L-$hash', isLift: true)),
      'Lift',
    );
    expect(
      skiMapCalloutTitle(
        feature(
          id: '$hash-lifts-1',
          name: 'Tiefenbachbahn $hash-lifts-1',
          ref: '38',
          isLift: true,
        ),
      ),
      'Tiefenbachbahn · 38',
    );
    expect(
      skiMapCalloutTitle(feature(name: 'UUID: $uuid', isLift: true)),
      'Lift',
    );
    expect(
      skiMapCalloutTitle(feature(name: 'lift:abcdef1234', isLift: true)),
      'Lift',
    );
    expect(
      skiMapCalloutTitle(feature(id: 'way/998877', name: 'way/998877')),
      'Piste',
    );
  });

  testWidgets('callout bounds long titles and closes through its X button', (
    tester,
  ) async {
    var selected = true;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: StatefulBuilder(
                builder: (context, setState) => selected
                    ? SkiMapFeatureCallout(
                        feature: feature(
                          name: 'Tiefenbachbahn upper mountain station with a long name',
                          ref: '38',
                          isLift: true,
                        ),
                        region: 'Alps',
                        typeLabel: 'Gondola',
                        color: Colors.orange,
                        onClose: () => setState(() => selected = false),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    final title = tester.widget<Text>(
      find.text('Tiefenbachbahn upper mountain station with a long name · 38'),
    );
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Clear selection'));
    await tester.pump();
    expect(find.byType(SkiMapFeatureCallout), findsNothing);
  });
}
