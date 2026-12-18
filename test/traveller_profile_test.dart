import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/traveller_profile.dart';

class _Profile implements TravellerProfileData {
  bool mine = true;
  String bio = '', city = '', interests = '';
  int photoCount = 0;
  @override
  Future<TravellerProfile?> load(String? person, String? trip) async => {
    'id': 'one',
    'name': 'Vivek',
    'editable': mine,
    'bio': bio,
    'city': city,
    'interests': interests,
    'attended': 4,
    'missed': 1,
    'photo': null,
  };
  @override
  Future<void> save(String b, String c, String i) async {
    bio = b;
    city = c;
    interests = i;
  }

  @override
  Future<void> photo(XFile file) async {
    photoCount++;
  }
}

void main() {
  testWidgets(
    'Saves profile text and retains the draft when updating a photo',
    (tester) async {
      final profile = _Profile();
      await tester.pumpWidget(
        MaterialApp(
          home: TravellerProfileScreen(
            store: profile,
            pick: () async => XFile('avatar.jpg'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('80% attendance · 4 attended · 1 missed'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Home city'),
        'Varanasi',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'About me'),
        'Love diving',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Travel interests'),
        'Scuba',
      );
      await tester.ensureVisible(find.text('Change profile photo'));
      await tester.tap(find.text('Change profile photo'));
      await tester.pumpAndSettle();
      expect(profile.photoCount, 1);
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Home city'),
            )
            .controller!
            .text,
        'Varanasi',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(profile.city, 'Varanasi');
      expect(profile.bio, 'Love diving');
      expect(profile.interests, 'Scuba');
      expect(find.text('Profile saved.'), findsOneWidget);
    },
  );
  testWidgets('A group member views a profile without editing controls', (
    tester,
  ) async {
    final profile = _Profile()
      ..mine = false
      ..bio = 'Love diving'
      ..city = 'Varanasi'
      ..interests = 'Scuba';
    await tester.pumpWidget(
      MaterialApp(
        home: TravellerProfileScreen(
          store: profile,
          person: 'one',
          trip: 'goa',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('From Varanasi'), findsOneWidget);
    expect(find.text('Love diving'), findsOneWidget);
    expect(find.text('Save profile'), findsNothing);
    expect(find.text('Change profile photo'), findsNothing);
  });
}
