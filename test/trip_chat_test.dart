import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/trips.dart';

class _Chat implements TripChatData {
  final messages = <TripData>[];
  final requests = <String>[];
  bool fail = true;
  void add(String text, bool mine) => messages.insert(0, {
    'id': messages.length + 1,
    'body': text,
    'mine': mine,
    'sender_name': mine ? 'Mira' : 'Vivek',
    'sent_at': '2026-12-14T12:30:00Z',
  });
  @override
  Future<List<TripData>> page(String trip, int? before) async => messages
      .where((m) => before == null || (m['id'] as int) < before)
      .take(41)
      .toList();
  @override
  Future<void> send(String trip, String request, String text) async {
    if (!requests.contains(request)) add(text, true);
    requests.add(request);
    if (fail) {
      fail = false;
      throw StateError('Receipt lost');
    }
  }
}

void main() {
  testWidgets('Sends once across a retry and shows a reply on refresh', (
    tester,
  ) async {
    final chat = _Chat();
    await tester.pumpWidget(
      MaterialApp(
        home: TripChatScreen(store: chat, trip: 'trip', name: 'Goa'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Send'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), 'Meet at eight');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tap Send to retry'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(chat.requests.length, 2);
    expect(chat.requests.toSet().length, 1);
    expect(find.text('Meet at eight'), findsOneWidget);
    expect(find.textContaining('Mira (you)'), findsOneWidget);
    chat.add('See you there', false);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('See you there'), findsOneWidget);
    expect(find.textContaining('Vivek ·'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
