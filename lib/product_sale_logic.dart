import 'models.dart';

List<ProductSale> rawProductSales(Iterable<Product> products) {
  final records = <String, ProductSale>{};
  for (final p in products) {
    for (final sale in p.sales) {
      records[sale.id] = sale;
    }
    if ((p.sold || p.status == 'sold') && !p.sales.any((s) => !s.refunded)) {
      final sale = legacyProductSale(p);
      records[sale.id] = sale;
    }
  }
  return records.values.toList()..sort((a, b) => b.date.compareTo(a.date));
}

/// Allocate the SKU total across all sold units before any UI period filter.
List<ProductSale> productSales(Iterable<Product> products) {
  final items = products.toList();
  final records = rawProductSales(items);
  final units = <String, double>{};
  final snapshots = <String, AvitoProductExpenses>{};
  final linked = <String>{};
  for (final p in items) {
    final sku = p.sku.trim();
    if (p.avitoItemId.isNotEmpty || p.marketplace == 'avito') linked.add(sku);
    final snapshot = p.avitoExpenses;
    if (snapshot != null) {
      linked.add(sku);
      if ((snapshots[sku]?.checkedAt ?? 0) <= snapshot.checkedAt)
        snapshots[sku] = snapshot;
    }
  }
  for (final s in records.where((s) => !s.refunded)) {
    final sku = s.sku.trim();
    units[sku] = (units[sku] ?? 0) + s.quantity;
  }
  // Integer kopecks prevent 5000 / 3 becoming 4999.99 in the report.
  final allocated = <String, int>{};
  final consumed = <String, double>{};
  final ordered = [...records]..sort((a, b) => a.id.compareTo(b.id));
  final results = <String, ProductSale>{};
  for (final sale in ordered) {
    final sku = sale.sku.trim();
    if (!linked.contains(sku)) {
      results[sale.id] = sale;
      continue;
    }
    final snapshot = snapshots[sku];
    double? expense;
    if (sale.refunded) {
      expense = 0;
    } else if (snapshot != null && (units[sku] ?? 0) > 0) {
      consumed[sku] = (consumed[sku] ?? 0) + sale.quantity;
      final cumulative = (snapshot.total * 100 * consumed[sku]! / units[sku]!)
          .round();
      expense = (cumulative - (allocated[sku] ?? 0)) / 100;
      allocated[sku] = cumulative;
    }
    results[sale.id] = ProductSale.fromJson(
      sale.toJson(),
    ).withAvitoExpense(expense);
  }
  return [for (final sale in records) results[sale.id]!];
}

extension AvitoExpenseSale on ProductSale {
  ProductSale withAvitoExpense(double? amount) => ProductSale(
    id: id,
    sku: sku,
    name: name,
    deliveryId: deliveryId,
    quantity: quantity,
    unitPrice: unitPrice,
    unitCost: unitCost,
    date: date,
    channel: channel,
    expenses: expenses,
    refunded: refunded,
    usesAvitoExpenses: true,
    avitoExpense: amount,
  );
}

ProductSale legacyProductSale(Product p) => ProductSale(
  id: 'legacy:${p.id}',
  sku: p.sku,
  name: p.name,
  deliveryId: p.deliveryId,
  quantity: p.quantity > 0 ? p.quantity : 1,
  unitPrice: p.salePrice,
  unitCost: p.unitCost,
  date: p.soldTimestamp > 0
      ? DateTime.fromMillisecondsSinceEpoch(p.soldTimestamp).toIso8601String()
      : '',
  channel: p.marketplace == 'avito' ? 'Авито' : 'Лично',
);

/// Splits a physical movement without copying historical sales to the new row.
Product moveProductUnits(
  List<Product> products,
  Product source,
  String status,
  double quantity, {
  ProductSale? sale,
  DateTime? at,
}) {
  if (!quantity.isFinite || quantity <= 0 || quantity > source.quantity) {
    throw ArgumentError(
      'Количество должно быть больше нуля и не больше остатка',
    );
  }
  if (source.status == 'sold' && quantity != source.quantity) {
    throw ArgumentError('Возврат продажи оформляется целиком');
  }
  final now = DateTime.now();
  Product moved = source;
  if (quantity < source.quantity) {
    moved = Product.fromJson({
      ...source.toJson(),
      'id': 'product-${now.microsecondsSinceEpoch}',
      'quantity': quantity,
      'sales': [],
      'statusEvents': [],
      'operations': [],
    });
    source.quantity -= quantity;
    source.updatedAt = now.millisecondsSinceEpoch;
    products.add(moved);
  }
  if ((source.sold || source.status == 'sold') && status != 'sold') {
    final history = source.sales.isEmpty
        ? [legacyProductSale(source)]
        : source.sales;
    moved.sales = [
      for (final s in history)
        ProductSale.fromJson({...s.toJson(), 'refunded': true}),
    ];
  }
  if (sale != null) moved.sales = [...moved.sales, sale];
  moved
    ..status = status
    ..sold = status == 'sold'
    ..soldAt = status == 'sold' ? (at ?? now).millisecondsSinceEpoch : 0
    ..salePrice = status == 'sold' ? (sale?.unitPrice ?? moved.salePrice) : 0
    ..updatedAt = now.millisecondsSinceEpoch;
  moved.recordStatusEvent(status, quantity, at: at);
  return moved;
}
