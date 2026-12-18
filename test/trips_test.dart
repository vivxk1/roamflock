import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

void main() {
  testWidgets(
    'Create a trip, retry a failed save, and show it on the dashboard',
    (tester) async {
      final rows = <TripData>[];
      final attempts = <TripData>[];
      var removalAttempts = 0;
      final activities = <String, List<TripData>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripsSection(
              load: () async => rows,
              tripSectionsBuilder: (trip) => TripItinerary(
                firstDay: DateTime(2026, 12, 11),
                load: () async => activities[trip['id']] ?? [],
                remove: (id) async {
                  removalAttempts++;
                  if (removalAttempts == 1) throw Exception('Offline');
                  activities[trip['id']]!.removeWhere((row) => row['id'] == id);
                },
                update: (id, changes) async {
                  expect(changes, {
                    'name': 'Sunset walk',
                    'activity_date': '2026-12-14',
                  });
                  activities[trip['id']]!
                      .singleWhere((row) => row['id'] == id)
                      .addAll(changes);
                },
                save: (row) async => (activities[trip['id']] ??= []).add(row),
              ),
              update: (id, changes) async {
                final existing = rows.singleWhere((trip) => trip['id'] == id);
                expect(changes, {'destination': 'South Goa'});
                existing.addAll(changes);
                return Map.of(existing);
              },
              save: (data) async {
                attempts.add(data);
                if (attempts.length == 1) throw Exception('Offline');
                rows.add(data);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No trips on the map yet.'), findsOneWidget);
      await tester.tap(find.text('Create a trip'));
      await tester.pumpAndSettle();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save trip'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save trip'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a destination.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Goa weekend');
      await tester.enterText(find.byType(TextFormField).last, 'Goa');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save trip'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save trip'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t save'), findsOneWidget);
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save trip'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save trip'));
      await tester.pumpAndSettle();
      expect(find.text('Goa weekend'), findsOneWidget);
      expect(find.text('Goa'), findsOneWidget);
      expect(attempts.first['id'], attempts.last['id']);
      expect(rows, hasLength(1));
      await tester.tap(find.text('Goa weekend'));
      await tester.pumpAndSettle();
      expect(find.text('Trip details'), findsOneWidget);
      expect(find.text('Goa'), findsOneWidget);
      expect(find.text('Dates to be decided'), findsOneWidget);
      final addActivity = find.widgetWithText(FilledButton, 'Add activity');
      await tester.ensureVisible(addActivity);
      await tester.tap(addActivity);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save activity'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an activity name.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Beach walk');
      await tester.tap(find.text('Activity date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save activity'));
      await tester.pumpAndSettle();
      expect(
        activities[rows.single['id']]!.single['activity_date'],
        '2026-12-12',
      );
      expect(find.text('Beach walk'), findsOneWidget);
      final editActivity = find.byTooltip('Edit activity');
      await tester.ensureVisible(editActivity);
      await tester.tap(editActivity);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Beach walk',
      );
      await tester.enterText(find.byType(TextFormField), 'Sunset walk');
      await tester.tap(find.text('Activity date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('14'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save changes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Sunset walk'), findsOneWidget);
      expect(find.text('Beach walk'), findsNothing);
      await tester.tap(find.text('Edit trip'));
      await tester.pumpAndSettle();
      expect(find.text('Goa weekend'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'South Goa');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save changes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Trip details'), findsOneWidget);
      expect(find.text('South Goa'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Create a trip'), findsOneWidget);
      expect(find.text('South Goa'), findsOneWidget);
      await tester.tap(find.text('Goa weekend'));
      await tester.pumpAndSettle();
      expect(find.text('Sunset walk'), findsOneWidget);
      expect(
        activities[rows.single['id']]!.single['activity_date'],
        '2026-12-14',
      );
      await tester.ensureVisible(editActivity);
      await tester.tap(editActivity);
      await tester.pumpAndSettle();
      final removeButton = find.text('Remove activity');
      Future<void> requestRemoval() async {
        await tester.ensureVisible(removeButton);
        await tester.tap(removeButton);
        await tester.pumpAndSettle();
        expect(
          find.text('Remove “Sunset walk” from this itinerary?'),
          findsOneWidget,
        );
      }

      await requestRemoval();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(removalAttempts, 0);
      await requestRemoval();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t remove'), findsOneWidget);
      await requestRemoval();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('No activities planned yet.'), findsOneWidget);
      expect(activities[rows.single['id']], isEmpty);
      expect(rows.single['name'], 'Goa weekend');
    },
  );
  testWidgets('Packing items persist independently for each trip', (
    tester,
  ) async {
    final stored = <String, List<TripData>>{'Goa': [], 'Spiti': []};
    var failNextChange = true;
    Future<void> open(String trip) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PackingList(
              key: ValueKey(trip),
              load: () async =>
                  stored[trip]!.map((row) => Map.of(row)).toList(),
              add: (id, name) async =>
                  stored[trip]!.add({'id': id, 'name': name, 'packed': false}),
              rename: (id, value) async {
                stored[trip]!.singleWhere((row) => row['id'] == id)['name'] =
                    value;
              },
              remove: (id) async =>
                  stored[trip]!.removeWhere((row) => row['id'] == id),
              setPacked: (id, packed) async {
                if (failNextChange) {
                  failNextChange = false;
                  throw Exception('Offline');
                }
                stored[trip]!.singleWhere((row) => row['id'] == id)['packed'] =
                    packed;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    bool checked() =>
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value!;
    await open('Goa');
    await tester.tap(find.text('Add item'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an item name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Passport');
    await tester.tap(find.text('Add item'));
    await tester.pumpAndSettle();
    expect(checked(), isFalse);
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    expect(checked(), isFalse);
    expect(find.textContaining('Couldn’t save'), findsOneWidget);
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    expect(checked(), isTrue);
    await open('Spiti');
    expect(find.text('Passport'), findsNothing);
    await open('Goa');
    expect(checked(), isTrue);
    final originalId = stored['Goa']!.single['id'];
    await tester.tap(find.byTooltip('Edit item'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, '  ');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an item name.'), findsOneWidget);
    await tester.enterText(field, 'Travel documents');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await open('Spiti');
    await open('Goa');
    expect(stored['Goa']!.single['id'], originalId);
    expect(find.text('Travel documents'), findsOneWidget);
    expect(checked(), isTrue);
    await tester.tap(find.text('Travel documents'));
    await tester.pumpAndSettle();
    expect(checked(), isFalse);
    expect(stored['Goa']!.single['packed'], isFalse);
    await tester.tap(find.byTooltip('Edit item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove item'));
    await tester.pumpAndSettle();
    expect(find.textContaining('“Travel documents”'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(stored['Goa']!, hasLength(1));
    await tester.tap(find.text('Remove item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Travel documents'), findsNothing);
    expect(stored['Goa']!, isEmpty);
  });
}
