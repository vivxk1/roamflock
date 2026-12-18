import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roamflock/main.dart';

void main() {
  for (final size in [
    const Size(393, 852),
    const Size(320, 568),
    const Size(1100, 700),
  ]) {
    testWidgets('Welcome, navigation and validation at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MyApp());
      expect(find.text('RoamFlock'), findsOneWidget);
      for (final entry in {
        'Get started': 'Create account',
        'I already have an account': 'Log in',
      }.entries) {
        final button = find.text(entry.key);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        if (find.text(entry.value).evaluate().isEmpty) {
          await tester.drag(find.byType(ListView), const Offset(0, -260));
          await tester.pumpAndSettle();
        }
        expect(find.text(entry.value), findsOneWidget);
        await tester.ensureVisible(find.text(entry.value));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.value));
        await tester.pumpAndSettle();
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        if (entry.value == 'Create account') {
          expect(find.text('Enter your name.'), findsOneWidget);
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
