import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/photo_archive.dart';

class _Photos implements PhotoArchiveData {
  final uploaded = <String>[];
  final reads = <String>[];
  final photos = <TripPhoto>[];
  final removed = <String>[];
  @override
  Future<void> remove(String path) async {
    removed.add(path);
    photos.removeWhere((p) => p.path == path);
  }

  @override
  Future<PhotoPage> list(String trip, int offset) async {
    reads.add(trip);
    return (photos: photos.toList(), hasMore: false);
  }

  @override
  Future<void> upload(String trip, XFile file) async {
    if (file.name == 'big.jpg') {
      throw const FormatException('Photo exceeds 8 MB.');
    }
    uploaded.add('$trip/${file.name}');
  }
}

void main() {
  test('Recognizes supported photo signatures and rejects other files', () {
    expect(photoFormat(Uint8List.fromList([255, 216, 255, 224])), 'jpeg');
    expect(
      photoFormat(Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10])),
      'png',
    );
    expect(photoFormat(Uint8List.fromList('RIFF1234WEBP'.codeUnits)), 'webp');
    expect(
      () => photoFormat(Uint8List.fromList('text file'.codeUnits)),
      throwsFormatException,
    );
  });
  testWidgets(
    'Uploads into the selected trip, reports a failed file and reloads the album',
    (tester) async {
      final photos = _Photos();
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoArchiveScreen(
            tripName: "Goa '26",
            tripId: 'goa',
            store: photos,
            pick: () async => [
              for (final name in ['big.jpg', 'beach.jpg']) XFile(name),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Goa '26"), findsOneWidget);
      await tester.tap(find.text('Add photos'));
      await tester.pumpAndSettle();
      expect(photos.uploaded, ['goa/beach.jpg']);
      expect(photos.reads, ['goa', 'goa']);
      expect(find.textContaining('1 photo added.'), findsOneWidget);
      expect(find.textContaining('big.jpg'), findsOneWidget);
    },
  );
  testWidgets(
    'Only the uploader sees removal, and confirming refreshes the album',
    (tester) async {
      final store = _Photos();
      store.photos.addAll([
        (path: 'goa/1.jpg', url: 'https://example.test/1.jpg', mine: false),
        (path: 'goa/2.jpg', url: 'https://example.test/2.jpg', mine: true),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoArchiveScreen(
            tripName: 'Goa',
            tripId: 'goa',
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(
        find
            .descendant(
              of: find.byType(GridView),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(find.text('Remove photo'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(
        find
            .descendant(
              of: find.byType(GridView),
              matching: find.byType(InkWell),
            )
            .last,
      );
      await tap(find.text('Remove photo'));
      await tap(find.text('Keep photo'));
      expect(store.removed, isEmpty);
      await tap(find.text('Remove photo'));
      await tap(find.text('Remove'));
      expect(store.removed, ['goa/2.jpg']);
      expect(store.photos.single.path, 'goa/1.jpg');
      expect(find.text('Photo removed.'), findsOneWidget);
    },
  );
}
