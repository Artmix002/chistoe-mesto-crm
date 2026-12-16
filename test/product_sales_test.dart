import 'dart:convert';
import 'package:crm/models.dart';
import 'package:crm/product_sale_logic.dart';
import 'package:crm/widgets/product_sale_dialog.dart';
import 'package:crm/widgets/product_editor_screen.dart';
import 'package:crm/widgets/product_import_review.dart';
import 'package:crm/widgets/product_sales_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ProductSale sale({double quantity = 2, double? cost = 900}) => ProductSale(
  id: 'sale-1',
  sku: '0042',
  name: 'Куртка',
  deliveryId: 'd1',
  quantity: quantity,
  unitPrice: 2000,
  unitCost: cost,
  date: '2026-11-22T12:00:00',
  expenses: {'Комиссия': 140, 'Упаковка': 40},
  channel: 'Авито',
);

void main() {
  testWidgets(
    'batch review blocks duplicate SKU and saves corrected drafts together',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final drafts = [
        Product(id: '1', name: 'Один', sku: '0042', quantity: 1),
        Product(id: '2', name: 'Два', sku: '0042', quantity: 1),
      ];
      List<Product>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: ProductImportReview(
            items: drafts,
            existing: const [],
            deliveries: const [],
            mediaBaseUrl: '',
            onEdit: (_) async {},
            onSave: (items) async {
              saved = items;
            },
          ),
        ),
      );
      await tester.tap(find.text('Сохранить выбранные (2)'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.text('Уже существует'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Артикул').last,
        '0043',
      );
      await tester.tap(find.text('Сохранить выбранные (2)'));
      await tester.pumpAndSettle();
      expect(saved!.map((p) => p.sku), ['0042', '0043']);
    },
  );

  testWidgets('sales view shows return losses separately from revenue', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    final returned = ProductSale.fromJson({
      ...sale().toJson(),
      'date': DateTime(now.year, now.month, 1, 12).toIso8601String(),
      'refunded': true,
    });
    final previous = ProductSale.fromJson({
      ...sale().toJson(),
      'id': 'old',
      'name': 'Продажа прошлого месяца',
      'date': DateTime(now.year, now.month, 0, 12).toIso8601String(),
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProductSalesView(
              products: [
                Product(id: 'p', name: 'Куртка', sales: [returned, previous]),
              ],
              deliveryId: '',
              query: '',
            ),
          ),
        ),
      ),
    );
    expect(find.text('Выручка: 0.00 ₽'), findsOneWidget);
    expect(find.text('Прибыль: -180.00 ₽'), findsOneWidget);
    expect(find.text('Возврат'), findsOneWidget);
    expect(find.textContaining(previous.name), findsNothing);
    await tester.tap(find.text('За всё время'));
    await tester.pumpAndSettle();
    expect(find.textContaining(previous.name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
    'sale expenses apply once per operation, split stock and survive sync JSON',
    () {
      final p = Product(
        id: 'p',
        name: 'Куртка',
        sku: '0042',
        quantity: 5,
        costPrice: 900,
      );
      final products = [p];
      final sold = moveProductUnits(products, p, 'sold', 2, sale: sale());
      expect(p.quantity, 3);
      expect(p.status, 'in_stock');
      expect(sold.quantity, 2);
      expect(sold.sold, true);
      expect(sold.sales.single.profit, 2020); // 4000 - 1800 - 180
      final restored = products
          .map((p) => Product.fromJson(jsonDecode(jsonEncode(p.toJson()))))
          .toList();
      expect(productSales(restored).single.expenseTotal, 180);
      expect(productSales(restored).single.channel, 'Авито');
      expect(productSales(restored).single.unitCost, 900);
    },
  );

  test('return cancels revenue and preserves actual expenses and history', () {
    final p = Product(
      id: 'p',
      name: 'Куртка',
      quantity: 2,
      status: 'sold',
      sold: true,
      sales: [sale()],
    );
    final products = [p];
    moveProductUnits(products, p, 'returned', 2);
    moveProductUnits(products, p, 'in_stock', 2);
    final history = productSales(products);
    expect(history.single.refunded, true);
    expect(history.single.revenue, 0);
    expect(history.single.profit, -180);
    final resold = moveProductUnits(
      products,
      p,
      'sold',
      1,
      sale: ProductSale.fromJson({
        ...sale(quantity: 1).toJson(),
        'id': 'sale-2',
      }),
    );
    expect(p.quantity, 1);
    expect(resold.sales.length, 1);
    expect(productSales(products).length, 2);
  });

  test(
    'unknown cost is not zero; old sales remain visible without duplication',
    () {
      expect(sale(cost: null).profit, isNull);
      final p = Product(
        id: 'old',
        name: 'Товар',
        sold: true,
        salePrice: 1000,
        quantity: 1,
      );
      expect(productSales([p]).single.profit, isNull);
      p.sales = [legacyProductSale(p)];
      expect(productSales([p]).length, 1);
      expect(Product.fromJson({'id': 'legacy'}).sales, isEmpty);
    },
  );

  test('invalid quantities cannot change inventory', () {
    final p = Product(id: 'p', name: 'Товар', quantity: 5);
    final products = [p];
    for (final qty in [0.0, -1.0, 6.0, double.nan]) {
      expect(
        () => moveProductUnits(products, p, 'sold', qty),
        throwsArgumentError,
      );
    }
    expect(p.quantity, 5);
    expect(products.length, 1);
  });

  testWidgets('sale dialog validates stock and previews profit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ProductSale? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async {
                result = await showProductSaleDialog(
                  c,
                  Product(
                    id: 'p',
                    name: 'Куртка',
                    quantity: 5,
                    costPrice: 900,
                    myPriceOverride: 2000,
                  ),
                );
              },
              child: const Text('Продать'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Продать'));
    await tester.pumpAndSettle();
    expect(find.text('Прибыль: 1100.00 ₽'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Количество'),
      '6',
    );
    await tester.tap(find.text('Оформить продажу'));
    await tester.pumpAndSettle();
    expect(find.text('Проверьте остаток'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Количество'),
      '2',
    );
    await tester.tap(find.text('Оформить продажу'));
    await tester.pumpAndSettle();
    expect(result!.quantity, 2);
    expect(result!.profit, 2200);
  });

  testWidgets(
    'inventory can be saved without Avito fields and unknown cost stays null',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1500, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Product? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: ProductEditorScreen(
            product: Product(id: 'p', name: 'Куртка', sku: '0042', quantity: 1),
            isNew: true,
            catalog: null,
            catalogLoaded: false,
            deliveries: const [],
            mediaBaseUrl: '',
            onSave: (p) async => saved = p,
            isSkuTaken: (_) => false,
            onDelete: null,
          ),
        ),
      );
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.costPrice, isNull);
      expect(find.text('Товар не готов к публикации'), findsNothing);
    },
  );
}
