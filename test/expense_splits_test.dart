import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Splits implements ExpenseSplitsData {
  _Splits({this.isHost = true});

  bool isHost;
  bool failLoad = false;
  bool failSave = false;
  int splitSaves = 0;
  int settlements = 0;
  String? lastPaidBy;
  Map<String, int>? lastSplits;
  String? lastRecipient;
  int? lastAmount;
  String? lastNote;

  static const host = 'u-host';
  static const guest = 'u-guest';
  static const third = 'u-third';
  static const expenseId = 'e-1';

  TripData snapshot() => {
        'is_host': isHost,
        'me': isHost ? host : guest,
        'members': [
          {'user_id': host, 'name': 'Vivek'},
          {'user_id': guest, 'name': 'Asha'},
          {'user_id': third, 'name': 'Rohan'},
        ],
        'expenses': [
          {
            'id': expenseId,
            'name': 'Dinner',
            'amount_paise': 90000,
            'paid_by': host,
            'paid_by_name': 'Vivek',
            'splits': splits,
          },
        ],
        'settlements': settlementsRows,
      };

  List<TripData> splits = [];
  List<TripData> settlementsRows = [];

  @override
  Future<TripData> load(String trip) async {
    if (failLoad) throw StateError('Offline');
    return snapshot();
  }

  @override
  Future<void> setSplits(
    String expense,
    String? paidBy,
    Map<String, int> splits,
  ) async {
    if (failSave) throw StateError('Offline');
    splitSaves++;
    lastPaidBy = paidBy;
    lastSplits = splits;
    this.splits = [
      for (final entry in splits.entries)
        {'user_id': entry.key, 'name': 'Traveller', 'share_paise': entry.value},
    ];
  }

  @override
  Future<void> settleUp(
    String trip,
    String toUser,
    int amountPaise,
    String? note,
  ) async {
    if (failSave) throw StateError('Offline');
    settlements++;
    lastRecipient = toUser;
    lastAmount = amountPaise;
    lastNote = note;
    settlementsRows = [
      ...settlementsRows,
      {
        'id': 's-1',
        'from_user': isHost ? host : guest,
        'from_name': isHost ? 'Vivek' : 'Asha',
        'to_user': toUser,
        'to_name': 'Vivek',
        'amount_paise': amountPaise,
        'note': note ?? '',
      },
    ];
  }
}

Future<void> open(WidgetTester tester, ExpenseSplitsData store, {Size? size}) async {
  if (size != null) await tester.binding.setSurfaceSize(size);
  await tester.pumpWidget(
    MaterialApp(
      home: ExpenseSplitsScreen(
        store: store,
        trip: 't-1',
        tripName: 'Goa Sunset',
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

const _members = [
  {'user_id': 'a', 'name': 'Asha'},
  {'user_id': 'b', 'name': 'Rohan'},
  {'user_id': 'c', 'name': 'Vivek'},
];

void main() {
  test('equalShares distributes integer paise remainder deterministically', () {
    expect(
      equalShares(10000, ['a', 'b', 'c']),
      {'a': 3334, 'b': 3333, 'c': 3333},
    );
    expect(equalShares(90000, const []), isEmpty);
  });

  test('splitBalances derives equal shares and settlement deltas', () {
    final members = _members.map(TripData.from).toList();
    final balances = splitBalances(
      members,
      [
        {
          'name': 'Dinner',
          'amount_paise': 90000,
          'paid_by': 'c',
          'splits': [],
        },
      ],
      [
        {
          'from_user': 'a',
          'to_user': 'c',
          'amount_paise': 30000,
        },
      ],
    );
    final byId = {for (final b in balances) b.userId: b.netPaise};
    expect(byId['a'], 0);
    expect(byId['b'], -30000);
    expect(byId['c'], 30000);
  });

  test('splitBalances uses custom shares and suggestedTransfers simplifies debt', () {
    final members = _members.map(TripData.from).toList();
    final balances = splitBalances(
      members,
      [
        {
          'name': 'Cab',
          'amount_paise': 50000,
          'paid_by': 'a',
          'splits': [
            {'user_id': 'b', 'share_paise': 50000},
          ],
        },
      ],
      [],
    );
    final byId = {for (final b in balances) b.userId: b.netPaise};
    expect(byId['a'], 50000);
    expect(byId['b'], -50000);
    expect(byId['c'], 0);
    final transfers = suggestedTransfers(balances);
    expect(transfers.length, 1);
    expect(transfers.first.amountPaise, 50000);
    expect(transfers.first.toName, 'Asha');
  });

  testWidgets('Host saves a custom split with exact total', (tester) async {
    final store = _Splits();
    await open(tester, store);
    expect(find.text('Custom split'), findsOneWidget);
    expect(find.text('You are owed ₹600'), findsOneWidget);
    await tap(tester, 'Custom split');
    expect(find.text('Split adds up  ₹900'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Asha’s share'), '400');
    await tester.pumpAndSettle();
    expect(find.text('Over by  ₹100'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Rohan’s share'), '200');
    await tester.pumpAndSettle();
    expect(find.text('Split adds up  ₹900'), findsOneWidget);
    await tap(tester, 'Save split');
    expect(store.splitSaves, 1);
    expect(store.lastPaidBy, _Splits.host);
    expect(store.lastSplits, {
      _Splits.host: 30000,
      _Splits.guest: 40000,
      _Splits.third: 20000,
    });
  });

  testWidgets('Invalid split total is rejected before saving', (tester) async {
    final store = _Splits();
    await open(tester, store);
    await tap(tester, 'Custom split');
    await tester.enterText(find.widgetWithText(TextField, 'Asha’s share'), '999');
    await tester.pumpAndSettle();
    await tap(tester, 'Save split');
    expect(store.splitSaves, 0);
    expect(find.textContaining('Split amounts must add up'), findsOneWidget);
  });

  testWidgets('Guest sees balances but no custom split control', (tester) async {
    final store = _Splits(isHost: false);
    await open(tester, store);
    expect(find.text('Custom split'), findsNothing);
    expect(find.text('You owe ₹300'), findsOneWidget);
    expect(find.text('Settle up'), findsWidgets);
  });

  testWidgets('Settle up records a payment and refreshes balances', (tester) async {
    final store = _Splits(isHost: false);
    await open(tester, store);
    await tap(tester, 'Settle up');
    await tester.enterText(find.widgetWithText(TextField, 'Amount in rupees'), '300');
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Note (optional)'), 'UPI');
    await tester.pumpAndSettle();
    await tap(tester, 'Record payment');
    expect(store.settlements, 1);
    expect(store.lastAmount, 30000);
    expect(store.lastNote, 'UPI');
    expect(find.text('You owe ₹300'), findsNothing);
    expect(find.text('owes ₹300'), findsOneWidget);
  });

  testWidgets('Load and save errors surface real details and can retry', (tester) async {
    final store = _Splits()..failLoad = true;
    await open(tester, store);
    expect(find.textContaining('Offline'), findsOneWidget);
    store.failLoad = false;
    await tap(tester, 'Retry');
    expect(find.text('Dinner'), findsOneWidget);
    store.failSave = true;
    await tap(tester, 'Custom split');
    await tap(tester, 'Save split');
    expect(find.textContaining('Offline'), findsOneWidget);
  });

  testWidgets('Small-phone layout at 393x852 does not overflow', (tester) async {
    await open(tester, _Splits(), size: const Size(393, 852));
    expect(tester.takeException(), isNull);
    await tap(tester, 'Custom split');
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Small-phone layout at 320x568 does not overflow', (tester) async {
    await open(tester, _Splits(), size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Custom split'), 200, maxScrolls: 20);
    expect(tester.takeException(), isNull);
    await tap(tester, 'Custom split');
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });
}
