import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/photo_archive.dart';
import 'package:roamflock/trips.dart';

class _Chat implements TripChatData {
  final messages = <TripData>[
    for (var i = 0; i < 12; i++)
      {
        'id': i + 1,
        'body': 'Message $i: meet at the jetty after breakfast',
        'mine': i.isEven,
        'sender_name': i.isEven ? 'Vivek' : 'Sanket',
        'sent_at': '2026-12-28T12:30:00Z',
      },
  ];
  @override
  Future<List<TripData>> page(String trip, int? before) async => messages
      .where((m) => before == null || (m['id'] as int) < before)
      .take(41)
      .toList();
  @override
  Future<void> send(String trip, String request, String text) async {
    messages.insert(0, {
      'id': 100,
      'body': text,
      'mine': true,
      'sender_name': 'Vivek',
      'sent_at': '2026-12-28T12:30:00Z',
    });
  }
}

class _Photos implements PhotoArchiveData {
  final photos = <TripPhoto>[
    for (var i = 0; i < 6; i++)
      (path: 'goa/$i.jpg', url: 'https://example.test/$i.jpg', mine: true),
  ];
  @override
  Future<PhotoPage> list(String trip, int offset) async =>
      (photos: photos.toList(), hasMore: false);
  @override
  Future<void> upload(String trip, XFile file) async {}
  @override
  Future<void> remove(String path) async {
    photos.removeWhere((p) => p.path == path);
  }
}

void main() {
  for (final size in [const Size(393, 852), const Size(320, 568)]) {
    testWidgets('Trip create form fits $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TripsSection(
                load: () async => const [],
                save: (_) async {},
                update: (_, changes) async => changes,
                tripSectionsBuilder: (_) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create a trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create a trip'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -2400));
      await tester.pumpAndSettle();
      expect(find.text('Save trip'), findsOneWidget);
      await tester.ensureVisible(find.text('Save trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save trip'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 2400));
      await tester.pumpAndSettle();
      expect(find.text('Give your trip a name.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Chat with messages and composer fits $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: TripChatScreen(store: _Chat(), trip: 'goa', name: 'Goa 2027'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Message 0'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'See you at the jetty');
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('See you at the jetty'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Photo archive with upload fits $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final photos = _Photos();
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoArchiveScreen(
            tripName: 'Goa 2027',
            tripId: 'goa',
            store: photos,
            pick: () async => [XFile('beach.jpg')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add photos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 photo added.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
