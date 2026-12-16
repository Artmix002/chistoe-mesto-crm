import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/widgets/pin_change_dialog.dart';

void main() {
  testWidgets('personal PIN requires confirmation and saves once', (
    tester,
  ) async {
    String? current;
    String? next;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => PinChangeDialog(
                  onSave: (old, value) async {
                    current = old;
                    next = value;
                  },
                ),
              ),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '1111');
    await tester.enterText(fields.at(1), '4567');
    await tester.enterText(fields.at(2), '4568');
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(current, isNull);
    await tester.enterText(fields.at(2), '4567');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(current, '1111');
    expect(next, '4567');
    expect(find.text('Изменить PIN'), findsNothing);
  });
}
