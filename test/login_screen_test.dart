import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/auth_service.dart';
import '../lib/widgets/login_screen.dart';

void main() {
  testWidgets('all three profiles are visible on desktop', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          users: [
            CrmUser(id: 'd', name: 'Дмитрий', role: 'Мастер', active: true),
            CrmUser(id: 'a', name: 'Артём', role: 'Владелец', active: true),
            CrmUser(id: 'e', name: 'Егор', role: 'Мастер', active: true),
          ],
          loading: false,
          error: null,
          onLogin: (_, _) async {},
          onRetry: () {},
          onConfigureServer: () {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    for (final name in ['Дмитрий', 'Артём', 'Егор']) {
      expect(find.text(name).hitTestable(), findsOneWidget);
    }
    expect(find.text('Мастер'), findsNothing);
    expect(find.text('Владелец'), findsNothing);
  });

  testWidgets(
    'PIN accepts keyboard digits and backspace for selected profile',
    (tester) async {
      String? userId;
      String? pin;
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            users: [
              CrmUser(id: 'a', name: 'Артём', role: 'Владелец', active: true),
              CrmUser(
                id: 'd',
                name: 'Дмитрий',
                role: 'Сотрудник',
                active: true,
              ),
            ],
            loading: false,
            error: null,
            onLogin: (id, value) async {
              userId = id;
              pin = value;
            },
            onRetry: () {},
            onConfigureServer: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Дмитрий'));
      await tester.pump();
      Future<void> digit(LogicalKeyboardKey key, String character) async {
        await tester.sendKeyDownEvent(key, character: character);
        await tester.sendKeyUpEvent(key);
        await tester.pump();
      }

      await digit(LogicalKeyboardKey.digit2, '2');
      await digit(LogicalKeyboardKey.digit3, '3');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await digit(LogicalKeyboardKey.numpad2, '2');
      await digit(LogicalKeyboardKey.digit2, '2');
      await digit(LogicalKeyboardKey.digit2, '2');
      expect(userId, 'd');
      expect(pin, '2222');
    },
  );
}
