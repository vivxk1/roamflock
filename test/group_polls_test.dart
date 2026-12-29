import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Polls implements GroupPollsData {
  _Polls(this.rows, {this.isHost = true, this.failSave = false});
  List<TripData> rows;
  bool isHost;
  bool failLoad = false;
  bool failSave;
  int created = 0;
  int votes = 0;
  int closed = 0;
  String? lastQuestion;
  List<String>? lastOptions;
  String? lastVote;
  bool? lastClosed;
  Completer<void>? pending;

  @override
  Future<GroupPollsSnapshot> polls(String trip) async {
    if (failLoad) throw StateError('Offline');
    return GroupPollsSnapshot(
      isHost,
      rows
          .map(
            (row) => TripData.from(
              {
                ...row,
                'is_host': isHost,
                'options': [
                  for (final option in (row['options'] as List).cast<TripData>())
                    TripData.from(option),
                ],
              },
            ),
          )
          .toList(),
    );
  }

  @override
  Future<void> create(String trip, String question, List<String> options) async {
    created++;
    lastQuestion = question;
    lastOptions = options;
    if (failSave) throw StateError('Offline');
  }

  @override
  Future<void> vote(String poll, String option) async {
    votes++;
    lastVote = option;
    if (failSave) throw StateError('Offline');
    if (pending != null) await pending!.future;
    for (final row in rows) {
      if (row['id'] != poll) continue;
      for (final entry in (row['options'] as List).cast<TripData>()) {
        if (entry['id'] == option) {
          entry['votes'] = (entry['votes'] as int) + 1;
          entry['voters'] = [
            ...(entry['voters'] as List).cast<String>(),
            'Vivek',
          ];
        }
      }
      row['my_vote'] = option;
      row['total_votes'] = (row['total_votes'] as int) + 1;
    }
  }

  @override
  Future<void> setClosed(String poll, bool closed) async {
    this.closed++;
    lastClosed = closed;
    if (failSave) throw StateError('Offline');
    for (final row in rows) {
      if (row['id'] == poll) {
        row['closed'] = closed;
        row['can_vote'] = !closed;
      }
    }
  }
}

TripData _samplePoll({bool closed = false, String? myVote}) => {
  'id': 'p1',
  'question': 'Which activity first?',
  'closed': closed,
  'can_vote': !closed,
  'my_vote': myVote,
  'total_votes': 3,
  'options': [
    {
      'id': 'o1',
      'label': 'Snorkelling',
      'votes': 2,
      'voters': ['Vivek', 'Sanket'],
    },
    {
      'id': 'o2',
      'label': 'Sunset hike',
      'votes': 1,
      'voters': ['Asha'],
    },
  ],
};

void main() {
  Future<void> open(WidgetTester tester, _Polls store) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GroupPollsScreen(
          store: store,
          trip: 'trip',
          tripName: 'Goa 2027',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  test('parsePollOptions trims, deduplicates and caps at six', () {
    expect(
      parsePollOptions(' Snorkelling \n\nSunset hike\nsnorkelling\nBeach dinner\nA\nB\nC\nD'),
      ['Snorkelling', 'Sunset hike', 'Beach dinner', 'A', 'B', 'C'],
    );
    expect(parsePollOptions('  \n '), isEmpty);
  });

  test('pollPercent handles zero votes and rounds', () {
    expect(pollPercent(0, 0), 0);
    expect(pollPercent(2, 3), 67);
    expect(pollPercent(3, 3), 100);
  });

  testWidgets('Shows question, counts, percentages and voter names', (
    tester,
  ) async {
    final store = _Polls([_samplePoll()]);
    await open(tester, store);
    expect(find.text('Goa 2027'), findsOneWidget);
    expect(find.text('Which activity first?'), findsOneWidget);
    expect(find.text('3 votes'), findsOneWidget);
    expect(find.text('2 (67%)'), findsOneWidget);
    expect(find.text('1 (33%)'), findsOneWidget);
    expect(find.text('Vivek, Sanket'), findsOneWidget);
    expect(find.text('Close poll'), findsOneWidget);
    expect(find.text('New poll'), findsOneWidget);
  });

  testWidgets('Voting records the choice and updates results', (tester) async {
    final store = _Polls([_samplePoll()]);
    await open(tester, store);
    await tester.tap(find.text('Vote').last);
    await tester.pumpAndSettle();
    expect(store.lastVote, 'o2');
    expect(store.votes, 1);
    expect(find.text('Sunset hike · Your vote'), findsOneWidget);
    expect(find.text('4 votes'), findsOneWidget);
    expect(find.text('2 (50%)'), findsNWidgets(2));
  });

  testWidgets('Tapping an option label also records the vote', (tester) async {
    final store = _Polls([_samplePoll()]);
    await open(tester, store);
    await tap(tester, 'Sunset hike');
    await tester.pumpAndSettle();
    expect(store.lastVote, 'o2');
    expect(store.votes, 1);
    expect(find.text('Sunset hike · Your vote'), findsOneWidget);
  });

  testWidgets('Closed poll cannot be voted on; host can reopen it', (
    tester,
  ) async {
    final store = _Polls([_samplePoll(closed: true)]);
    await open(tester, store);
    expect(find.text('Closed'), findsOneWidget);
    expect(find.text('Vote'), findsNothing);
    expect(find.text('Reopen poll'), findsOneWidget);
    await tap(tester, 'Reopen poll');
    expect(store.lastClosed, false);
    expect(find.text('Vote'), findsNWidgets(2));
  });

  testWidgets('Host can create the first poll when no polls exist', (
    tester,
  ) async {
    final store = _Polls(const []);
    await open(tester, store);
    expect(find.text('No polls yet.'), findsOneWidget);
    expect(find.text('New poll'), findsOneWidget);
    await tap(tester, 'New poll');
    await tester.enterText(find.widgetWithText(TextField, 'Question'), 'First?');
    await tester.enterText(
      find.widgetWithText(TextField, 'Options (one per line)'),
      'Yes\nNo',
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Create poll');
    expect(store.created, 1);
    expect(store.lastOptions, ['Yes', 'No']);
  });

  testWidgets('Host creates a poll; duplicate or single options are rejected', (
    tester,
  ) async {
    final store = _Polls([_samplePoll()]);
    await open(tester, store);
    await tap(tester, 'New poll');
    expect(find.text('New group poll'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Question'),
      'Which beach?',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Options (one per line)'),
      'Palolem',
    );
    await tap(tester, 'Create poll');
    expect(find.text('Enter at least 2 different options.'), findsOneWidget);
    expect(store.created, 0);

    await tester.enterText(
      find.widgetWithText(TextField, 'Options (one per line)'),
      'Palolem\nAnjuna\npalolem',
    );
    await tester.pumpAndSettle();
    expect(find.text('2/6 options'), findsOneWidget);
    await tap(tester, 'Create poll');
    expect(store.created, 1);
    expect(store.lastQuestion, 'Which beach?');
    expect(store.lastOptions, ['Palolem', 'Anjuna']);
  });

  testWidgets('Guests see results without host controls; failed vote shows error', (
    tester,
  ) async {
    final store = _Polls([_samplePoll()], isHost: false, failSave: true);
    await open(tester, store);
    expect(find.text('New poll'), findsNothing);
    expect(find.text('Close poll'), findsNothing);
    await tester.tap(find.text('Vote').last);
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t record your vote. Offline'), findsOneWidget);
    expect(find.text('Sunset hike · Your vote'), findsNothing);
  });

  testWidgets('Busy state disables voting until the vote completes', (
    tester,
  ) async {
    final store = _Polls([_samplePoll()])..pending = Completer<void>();
    await open(tester, store);
    await tester.tap(find.text('Vote').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton && widget.tooltip == 'Refresh polls',
            ),
          )
          .onPressed,
      isNull,
    );
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Sunset hike · Your vote'), findsOneWidget);
  });

  testWidgets('Poll load error can be retried', (tester) async {
    final store = _Polls([_samplePoll()])..failLoad = true;
    await open(tester, store);
    expect(find.text('Couldn’t load polls. Offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    store.failLoad = false;
    await tap(tester, 'Retry');
    expect(find.text('Which activity first?'), findsOneWidget);
  });

  for (final size in [const Size(393, 852), const Size(320, 568)]) {
    testWidgets('Group polls and editor fit small phones at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final busyPoll = TripData.from({
        ..._samplePoll(),
        'options': [
          for (var i = 1; i <= 6; i++)
            {
              'id': 'o$i',
              'label': 'Activity option number $i with a longer name',
              'votes': 2,
              'voters': ['Vivek', 'Sanket', 'Asha', 'Riya'],
            },
        ],
        'total_votes': 12,
      });
      await open(tester, _Polls([busyPoll]));
      expect(find.text('Which activity first?'), findsOneWidget);
      await tap(tester, 'New poll');
      expect(find.text('New group poll'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(tester.takeException(), isNull);
    });
  }
}
