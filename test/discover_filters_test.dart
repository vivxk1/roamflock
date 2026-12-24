import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

TripData _trip(
  String id, {
  String name = 'Goa weekend',
  String destination = 'Goa',
  String? startingCity = 'Mumbai',
  String? travelStyle = 'relaxed',
  int? maxPaise = 500000,
  int? guestLimit,
  int guestCount = 0,
  String? startDate,
  String? endDate,
  bool isPublic = true,
  bool joined = false,
}) =>
    {
      'id': id,
      'name': name,
      'destination': destination,
      'start_date': startDate,
      'end_date': endDate,
      'is_public': isPublic,
      'is_host': false,
      'joined': joined,
      'people': 1,
      'host_name': 'Mira',
      'guest_limit': guestLimit,
      'guest_count': guestCount,
      'starting_city': startingCity,
      'travel_style': travelStyle,
      'expected_min_paise': maxPaise,
      'expected_max_paise': maxPaise,
    };

class _FilterCommunity implements CommunityData {
  _FilterCommunity(this.trips);
  final List<TripData> trips;
  final List<String> calls = <String>[];
  bool joined = false;

  @override
  Future<List<TripData>> feed(
    bool joinedOnly,
    String search,
    int offset,
  ) async {
    calls.add('$joinedOnly|$search|$offset');
    final term = search.toLowerCase();
    return trips
        .where(
          (trip) =>
              (joinedOnly
                  ? trip['joined'] == true
                  : trip['is_public'] == true) &&
              '${trip['name']} ${trip['destination']}'
                  .toLowerCase()
                  .contains(term),
        )
        .skip(offset)
        .take(21)
        .toList();
  }

  @override
  Future<void> membership(String tripId, bool join) async {
    joined = join;
    final index = trips.indexWhere((trip) => trip['id'] == tripId);
    if (index != -1) trips[index] = {...trips[index], 'joined': join};
  }

  @override
  Future<TripData?> group(String tripId) async =>
      joined ? {'name': 'Goa weekend'} : null;

  @override
  Future<TripData?> preview(String tripId) async => {
    ..._trip(tripId),
    'activities': [
      {'name': 'Beach walk', 'activity_date': '2026-12-23'},
    ],
  };
}

void main() {
  Future<void> open(
    WidgetTester tester,
    CommunityData store, {
    bool joined = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CommunityScreen(
          key: UniqueKey(),
          store: store,
          joined: joined,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> expandFilters(WidgetTester tester) async {
    await tap(tester, 'Filter trips');
  }

  Future<void> applyFilters(WidgetTester tester) async {
    await tap(tester, 'Apply filters');
  }

  testWidgets('Filters Discover trips by city, style, places, budget and dates', (
    tester,
  ) async {
    final store = _FilterCommunity([
      _trip('a', name: 'Goa relaxed', startingCity: 'Mumbai'),
      _trip('b', name: 'Goa adventure', startingCity: 'Pune', travelStyle: 'adventure', maxPaise: 600000),
      _trip('c', name: 'Goa full', startingCity: 'Pune', travelStyle: 'adventure', maxPaise: 600000, guestLimit: 4, guestCount: 4),
      _trip('d', name: 'Goa costly', startingCity: 'Pune', travelStyle: 'adventure', maxPaise: 900000),
      _trip('e', name: 'Goa private', startingCity: 'Pune', travelStyle: 'adventure', maxPaise: 600000, isPublic: false),
    ]);
    await open(tester, store);
    await expandFilters(tester);

    final fields = find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'pune');
    await tester.tap(
      find.descendant(
        of: find.byType(ExpansionTile),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Adventure');
    await tester.tap(
      find.widgetWithText(SwitchListTile, 'Available places only'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '6000');
    await applyFilters(tester);

    expect(find.text('Goa adventure'), findsOneWidget);
    expect(find.text('Goa relaxed'), findsNothing);
    expect(find.text('Goa full'), findsNothing);
    expect(find.text('Goa costly'), findsNothing);
    expect(find.text('Goa private'), findsNothing);

    await tap(tester, 'Clear filters');
    expect(find.text('Goa adventure'), findsOneWidget);
    expect(find.text('Goa relaxed'), findsOneWidget);
    expect(find.text('Goa full'), findsOneWidget);
    expect(find.text('Goa costly'), findsOneWidget);
    expect(find.text('Goa private'), findsNothing);
  });

  testWidgets('Date boundaries include trips on the selected start and end days', (
    tester,
  ) async {
    final now = DateTime.now();
    String day(int value) =>
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${value.toString().padLeft(2, '0')}';
    final store = _FilterCommunity([
      _trip('inside', name: 'Inside dates', startDate: day(15), endDate: day(20)),
      _trip('early', name: 'Starts early', startDate: day(14), endDate: day(20)),
      _trip('late', name: 'Ends late', startDate: day(15), endDate: day(21)),
    ]);
    await open(tester, store);
    await expandFilters(tester);

    await tap(tester, 'Start on or after');
    await tap(tester, '15');
    await tap(tester, 'OK');
    await tap(tester, 'End on or before');
    await tap(tester, '20');
    await tap(tester, 'OK');

    expect(find.text('Inside dates'), findsOneWidget);
    expect(find.text('Starts early'), findsNothing);
    expect(find.text('Ends late'), findsNothing);
  });

  testWidgets('Combines search with filters, checks pagination and allows joining', (
    tester,
  ) async {
    final store = _FilterCommunity([
      for (var i = 0; i < 24; i++)
        _trip('m$i', name: 'Mumbai trip $i', destination: 'Goa'),
      _trip('kochi', name: 'Kochi escape', destination: 'Goa', startingCity: 'Kochi'),
    ]);
    await open(tester, store);
    await expandFilters(tester);

    final cityField = find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.byType(TextField),
    ).first;
    await tester.enterText(cityField, 'Kochi');
    await applyFilters(tester);

    expect(store.calls, contains('false||0'));
    expect(store.calls, contains('false||20'));
    expect(find.text('Kochi escape'), findsOneWidget);
    expect(find.text('Mumbai trip 0'), findsNothing);

    final searchField = find.byType(TextField).first;
    await tester.enterText(searchField, 'Delhi');
    await tester.tap(find.byTooltip('Search trips'));
    await tester.pumpAndSettle();
    expect(
      find.text('No trips match your filters. Try clearing them.'),
      findsOneWidget,
    );

    await tester.enterText(searchField, 'Goa');
    await tester.tap(find.byTooltip('Search trips'));
    await tester.pumpAndSettle();
    await tap(tester, 'Join trip');
    expect(store.joined, isTrue);
    expect(find.text('Kochi escape'), findsOneWidget);
  });

  testWidgets('Rejects an invalid budget without filtering the list', (
    tester,
  ) async {
    final store = _FilterCommunity([
      _trip('a', name: 'Goa weekend'),
      _trip('b', name: 'Goa costly', maxPaise: 900000),
    ]);
    await open(tester, store);
    await expandFilters(tester);

    final budgetField = find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.byType(TextField),
    ).last;
    await tester.enterText(budgetField, '12.345');
    await applyFilters(tester);

    expect(
      find.text('Enter a rupee amount with up to 2 decimal places.'),
      findsOneWidget,
    );
    expect(find.text('Goa costly'), findsOneWidget);
  });
}
