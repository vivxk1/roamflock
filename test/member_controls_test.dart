import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Members implements MemberControlsData {
  bool removed = false;
  bool failLoad = false;
  bool failSave = false;
  int changes = 0;
  Completer<void>? pending;

  @override
  Future<List<TripData>> members(String trip) async {
    if (failLoad) throw StateError('Offline');
    return [
      {'user_id': 'guest', 'name': 'Sanket', 'removed': removed},
    ];
  }

  @override
  Future<void> setRemoved(String trip, String person, bool value) async {
    changes++;
    if (failSave) throw StateError('Offline');
    if (pending != null) await pending!.future;
    removed = value;
  }
}

class _Attendance implements AttendanceData {
  _Attendance(this.host);
  final bool host;
  @override
  Future<TripData?> roster(String trip) async => {
    'is_host': host,
    'can_change': false,
    'committed': false,
    'committed_count': 0,
    'people': <TripData>[],
  };
  @override
  Future<void> commit(String trip, bool attending) async {}
  @override
  Future<List<TripData>> history() async => [];
  @override
  Future<void> report(String id, String outcome) async {}
}

void main() {
  Future<void> open(WidgetTester tester, _Members store) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MemberControlsScreen(store: store, trip: 'trip'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Removal requires confirmation; cancellation changes nothing', (
    tester,
  ) async {
    final store = _Members();
    await open(tester, store);
    await tap(tester, 'Remove member');
    expect(find.text('Remove Sanket?'), findsOneWidget);
    expect(store.changes, 0);
    await tap(tester, 'Cancel');
    expect(store.removed, false);
    expect(store.changes, 0);
  });

  testWidgets(
    'Confirmed removal moves guest to removed list; rejoining needs confirmation',
    (tester) async {
      final store = _Members();
      await open(tester, store);
      await tap(tester, 'Remove member');
      await tap(tester, 'Remove member');
      expect(store.removed, true);
      expect(find.text('Removed from this trip'), findsOneWidget);
      expect(find.text('Current guests'), findsNothing);
      await tap(tester, 'Allow rejoining');
      expect(store.removed, true);
      expect(
        find.textContaining('They will not be added automatically.'),
        findsOneWidget,
      );
      await tap(tester, 'Allow rejoining');
      expect(store.removed, false);
      expect(store.changes, 2);
    },
  );

  testWidgets('Failed removal does not show a successful result', (
    tester,
  ) async {
    final store = _Members()..failSave = true;
    await open(tester, store);
    await tap(tester, 'Remove member');
    await tap(tester, 'Remove member');
    expect(store.removed, false);
    expect(find.text('Current guests'), findsOneWidget);
    expect(find.text('Member removed from this trip.'), findsNothing);
    expect(
      find.text('Couldn’t update this member. Refresh and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('Member list can recover after a load error', (tester) async {
    final store = _Members()..failLoad = true;
    await open(tester, store);
    expect(find.text('Couldn’t load member controls. Retry'), findsOneWidget);
    store.failLoad = false;
    await tap(tester, 'Couldn’t load member controls. Retry');
    expect(find.text('Sanket'), findsOneWidget);
  });

  testWidgets('Saving disables further changes until the operation completes', (
    tester,
  ) async {
    final store = _Members()..pending = Completer<void>();
    await open(tester, store);
    await tap(tester, 'Remove member');
    await tap(tester, 'Remove member');
    expect(store.changes, 1);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Remove member'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton && widget.tooltip == 'Refresh members',
            ),
          )
          .onPressed,
      isNull,
    );
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(store.removed, true);
  });

  testWidgets('Only a host sees Manage members; returning refreshes group', (
    tester,
  ) async {
    final members = _Members();
    int refreshes = 0;
    Future<void> openRoster(bool host) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GroupAttendance(
              key: UniqueKey(),
              store: _Attendance(host),
              tripId: 'trip',
              originalPeople: const [],
              memberControls: members,
              onMembershipChanged: () => refreshes++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await openRoster(false);
    expect(find.text('Manage members'), findsNothing);
    await openRoster(true);
    await tap(tester, 'Manage members');
    expect(find.text('Sanket'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });
}
