import 'package:crm/avito_import_links.dart';
import 'package:crm/avito_product_expenses.dart';
import 'package:crm/models.dart';
import 'package:crm/product_sale_logic.dart';
import 'package:crm/widgets/product_sale_dialog.dart';
import 'package:crm/widgets/product_sync_badge.dart';
import 'package:crm/widgets/product_workflow_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('batch imports deduplicate listing IDs and reject foreign hosts', () {
    final batch = prepareAvitoImports(
      '''
https://www.avito.ru/ryazan/item_123456789?foo=1
https://m.avito.ru/ryazan/item_123456789?foo=2
https://www.avito.ru/ryazan/item_222222222
https://evilavito.ru/item_333333333
https://avito.ru.evil.test/item_444444444
https://www.avito.ru/ryazan/item_555555555
''',
      ['222222222'],
    );
    expect(batch.urls, hasLength(2));
    expect(batch.repeated, 1);
    expect(batch.existing, 1);
    expect(batch.invalid, 2);
    expect(
      avitoListingId('https://www.avito.ru/item_123456789/?a=42'),
      '123456789',
    );
  });

  test('stock reports are profile-specific and not written into products', () {
    final p = Product(
      id: 'p',
      name: 'Куртка',
      sku: '0042',
      avitoItemId: '123456789',
    );
    final data = <String, dynamic>{
      'userId': '42',
      'stockRows': [
        {
          'sku': '0042',
          'itemId': '123456789',
          'quantity': 5,
          'avitoQuantity': 4,
          'status': 'different',
        },
      ],
    };
    attachAvitoExpenses([p], data, '42');
    expect(p.avitoStockSnapshot!['avitoQuantity'], 4);
    expect(Product.fromJson(p.toJson()).avitoStockSnapshot, isNull);
    attachAvitoExpenses([p], data, '43');
    expect(p.avitoStockSnapshot, isNull);
    p.avitoItemId = '987654321';
    attachAvitoExpenses([p], data, '42');
    expect(p.avitoStockSnapshot, isNull);
  });

  testWidgets('sale previews remaining stock and applies discounted price', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final p = Product(
      id: 'p',
      name: 'Куртка',
      sku: '0042',
      quantity: 5,
      costPrice: 500,
      myPriceOverride: 2000,
      saleBasePrice: 2000,
      salePercent: 25,
    );
    ProductSale? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showProductSaleDialog(context, p, products: [p]);
              },
              child: const Text('Продать'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Продать'));
    await tester.pumpAndSettle();
    expect(find.textContaining('После продажи: 4.0 шт.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Количество'),
      '2',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('После продажи: 3.0 шт.'), findsOneWidget);
    expect(find.text('Выручка: 3000.00 ₽'), findsOneWidget);
    expect(find.text('Закупка: 1000.00 ₽'), findsOneWidget);
    await tester.tap(find.text('Оформить продажу'));
    await tester.pumpAndSettle();
    expect(result!.quantity, 2);
    expect(result!.unitPrice, 1500);
    final rows = [p];
    moveProductUnits(rows, p, 'sold', result!.quantity, sale: result);
    expect(p.quantity, 3);
    expect(rows.where((p) => p.status == 'sold').single.quantity, 2);
  });

  testWidgets('SKU overview includes split rows and exposes sale history', (
    tester,
  ) async {
    final rows = [
      Product(id: 'a', name: 'Куртка', sku: '42', quantity: 4),
      Product(
        id: 'b',
        name: 'Куртка',
        sku: '42',
        quantity: 1,
        status: 'shipped',
      ),
      Product(id: 'c', name: 'Куртка', sku: 'other', quantity: 99),
      Product(
        id: 'd',
        name: 'Куртка',
        sku: '42',
        quantity: 1,
        status: 'sold',
        sold: true,
        sales: [
          ProductSale(
            id: 'sale',
            deliveryId: '',
            sku: '42',
            name: 'Куртка',
            quantity: 1,
            unitPrice: 2000,
            unitCost: 500,
            date: '2026-11-23',
          ),
        ],
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProductWorkflowSummary(product: rows.first, products: rows),
          ),
        ),
      ),
    );
    expect(find.text('В наличии: 4 шт.'), findsOneWidget);
    expect(find.text('Отправлен: 1 шт.'), findsOneWidget);
    expect(find.text('Продан: 1 шт.'), findsOneWidget);
    expect(find.text('Прибыль: 1500.00 ₽'), findsOneWidget);
    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    expect(find.text('Продажа · 1 шт.'), findsOneWidget);
    expect(find.textContaining('2000.00 ₽ / шт.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stock badge flags locally changed stock and disabled writes', (
    tester,
  ) async {
    final p = Product(id: 'a', name: 'Куртка', sku: '42', quantity: 4)
      ..avitoStockSnapshot = {
        'quantity': 5,
        'avitoQuantity': 5,
        'status': 'matches',
        'checkedAt': DateTime.now().millisecondsSinceEpoch / 1000,
        'writesEnabled': false,
      };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductSyncBadge(product: p, products: [p], expanded: true),
        ),
      ),
    );
    expect(find.text('Авито · Нужна новая сверка'), findsOneWidget);
    expect(
      find.textContaining('CRM не записывает остаток на Авито'),
      findsOneWidget,
    );
  });
}
