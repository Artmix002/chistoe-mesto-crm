import 'models.dart';
import 'product_sale_logic.dart';

/// One physical row per order. A repeated import reuses that row, including
/// after a restart. A received return goes back to stock only via user action.
bool applyAvitoOrderInventory(List<Product> products, Order order) {
  if (order.source != 'avito' ||
      order.quantity <= 0 ||
      !order.quantity.isFinite)
    return false;
  if (order.stockWrittenOff) return false;
  final saleId = 'avito-order:${order.number > 0 ? order.number : order.id}';
  // A stale order snapshot must not replay an already persisted sale.
  if (products.any((p) => p.sales.any((sale) => sale.id == saleId))) {
    return false;
  }
  final target = switch (order.status) {
    'shipped' => 'shipped',
    'returned' => 'returned',
    'done' => 'sold',
    // Cancellation after shipping is not proof of receiving the item back.
    'cancelled' ||
    'canceled' when order.inventoryProductId.isNotEmpty => 'returned',
    _ => '',
  };
  if (target.isEmpty) return false;
  Product? product;
  final linkedId = order.inventoryProductId.isNotEmpty
      ? order.inventoryProductId
      : order.productId;
  for (final p in products) {
    if (p.id == linkedId) {
      product = p;
      break;
    }
  }
  if ((product == null ||
          product.sold ||
          (product.status != 'in_stock' && product.status != 'ready')) &&
      order.inventoryProductId.isEmpty &&
      order.article.isNotEmpty) {
    final candidates = products
        .where(
          (p) =>
              p.sku.trim() == order.article.trim() &&
              !p.sold &&
              (p.status == 'in_stock' || p.status == 'ready'),
        )
        .toList();
    if (candidates.length == 1) product = candidates.single;
  }
  if (product == null || product.sold || product.quantity < order.quantity)
    return false;
  // Never allocate another order's split row or regress a return to shipped.
  if (order.inventoryProductId.isEmpty &&
      product.status != 'in_stock' &&
      product.status != 'ready')
    return false;
  if (product.status == target ||
      (product.status == 'returned' && target == 'shipped'))
    return false;
  final now = DateTime.now();
  final moved = moveProductUnits(
    products,
    product,
    target,
    order.quantity,
    sale: target == 'sold'
        ? ProductSale(
            id: saleId,
            sku: product.sku,
            name: product.name,
            deliveryId: product.deliveryId,
            quantity: order.quantity,
            unitPrice: order.amount / order.quantity,
            unitCost: product.unitCost,
            date: order.date.isNotEmpty ? order.date : now.toIso8601String(),
            channel: 'Авито',
          )
        : null,
  );
  order
    ..productId = order.productId.isNotEmpty ? order.productId : product.id
    ..inventoryProductId = moved.id
    ..updatedAt = now.millisecondsSinceEpoch;
  if (target == 'sold') {
    order
      ..stockWrittenOff = true
      ..stockWriteOffAt = now.millisecondsSinceEpoch
      ..saleProductId = moved.id;
  }
  return true;
}
