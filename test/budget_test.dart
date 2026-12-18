import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

void main() {
  testWidgets('Budget, paise, retry and overspending survive reopening', (
    tester,
  ) async {
    int? limit;
    final expenses = <String, TripData>{};
    bool loseFirstResponse = true;
    int removalAttempts = 0;
    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripBudget(
              key: UniqueKey(),
              load: (offset, count) async => (
                limit: limit,
                spent: expenses.values.fold<int>(
                  0,
                  (sum, row) => sum + (row['amount_paise'] as int),
                ),
                recent: expenses.values.skip(offset).take(count).toList(),
              ),
              setBudget: (amount) async => limit = amount,
              removeExpense: (expense) async {
                removalAttempts++;
                if (removalAttempts == 1) throw Exception('Offline');
                expenses.remove(expense['id']);
              },
              updateExpense: (id, changes) async =>
                  expenses[id]!.addAll(changes),
              addExpense: (id, name, amount) async {
                expenses.putIfAbsent(
                  id,
                  () => {'id': id, 'name': name, 'amount_paise': amount},
                );
                if (loseFirstResponse) {
                  loseFirstResponse = false;
                  throw Exception('Lost response');
                }
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await open();
    await tap('Set budget');
    await tester.enterText(find.byType(TextFormField), '1000');
    await tap('Save');
    expect(find.text('Left  ₹1000'), findsOneWidget);
    await tap('Add expense');
    await tester.enterText(find.byType(TextFormField).first, 'Lunch');
    await tester.enterText(find.byType(TextFormField).last, '350.001');
    await tap('Save');
    expect(find.textContaining('2 decimal places'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, '350.50');
    await tap('Save');
    expect(find.textContaining('Couldn’t save'), findsOneWidget);
    await tap('Save');
    expect(expenses.length, 1);
    await open();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Spent  ₹350.50'), findsOneWidget);
    expect(find.text('Left  ₹649.50'), findsOneWidget);
    await tap('Edit budget');
    await tester.enterText(find.byType(TextFormField), '300');
    await tap('Save');
    expect(find.text('Over budget  ₹50.50'), findsOneWidget);
    final lunchId = expenses.keys.single;
    await tester.tap(find.byTooltip('Edit expense'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .controller
          .text,
      '350.50',
    );
    await tester.enterText(find.byType(TextFormField).first, 'Dinner');
    await tester.enterText(find.byType(TextFormField).last, '240.25');
    await tap('Save changes');
    await open();
    expect(expenses.keys.single, lunchId);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Spent  ₹240.25'), findsOneWidget);
    expect(find.text('Left  ₹59.75'), findsOneWidget);
    for (var i = 1; i <= 5; i++) {
      expenses['row$i'] = {
        'id': 'row$i',
        'name': 'Entry $i',
        'amount_paise': 100,
      };
    }
    await open();
    await tap('Older expenses');
    expect(find.text('Entry 5'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Bus fare');
    await tap('Save changes');
    expect(find.text('Bus fare'), findsOneWidget);
    expect(find.text('Spent  ₹245.25'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Unsaved draft');
    await tap('Remove expense');
    expect(find.text('Remove “Bus fare” (₹1) from this trip?'), findsOneWidget);
    await tap('Cancel');
    expect(removalAttempts, 0);
    expect(expenses.length, 6);
    await tap('Remove expense');
    await tap('Remove');
    expect(find.textContaining('Couldn’t remove'), findsOneWidget);
    await tap('Remove expense');
    await tap('Remove');
    expect(expenses.length, 5);
    expect(find.text('Bus fare'), findsNothing);
    expect(find.text('Recent expenses'), findsOneWidget);
    await open();
    expect(find.text('Spent  ₹244.25'), findsOneWidget);
    expect(find.text('Left  ₹55.75'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
  });
}
