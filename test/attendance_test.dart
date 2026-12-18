import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Store implements AttendanceData {
  bool committed = false;
  String? answer;

  @override
  Future<void> commit(String trip, bool attending) async =>
      committed = attending;

  @override
  Future<TripData?> roster(String trip) async => {
    'is_host': false,
    'committed': committed,
    'can_change': true,
    'committed_count': committed ? 1 : 0,
    'people': [
      {'name': 'Mira', 'host': true, 'attended': 0, 'missed': 0},
      {'name': 'Vivek', 'host': false, 'attended': 0, 'missed': 0},
    ],
  };

  @override
  Future<List<TripData>> history() async => [
    {
      'id': 'one',
      'name': 'Hill walk',
      'start': '2026-10-01',
      'end': '2026-10-02',
      'as_host': false,
      'outcome': answer ?? 'pending',
      'host_report': 'missed',
      'traveller_report': answer,
      'can_report': answer == null,
    },
  ];

  @override
  Future<void> report(String id, String outcome) async => answer = outcome;
}

void main() {
  testWidgets('Joined travellers can commit and withdraw', (tester) async {
    final store = _Store();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupAttendance(
            store: store,
            tripId: 'trip',
            originalPeople: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 joined · 0 committed'), findsOneWidget);
    await tester.tap(find.text('Commit to this trip'));
    await tester.pumpAndSettle();
    expect(store.committed, true);
    expect(find.text('1 joined · 1 committed'), findsOneWidget);
    await tester.tap(find.text('Withdraw commitment'));
    await tester.pumpAndSettle();
    expect(store.committed, false);
    expect(find.text('1 joined · 0 committed'), findsOneWidget);
  });
  testWidgets('A pending report only affects the rating after confirmation', (
    tester,
  ) async {
    final store = _Store();
    await tester.pumpWidget(MaterialApp(home: AttendanceScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('No confirmed attendance yet'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Missed'));
    await tester.pumpAndSettle();
    expect(store.answer, isNull);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('0% attendance · 0 attended · 1 missed'), findsOneWidget);
  });
}
