import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/reporting.dart';

class _Reports implements ReportingData {
  final requests = <String>[];
  bool fail = true, resolved = false;
  @override
  Future<bool> canReview() async => true;
  @override
  Future<void> submit(
    String request,
    ReportSubject subject,
    String category,
    String details,
  ) async {
    requests.add(request);
    if (fail) {
      fail = false;
      throw StateError('Receipt lost');
    }
  }

  @override
  Future<String?> photo(String path, {bool profile = false}) async => null;
  @override
  Future<void> review(String id, String status, String note) async {
    resolved = true;
  }

  @override
  Future<List<CommunityReport>> page(String status, int offset) async =>
      resolved
      ? []
      : [
          {
            'id': 'one',
            'created_at': '2026-12-17',
            'kind': 'message',
            'category': 'harassment',
            'details': 'Unwanted messages',
            'snapshot': {'trip_name': 'Goa', 'body': 'Test message'},
            'reporter_name': 'Mira',
            'reporter_id': 'reporter',
            'subject_user': 'sender',
            'status': 'open',
            'review_note': '',
          },
        ];
}

void main() {
  testWidgets(
    'A failed submission can be retried with the same report identity',
    (tester) async {
      final store = _Reports();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openReport(context, store, (
                  kind: 'message',
                  trip: 'goa',
                  target: 'one',
                )),
                child: const Text('Report message'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Report message'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit report'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t submit'), findsOneWidget);
      await tester.tap(find.text('Submit report'));
      await tester.pumpAndSettle();
      expect(store.requests.length, 2);
      expect(store.requests.toSet().length, 1);
      expect(find.textContaining('Report submitted.'), findsOneWidget);
    },
  );
  testWidgets(
    'The reviewer sees context and resolves a report after confirmation',
    (tester) async {
      final store = _Reports();
      await tester.pumpWidget(
        MaterialApp(home: ReportInboxScreen(store: store)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Message: Test message'), findsOneWidget);
      await tester.tap(find.text('Mark resolved'));
      await tester.pumpAndSettle();
      expect(store.resolved, false);
      await tester.tap(find.text('Save review'));
      await tester.pumpAndSettle();
      expect(store.resolved, true);
      expect(find.text('No reports in this list.'), findsOneWidget);
    },
  );
}
