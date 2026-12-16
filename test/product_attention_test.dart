import 'dart:convert';
import 'package:crm/models.dart';
import 'package:crm/product_sale_logic.dart';
import 'package:crm/product_operations.dart';
import 'package:crm/product_issues.dart';
import 'package:crm/product_cost_allocation.dart';
import 'package:crm/widgets/products_page.dart';
import 'package:crm/widgets/product_cost_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Product stock(
  String id, {
  double quantity = 5,
  String sku = '42',
  String status = 'in_stock',
}) => Product(
  id: id,
  name: 'Товар $id',
  sku: sku,
  quantity: quantity,
  status: status,
  costPrice: 100,
  myPriceOverride: 1000,
  deliveryId: 'd',
);
ProductSale sale(String id) => ProductSale(
  id: id,
  sku: '42',
  name: 'Товар',
  deliveryId: 'd',
  quantity: 1,
  unitPrice: 1000,
  unitCost: 100,
  date: '2026-11-23',
);
void main() {
  test(
    'undo a partial sale survives serialization and restores exact units',
    () {
      final rows = [stock('a')];
      final before = captureProductState(rows);
      moveProductUnits(rows, rows.first, 'sold', 1, sale: sale('s'));
      recordProductOperation(rows, before, 'Продажа');
      expect(rows.fold(0.0, (v, p) => v + p.quantity), 5);
      final restored = [
        for (final p in rows)
          Product.fromJson(jsonDecode(jsonEncode(p.toJson()))),
      ];
      final op = productOperations(restored).single;
      expect(productUndoBlock(restored, op), isNull);
      undoProductOperation(restored, op);
      expect(restored.single.quantity, 5);
      expect(restored.single.status, 'in_stock');
      expect(productSales(restored), isEmpty);
      expect(
        productUndoBlock(restored, productOperations(restored).single),
        isNotNull,
      );
    },
  );
  test(
    'later movement blocks older undo; reversing in order preserves journal',
    () {
      final rows = [stock('a')];
      var before = captureProductState(rows);
      moveProductUnits(rows, rows.first, 'sold', 1, sale: sale('s'));
      recordProductOperation(rows, before, 'Продажа');
      final first = productOperations(rows).single;
      before = captureProductState(rows);
      moveProductUnits(rows, rows.first, 'shipped', 1);
      recordProductOperation(rows, before, 'Отправление');
      expect(productUndoBlock(rows, first), isNotNull);
      final second = productOperations(rows).first;
      undoProductOperation(rows, second);
      expect(productUndoBlock(rows, first), isNull);
      undoProductOperation(rows, first);
      expect(rows.single.quantity, 5);
      expect(productOperations(rows), hasLength(2));
      expect(
        productOperations(rows).every((e) => e['undoneAt'] != null),
        isTrue,
      );
    },
  );
  test(
    'undo never overwrites an edit and ignores refreshed view statistics',
    () {
      final rows = [stock('a')];
      final before = captureProductState(rows);
      rows.first.status = 'shipped';
      recordProductOperation(rows, before, 'Отправление');
      final op = productOperations(rows).single;
      rows.first.name = 'Изменён';
      expect(() => undoProductOperation(rows, op), throwsStateError);
      expect(rows.first.name, 'Изменён');
      rows.first.name = 'Товар a';
      rows.first.avitoViews = 123;
      undoProductOperation(rows, op);
      expect(rows.single.avitoViews, 123);
      expect(rows.single.status, 'in_stock');
    },
  );
  test('undo restores merged return rows without duplicating sales', () {
    final rows = [
      stock('a', quantity: 4),
      stock('b', quantity: 1, status: 'returned'),
    ];
    final before = captureProductState(rows);
    rows.first.quantity = 5;
    rows.removeLast();
    recordProductOperation(rows, before, 'Возврат в наличие');
    undoProductOperation(rows, productOperations(rows).single);
    expect(rows, hasLength(2));
    expect(rows.first.quantity, 4);
    expect(rows.last.status, 'returned');
  });
  test('delivery allocation is exact and supports weighted unit costs', () {
    final rows = [
      stock('a', quantity: 3),
      stock('b', quantity: 2, sku: '43')..myPriceOverride = 2000,
    ];
    final even = allocateDeliveryCost(rows, 5000, ProductCostMethod.units);
    expect(even.values.every((v) => v == 1000), isTrue);
    final weighted = allocateDeliveryCost(
      rows,
      5000,
      ProductCostMethod.revenue,
    );
    expect(weighted['b']!, greaterThan(weighted['a']!));
    expect(
      rows.fold(0.0, (v, p) => v + weighted[p.id]! * p.quantity),
      closeTo(5000, .000001),
    );
    expect(
      () => allocateDeliveryCost([], 5000, ProductCostMethod.units),
      throwsArgumentError,
    );
    expect(
      () => allocateDeliveryCost(rows, double.nan, ProductCostMethod.units),
      throwsArgumentError,
    );
  });
  test('attention groups by SKU and excludes sold rows', () {
    final rows = [
      stock('a', quantity: 0)..avitoItemId = '123456789',
      stock('b', quantity: 0)..avitoItemId = '123456789',
      stock('c', sku: '43', status: 'sold')..sold = true,
    ];
    final issues = productIssues(rows);
    expect(issues.where((e) => e.kind == 'quantity'), hasLength(1));
    expect(issues.any((e) => e.product.sku == '43'), isFalse);
  });
  testWidgets('cost allocation requires preview before applying', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map<String, double>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductCostDialog(
            products: [
              stock('a'),
              stock('b', sku: '43'),
            ],
            deliveries: [Delivery(id: 'd', number: 1, totalCost: 1000)],
            onApply: (id, total, method, preview) async {
              saved = preview;
            },
          ),
        ),
      ),
    );
    expect(find.text('Итого: 1000.00 ₽'), findsOneWidget);
    expect(saved, isNull);
    await tester.tap(find.text('Применить распределение'));
    await tester.pumpAndSettle();
    expect(saved!.values.every((v) => v == 100), isTrue);
  });
  testWidgets('catalogue toolbar stays visible while workspace scrolls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductsPage(
            items: [for (var i = 0; i < 40; i++) stock('$i', sku: '$i')],
            deliveries: const [],
            selectedDeliveryId: '',
            draft: null,
            canEdit: true,
            onSelectDelivery: (_) {},
            onNewDelivery: () {},
            onEditDelivery: (_) {},
            onDeleteDelivery: (_) async {},
            onStartProduct: () {},
            onSaveProduct: (_) {},
            onDeleteProduct: (_) async {},
            onCloseDraft: () {},
            onEditProduct: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(400));
    expect(tester.takeException(), isNull);
  });
}
