import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/widgets/glass_popup.dart';

void main() {
  testWidgets('Поле выбирает статус в стеклянном меню', (tester) async {
    String value = 'Записан';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => GlassSelectField<String>(
              label: 'Статус сделки',
              value: value,
              options: const [
                GlassPopupOption('Записан', 'Записан'),
                GlassPopupOption('В работе', 'В работе'),
              ],
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Записан'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В работе'));
    await tester.pumpAndSettle();
    expect(value, 'В работе');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Меню действий отключает недоступные пункты', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassPopupButton<String>(
            tooltip: 'Действия',
            options: const [
              GlassPopupOption('disabled', 'Недоступно', enabled: false),
              GlassPopupOption('export', 'Экспорт', dividerBefore: true),
            ],
            onSelected: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Недоступно'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    await tester.tap(find.text('Экспорт'));
    await tester.pumpAndSettle();
    expect(selected, 'export');
  });
}
