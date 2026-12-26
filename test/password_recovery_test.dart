import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/password_recovery.dart';

class _Recovery implements PasswordRecoveryData {
  final events = StreamController<PasswordRecoveryEvent>.broadcast();
  bool session = false, expired = false, failRequest = false;
  final emails = <String>[], passwords = <String>[];
  @override
  bool get hasSession => session;
  @override
  Stream<PasswordRecoveryEvent> get changes => events.stream;
  @override
  Future<void> request(String email) async {
    if (failRequest) {
      failRequest = false;
      throw StateError('Offline');
    }
    emails.add(email);
  }

  @override
  Future<void> exchange(Uri link) async {
    if (expired) throw StateError('Expired');
    session = true;
    events.add(PasswordRecoveryEvent.recovered);
  }

  @override
  Future<void> update(String password) async {
    passwords.add(password);
  }
}

void main() {
  test('Both Supabase reset callback types are recognized', () {
    expect(isPasswordRecoveryType('recovery'), true);
    expect(isPasswordRecoveryType('passwordRecovery'), true);
    expect(isPasswordRecoveryType('signedIn'), false);
    expect(isPasswordRecoveryType(null), false);
  });

  test('The reset redirect returns to the app without carrying old callback tokens', () {
    expect(
      passwordResetRedirect(Uri.parse('http://localhost:3000/?code=old#token')),
      'http://localhost:3000/?reset_password=1',
    );
    expect(
      isPasswordResetLink(Uri.parse('http://localhost:3000/?reset_password=1')),
      true,
    );
    expect(
      isPasswordResetLink(Uri.parse('http://localhost:3000/?reset_password=2')),
      true,
    );
    expect(
      isPasswordResetLink(
        Uri.parse('https://app.example/?reset_password=2&cmdyzozyl=CODE'),
      ),
      true,
    );
    expect(
      passwordResetRedirect(
        Uri.parse('https://app.example/?sharecode=ABC&code=old'),
      ),
      'https://app.example/?reset_password=1&sharecode=ABC',
    );
    expect(
      appAuthRedirect(Uri.parse('https://app.example/?sharecode=ABC&trip=t1')),
      'https://app.example/?sharecode=ABC',
    );
  });
  testWidgets(
    'Requesting a reset validates email and allows a failed request to retry',
    (tester) async {
      final store = _Recovery()..failRequest = true;
      addTearDown(store.events.close);
      await tester.pumpWidget(
        MaterialApp(home: PasswordResetRequestScreen(store: store)),
      );
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), ' vivek@example.com ');
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t connect.'), findsOneWidget);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(store.emails, ['vivek@example.com']);
      expect(find.text('Check your inbox'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'A reset callback opens the new-password form and validates confirmation',
    (tester) async {
      final store = _Recovery();
      addTearDown(store.events.close);
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordRecoveryHost(
            store: store,
            link: Uri.parse(
              'http://localhost:3000/?reset_password=1&code=example',
            ),
            child: const Text('Dashboard'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose a new password'), findsOneWidget);
      expect(find.text('Dashboard'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'New password'),
        'a-long-password',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm new password'),
        'different',
      );
      await tester.tap(find.text('Save new password'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords must match.'), findsOneWidget);
      expect(store.passwords, isEmpty);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm new password'),
        'a-long-password',
      );
      await tester.tap(find.text('Save new password'));
      await tester.pumpAndSettle();
      expect(store.passwords, ['a-long-password']);
      expect(find.text('Password updated'), findsOneWidget);
      await tester.tap(find.text('Continue to RoamFlock'));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'An expired link with an existing session offers a new reset link',
    (tester) async {
      final store = _Recovery()
        ..expired = true
        ..session = true;
      addTearDown(store.events.close);
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordRecoveryHost(
            store: store,
            link: Uri.parse(
              'http://localhost:3000/?reset_password=1&code=expired',
            ),
            child: const Text('Dashboard'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Save new password'), findsNothing);
      expect(find.text('Request a new link'), findsOneWidget);
      expect(store.passwords, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
