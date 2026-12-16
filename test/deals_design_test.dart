import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/widgets/deals_design.dart';
import '../lib/widgets/deals_kanban_board.dart';

void main() {
  testWidgets('Фильтр выбирает значение и закрывается', (tester) async {
    String value = 'Все';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DealsFilter<String>(
              label: 'Статус',
              value: value,
              items: const [
                DropdownMenuItem(value: 'Все', child: Text('Все')),
                DropdownMenuItem(value: 'В работе', child: Text('В работе')),
              ],
              onChanged: (next) => setState(() => value = next!),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В работе'));
    await tester.pumpAndSettle();
    expect(value, 'В работе');
    expect(find.text('В работе'), findsOneWidget);
  });

  testWidgets('Воронка показывает карточки и открывает сделку', (tester) async {
    final row = List<String>.filled(22, '')
      ..[0] = '16.12.2026'
      ..[1] = 'Автомобиль'
      ..[3] = 'Услуга'
      ..[5] = '1200'
      ..[16] = 'Новый лид'
      ..[17] = 'Клиент';
    List<String>? opened;
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DealsKanbanBoard(
            rows: [row],
            canEdit: true,
            showToolbar: false,
            onShowTable: () {},
            onAddDeal: () {},
            onOpenDeal: (value) => opened = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Новый лид'), findsOneWidget);
    expect(find.text('Клиент'), findsOneWidget);
    await tester.tap(find.text('Клиент'));
    expect(opened, same(row));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Переключатель меняет представление', (tester) async {
    bool kanban = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DealsViewSwitch(
              kanban: kanban,
              onChanged: (value) => setState(() => kanban = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Воронка'));
    await tester.pumpAndSettle();
    expect(kanban, isTrue);
  });
}
