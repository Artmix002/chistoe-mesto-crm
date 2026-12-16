import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm/models.dart';
import 'package:crm/avito_product_expenses.dart';
import 'package:crm/product_sale_logic.dart';
import 'package:crm/widgets/product_avito_expenses_card.dart';
import 'package:crm/widgets/product_sale_dialog.dart';

ProductSale sale(
  String id,
  double qty, {
  bool refunded = false,
  String sku = '0042',
}) => ProductSale(
  id: id,
  sku: sku,
  name: 'Куртка',
  deliveryId: 'd',
  quantity: qty,
  unitPrice: 3000,
  unitCost: 500,
  date: '2026-11-23',
  refunded: refunded,
  expenses: {'Комиссия': 100},
);
Product product(String id, List<ProductSale> sales) => Product(
  id: id,
  name: 'Куртка',
  sku: '0042',
  avitoItemId: '123456789',
  marketplace: 'avito',
  quantity: 5,
  costPrice: 500,
  myPriceOverride: 3000,
  sales: sales,
);
Map<String, dynamic> state({
  double total = 5000,
  String userId = '42',
  String itemId = '123456789',
}) => {
  'userId': userId,
  'expensesBySku': {
    '0042': {
      'userId': userId,
      'itemId': itemId,
      'total': total,
      'money': 4900,
      'bonus': 100,
      'period': {'from': '2026-02-27', 'to': '2026-11-23'},
      'checkedAt': 1000,
    },
  },
};
void main() {
  test('5000 across three units is charged exactly once across split rows', () {
    final rows = [
      product('p1', [sale('a', 1)]),
      product('p2', [sale('b', 2)]),
    ];
    attachAvitoExpenses(rows, state(), '42');
    final sales = productSales(rows);
    expect(sales.fold(0.0, (v, s) => v + s.expenseTotal), 5000);
    expect(sales.firstWhere((s) => s.id == 'a').expenseTotal, 1666.67);
    expect(sales.firstWhere((s) => s.id == 'b').expenseTotal, 3333.33);
    expect(sales.fold(0.0, (v, s) => v + s.profit!), 2500);
    expect(rows.first.avitoSoldUnits, 3);
    expect(
      rows.first.sales.first.expenseTotal,
      100,
    ); // originals preserved, not added again
  });
  test(
    'new sale and refund recalculate every allocation without accumulating',
    () {
      final p = product('p', [sale('a', 1), sale('b', 1)]);
      final rows = [p];
      attachAvitoExpenses(rows, state(), '42');
      expect(productSales(rows).first.expenseTotal, 2500);
      p.sales = [...p.sales, sale('c', 1)];
      attachAvitoExpenses(rows, state(), '42');
      expect(productSales(rows).fold(0.0, (v, s) => v + s.expenseTotal), 5000);
      p.sales = [sale('a', 1), sale('b', 1), sale('c', 1, refunded: true)];
      attachAvitoExpenses(rows, state(), '42');
      expect(productSales(rows).firstWhere((s) => s.id == 'c').expenseTotal, 0);
      expect(
        productSales(rows).firstWhere((s) => s.id == 'a').expenseTotal,
        2500,
      );
      attachAvitoExpenses(rows, state(total: 6000), '42');
      expect(
        productSales(rows).firstWhere((s) => s.id == 'a').expenseTotal,
        3000,
      );
    },
  );
  test(
    'unknown expenses are not treated as zero profit; real zero is valid',
    () {
      final p = product('p', [sale('a', 1)]);
      attachAvitoExpenses([p], null, '42');
      expect(productSales([p]).single.profit, isNull);
      attachAvitoExpenses([p], state(total: 0), '42');
      expect(productSales([p]).single.profit, 2500);
    },
  );
  test('wrong profile or changed listing cannot reuse a cached expense', () {
    final p = product('p', [sale('a', 1)]);
    attachAvitoExpenses([p], state(), '42');
    expect(p.avitoExpenses, isNotNull);
    attachAvitoExpenses([p], state(userId: '99'), '42');
    expect(p.avitoExpenses, isNull);
    attachAvitoExpenses([p], state(itemId: '987654321'), '42');
    expect(p.avitoExpenses, isNull);
  });
  test('zero sales never divides by zero; cache reattaches after restart', () {
    final p = product('p', []);
    attachAvitoExpenses([p], state(), '42');
    expect(p.avitoUnitExpense, isNull);
    final restored = Product.fromJson(jsonDecode(jsonEncode(p.toJson())));
    expect(restored.avitoExpenses, isNull);
    attachAvitoExpenses([restored], state(), '42');
    expect(restored.avitoExpenses!.total, 5000);
  });
  test('other SKU cannot inherit expenses from a matching title', () {
    final p = product('p', [sale('a', 1, sku: '0043')])..sku = '0043';
    attachAvitoExpenses([p], state(), '42');
    expect(p.avitoExpenses, isNull);
    expect(productSales([p]).single.profit, isNull);
  });
  testWidgets('product card shows total, sold units and available period', (
    tester,
  ) async {
    final p = product('p', [sale('a', 3)]);
    attachAvitoExpenses([p], state(), '42');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProductAvitoExpensesCard(product: p)),
      ),
    );
    expect(find.text('Всего: 5000.00 ₽'), findsOneWidget);
    expect(find.text('Продано: 3 шт.'), findsOneWidget);
    expect(find.textContaining('1666.67'), findsOneWidget);
    expect(find.textContaining('2026-02-27'), findsOneWidget);
  });
  testWidgets('sale uses automatic expenses without manual expense fields', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final p = product('p', [sale('a', 2)]);
    attachAvitoExpenses([p], state(), '42');
    ProductSale? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showProductSaleDialog(context, p, products: [p]);
              },
              child: const Text('Продать'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Продать'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('automatic-avito-expenses')), findsOneWidget);
    expect(find.text('Статья расхода'), findsNothing);
    expect(find.text('Добавить расход'), findsNothing);
    await tester.tap(find.text('Оформить продажу'));
    await tester.pumpAndSettle();
    expect(saved, isNotNull);
    expect(saved!.expenses, isEmpty);
  });
}
