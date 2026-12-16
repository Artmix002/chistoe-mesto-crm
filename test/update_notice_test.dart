import 'package:crm/widgets/update_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('update notice opens updater and disables during download', (
    tester,
  ) async {
    var pressed = false;
    Widget notice(bool busy) => MaterialApp(
      home: Scaffold(
        body: UpdateNotice(
          version: '1.0.80',
          busy: busy,
          onUpdate: () => pressed = true,
        ),
      ),
    );
    await tester.pumpWidget(notice(false));
    expect(find.text('Доступна версия 1.0.80'), findsOneWidget);
    await tester.tap(find.text('Обновить'));
    expect(pressed, isTrue);
    await tester.pumpWidget(notice(true));
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
  });
}
