import 'package:crm/stock_numbers.dart';
import 'package:crm/widgets/stock_dialogs.dart';
import 'package:crm/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'stock display uses whole numbers and preserves unchanged precision',
    () {
      expect(formatStockNumber(1200), '1 200');
      expect(formatStockNumber(12.7), '13');
      expect(parseStockField('13', 12.7), 12.7);
      expect(parseStockField('14', 12.7), 14);
      expect(parseStockField('bad', 12.7), isNull);
    },
  );

  testWidgets(
    'stock editor shows whole numbers without rounding stored values',
    (tester) async {
      StockItem? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<StockItem>(
                    context: context,
                    builder: (_) => StockItemDialog(
                      item: StockItem(
                        id: '1',
                        name: 'Мыло',
                        quantity: 2.5,
                        purchasePrice: 125.75,
                      ),
                      isNew: false,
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
      expect(find.text('125.75'), findsNothing);
      expect(find.text('126'), findsOneWidget);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(result?.purchasePrice, 125.75);
      expect(result?.quantity, 2.5);
    },
  );
}
