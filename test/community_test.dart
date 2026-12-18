import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Community implements CommunityData {
  bool joined = false;
  bool full = false;
  @override
  Future<List<TripData>> feed(
    bool joinedOnly,
    String search,
    int offset,
  ) async {
    if ((joinedOnly && !joined) ||
        !'goa weekend'.contains(search.toLowerCase())) {
      return [];
    }
    return [
      {
        'id': 'goa',
        'name': 'Weekend',
        'destination': 'Goa',
        'is_public': true,
        'guest_limit': full ? 1 : null,
        'guest_count': full ? 1 : 0,
        'is_host': false,
        'joined': joined,
        'people': joined ? 2 : 1,
        'host_name': 'Mira',
      },
    ];
  }

  @override
  Future<void> membership(String tripId, bool join) async {
    joined = join;
  }

  @override
  Future<TripData?> preview(String tripId) async => {
    'name': 'Weekend',
    'destination': 'Goa',
    'host_name': 'Mira',
    'guest_limit': full ? 1 : null,
    'guest_count': full ? 1 : 0,
    'activities': [
      {'name': 'Beach walk', 'activity_date': '2026-12-23'},
    ],
  };

  @override
  Future<TripData?> group(String tripId) async => joined
      ? {
          'name': 'Weekend',
          'destination': 'Goa',
          'people': [
            {'name': 'Mira', 'host': true},
            {'name': 'Vivek', 'host': false},
          ],
          'activities': [
            {'name': 'Beach walk', 'activity_date': '2026-12-23'},
          ],
        }
      : null;
}

void main() {
  testWidgets('Find, join, view the group, reopen Joined trips, and leave', (
    tester,
  ) async {
    final store = _Community();
    Future<void> open(bool joined) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CommunityScreen(key: UniqueKey(), store: store, joined: joined),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await open(false);
    await tester.enterText(find.byType(TextField), 'Delhi');
    await tester.tap(find.byTooltip('Search trips'));
    await tester.pumpAndSettle();
    expect(find.text('No trips match your search.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Goa');
    await tester.tap(find.byTooltip('Search trips'));
    await tester.pumpAndSettle();
    await tap('Join trip');
    expect(store.joined, isTrue);
    await tap('View group');
    expect(find.text('Beach walk'), findsOneWidget);
    expect(find.text('Vivek'), findsOneWidget);
    expect(find.text('Packing list'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await open(true);
    expect(find.text('Weekend'), findsOneWidget);
    await tap('Leave trip');
    expect(find.text('You haven’t joined any trips yet.'), findsOneWidget);
    expect(store.joined, isFalse);
  });

  testWidgets(
    'Previewing a listed trip is read-only until the traveller joins',
    (tester) async {
      final store = _Community();
      await tester.pumpWidget(
        MaterialApp(home: CommunityScreen(store: store, joined: false)),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Preview trip');
      expect(find.text('Beach walk'), findsOneWidget);
      expect(find.text('Photo archive'), findsNothing);
      expect(find.text('Vivek'), findsNothing);
      await tap('Close');
      expect(store.joined, isFalse);
      await tap('Preview trip');
      await tap('Join group');
      expect(store.joined, isTrue);
      expect(find.text('View group'), findsOneWidget);
    },
  );

  testWidgets(
    'Full trips show their limit and keep join disabled in the preview',
    (tester) async {
      final store = _Community()..full = true;
      await tester.pumpWidget(
        MaterialApp(home: CommunityScreen(store: store, joined: false)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Full · 1 / 1 guests'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Trip full'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Preview trip'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Trip full'),
            )
            .onPressed,
        isNull,
      );
      expect(store.joined, isFalse);
    },
  );

  testWidgets('Sharing a trip is an explicit choice on the create form', (
    tester,
  ) async {
    final rows = <TripData>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripsSection(
            load: () async => rows,
            save: (trip) async => rows.add(trip),
            update: (id, changes) async => changes,
            tripSectionsBuilder: (_) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a trip'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.enterText(find.byType(TextFormField).first, 'Weekend');
    await tester.enterText(find.byType(TextFormField).last, 'Goa');
    await tester.enterText(find.byKey(const ValueKey('guest-limit')), '2');
    await tester.ensureVisible(find.text('List in Discover'));
    await tester.tap(find.text('List in Discover'));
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
    expect(rows.single['is_public'], isTrue);
    expect(rows.single['guest_limit'], 2);
  });
}
