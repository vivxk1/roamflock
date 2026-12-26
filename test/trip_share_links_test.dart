import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _ShareCommunity implements CommunityData {
  final List<TripData> trips;
  bool joined = false;

  _ShareCommunity([this.trips = const []]);

  @override
  Future<List<TripData>> feed(
    bool joinedOnly,
    String search,
    int offset,
  ) async => trips;

  @override
  Future<void> membership(String tripId, bool join) async {
    joined = join;
  }

  @override
  Future<TripData?> group(String tripId) async => null;

  @override
  Future<TripData?> preview(String tripId) async {
    final index = trips.indexWhere((trip) => trip['id'] == tripId);
    if (index == -1) return null;
    return {
      ...trips[index],
      'activities': [
        {'name': 'Beach walk', 'activity_date': '2026-12-23'},
      ],
    };
  }
}

TripData _trip(String id, String name) => {
  'id': id,
  'name': name,
  'destination': 'Goa',
  'host_name': 'Mira',
  'is_host': false,
  'joined': false,
  'people': 1,
  'guest_limit': null,
  'guest_count': 0,
};

void main() {
  test('A shared link carries the trip id', () {
    expect(
      tripShareLink(
        'trip-123',
        base: Uri.parse('http://localhost:3000/discover?search=goa'),
      ),
      'http://localhost:3000/?trip=trip-123',
    );
    expect(
      tripShareLink(
        'trip-123',
        base: Uri.parse('https://app.example/?sharecode=ABC'),
      ),
      'https://app.example/?trip=trip-123&sharecode=ABC',
    );
  });

  test('A shared trip id is read from the link', () {
    expect(
      sharedTripIdFrom(Uri.parse('http://localhost:3000/?trip=goa-2027')),
      'goa-2027',
    );
    expect(sharedTripIdFrom(Uri.parse('http://localhost:3000/')), isNull);
    expect(sharedTripIdFrom(Uri.parse('http://localhost:3000/?trip=')), isNull);
  });

  testWidgets('A traveller can copy the share link of a trip', (tester) async {
    final store = _ShareCommunity([_trip('goa', 'Weekend')]);
    await tester.pumpWidget(
      MaterialApp(home: CommunityScreen(store: store, joined: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share link'));
    await tester.pumpAndSettle();
    expect(find.text('Share this trip'), findsOneWidget);
    expect(find.textContaining('trip=goa'), findsOneWidget);

    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(find.text('Share this trip'), findsNothing);
  });

  testWidgets('A shared link opens the trip preview and can join it', (
    tester,
  ) async {
    final store = _ShareCommunity([_trip('goa', 'Weekend')]);
    await tester.pumpWidget(
      MaterialApp(
        home: SharedTripOpener(
          tripId: 'goa',
          store: store,
          child: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Weekend'), findsOneWidget);
    expect(find.text('Beach walk'), findsOneWidget);
    await tester.tap(find.text('Join group'));
    await tester.pumpAndSettle();
    expect(store.joined, isTrue);
  });

  testWidgets('A shared link to a trip that is gone explains itself', (
    tester,
  ) async {
    final store = _ShareCommunity();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedTripOpener(
          tripId: 'missing',
          store: store,
          child: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This trip is no longer listed in Discover.'), findsOneWidget);
    expect(store.joined, isFalse);
  });
}
