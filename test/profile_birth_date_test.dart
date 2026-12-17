import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_ski/models/profile_birth_date.dart';
import 'package:flutter_application_ski/widgets/birth_date_field.dart';

void main() {
  test('birth date round trips and rejects invalid calendar dates', () {
    final date = DateTime(2000, 2, 29);
    expect(formatBirthDate(date), '2000-02-29');
    expect(parseBirthDate('2000-02-29'), date);
    expect(parseBirthDate(null), isNull);
    expect(() => parseBirthDate('2001-02-29'), throwsFormatException);
    expect(() => parseBirthDate('01/01/2000'), throwsFormatException);
  });

  test('age changes only when the birthday has occurred', () {
    final date = DateTime(2000, 7, 12);
    expect(ageInYears(date, DateTime(2026, 7, 11)), 25);
    expect(ageInYears(date, DateTime(2026, 7, 12)), 26);
    expect(ageInYears(date, DateTime(2026, 8, 1)), 26);
  });

  testWidgets('date picker selects and clears the optional birth date', (
    tester,
  ) async {
    DateTime? date = DateTime(2000, 2, 29);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => BirthDateField(
              date: date,
              decoration: const InputDecoration(labelText: 'Date of birth'),
              onChanged: (value) => setState(() => date = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(
      find
          .descendant(
            of: find.byType(BirthDateField),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('28').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(date, DateTime(2000, 2, 28));
    await tester.tap(find.byTooltip('Clear date of birth'));
    await tester.pump();
    expect(date, isNull);
    expect(find.text('Select date'), findsOneWidget);
  });
}
