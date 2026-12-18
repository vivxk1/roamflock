import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

void main() {
  testWidgets(
    'A host sets, validates, reopens and clears optional trip preferences',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final rows = <TripData>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripsSection(
              load: () async => rows,
              save: (trip) async => rows.add(trip),
              update: (id, changes) async {
                final index = rows.indexWhere((trip) => trip['id'] == id);
                rows[index] = {...rows[index], ...changes};
                return rows[index];
              },
              tripSectionsBuilder: (_) => const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tap('Create a trip');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Trip name'),
        'Goa 2027',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Destination'),
        'Goa',
      );
      await tap('Trip preferences (optional)');
      await tester.enterText(
        find.byKey(const ValueKey('starting-city')),
        'Varanasi',
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adventure').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('expected-min')),
        '15000.50',
      );
      await tester.enterText(
        find.byKey(const ValueKey('expected-max')),
        '14000',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tap('Save trip');
      expect(
        find.text('Maximum must be at least the minimum.'),
        findsOneWidget,
      );
      expect(rows, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('expected-max')),
        '20000',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tap('Save trip');
      expect(rows.single['starting_city'], 'Varanasi');
      expect(rows.single['travel_style'], 'adventure');
      expect(rows.single['expected_min_paise'], 1500050);
      expect(rows.single['expected_max_paise'], 2000000);
      await tap('Goa 2027');
      expect(find.text('Starting from Varanasi'), findsOneWidget);
      await tap('Edit trip');
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('expected-min')))
            .controller!
            .text,
        '15000.50',
      );
      for (final key in ['starting-city', 'expected-min', 'expected-max']) {
        await tester.enterText(find.byKey(ValueKey(key)), '');
      }
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not set').last);
      await tester.pumpAndSettle();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tap('Save changes');
      for (final key in [
        'starting_city',
        'travel_style',
        'expected_min_paise',
        'expected_max_paise',
      ]) {
        expect(rows.single[key], isNull);
      }
    },
  );
}
