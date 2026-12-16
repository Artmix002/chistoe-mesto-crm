import 'package:crm/models.dart';
import 'package:crm/widgets/stock_dialogs.dart';
import 'package:crm/widgets/stock_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('warehouse filters low stock and delegates actions', (
    tester,
  ) async {
    StockItem? moved;
    final items = [
      StockItem(id: '1', name: 'Шампунь', quantity: 1, minQuantity: 2),
      StockItem(id: '2', name: 'Салфетки', quantity: 10, minQuantity: 2),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StockPage(
              items: items,
              movementCount: (_) => 1,
              query: '',
              page: 0,
              pageSize: 20,
              canEdit: true,
              onAdd: () {},
              onSearchChanged: (_) {},
              onPageChanged: (_) {},
              onEdit: (_) {},
              onMovement: (item) => moved = item,
              onShowMovements: (_) {},
              onDelete: (_) async {},
              lowStockCount: 1,
              movements: [
                StockMovement(
                  id: 'm',
                  itemId: '1',
                  type: 'Приход',
                  quantity: 1,
                  date: DateTime.now().toIso8601String(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Движение остатков'), findsOneWidget);
    expect(find.text('Салфетки'), findsOneWidget);
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();
    expect(find.text('Салфетки'), findsNothing);
    await tester.ensureVisible(find.byTooltip('Движение'));
    await tester.tap(find.byTooltip('Движение'));
    expect(moved?.id, '1');
  });

  testWidgets('movement validates available stock and returns input', (
    tester,
  ) async {
    StockMovementInput? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<StockMovementInput>(
                  context: context,
                  builder: (_) => StockMovementDialog(
                    item: StockItem(id: '1', name: 'Шампунь', quantity: 2),
                  ),
                );
              },
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Расход'));
    await tester.enterText(find.byType(TextFormField).first, '3');
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(find.text('Недостаточно остатка'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(result?.type, 'Расход');
    expect(result?.quantity, 2);
  });

  testWidgets('new item requires a name and returns a separate item', (
    tester,
  ) async {
    final original = StockItem(id: '1', name: '');
    StockItem? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<StockItem>(
                  context: context,
                  builder: (_) => StockItemDialog(item: original, isNew: true),
                );
              },
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Заполните поле'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Мыло');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(result?.name, 'Мыло');
    expect(original.name, isEmpty);
  });
}
