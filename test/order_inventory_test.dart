import 'package:flutter_test/flutter_test.dart';
import 'package:crm/models.dart';
import 'package:crm/order_inventory.dart';

void main() {
  Product stock() => Product(
    id: 'p',
    sku: '0042',
    name: 'Куртка',
    quantity: 5,
    status: 'in_stock',
  );
  Order order() => Order(
    id: 'o',
    number: 7000001,
    productId: 'p',
    article: '0042',
    quantity: 1,
    amount: 1000,
    source: 'avito',
    status: 'shipped',
  );
  test(
    'Shipping moves one unit; repeated import and restart do not move again',
    () {
      final rows = [stock()];
      final o = order();
      expect(applyAvitoOrderInventory(rows, o), true);
      expect(rows.first.quantity, 4);
      expect(rows.last.status, 'shipped');
      expect(applyAvitoOrderInventory(rows, Order.fromJson(o.toJson())), false);
      expect(rows.length, 2);
      o.status = 'done';
      expect(applyAvitoOrderInventory(rows, o), true);
      expect(rows.first.quantity, 4);
      expect(rows.last.sales.single.quantity, 1);
      expect(applyAvitoOrderInventory(rows, o), false);
    },
  );
  test(
    'Return stays unavailable until received, and cannot regress on stale import',
    () {
      final rows = [stock()];
      final o = order();
      applyAvitoOrderInventory(rows, o);
      o.status = 'returned';
      applyAvitoOrderInventory(rows, o);
      expect(rows.last.status, 'returned');
      expect(rows.first.quantity, 4);
      o.status = 'shipped';
      expect(applyAvitoOrderInventory(rows, o), false);
      expect(rows.last.status, 'returned');
    },
  );
  test('Unlinked order never matches by title', () {
    final rows = [stock()];
    final o = order()
      ..productId = ''
      ..article = ''
      ..product = 'Куртка';
    expect(applyAvitoOrderInventory(rows, o), false);
    expect(rows.single.quantity, 5);
  });
  test('Pending and cancelled unshipped order do not create a sale', () {
    final rows = [stock()];
    final o = order()..status = 'new';
    expect(applyAvitoOrderInventory(rows, o), false);
    o.status = 'cancelled';
    expect(applyAvitoOrderInventory(rows, o), false);
    expect(rows.single.quantity, 5);
  });
}
