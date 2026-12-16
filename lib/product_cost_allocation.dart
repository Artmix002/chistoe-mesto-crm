import 'models.dart';

enum ProductCostMethod { units, revenue }

Map<String, double> allocateDeliveryCost(
  List<Product> rows,
  double total,
  ProductCostMethod method,
) {
  if (!total.isFinite ||
      total < 0 ||
      rows.isEmpty ||
      rows.any((p) => !p.quantity.isFinite || p.quantity <= 0)) {
    throw ArgumentError(
      'Укажите стоимость и товары с положительным количеством',
    );
  }
  if (rows.any((p) => p.quantity != p.quantity.roundToDouble()))
    throw ArgumentError('Для распределения нужны целые единицы товара');
  final weights = [
    for (final p in rows)
      method == ProductCostMethod.units
          ? p.quantity
          : p.quantity * (p.onSale ? p.saleNewPrice : p.myPrice),
  ];
  final weight = weights.fold(0.0, (v, w) => v + w);
  if (!weight.isFinite ||
      weight <= 0 ||
      weights.any((w) => !w.isFinite || w < 0))
    throw ArgumentError('Для распределения по цене укажите цены товаров');
  final result = <String, double>{};
  var consumed = 0.0;
  // Keep per-unit costs precise. Round only the displayed monetary totals;
  // cumulative allocation makes the full delivery equal its total in kopecks.
  var allocated = 0;
  for (var i = 0; i < rows.length; i++) {
    consumed += weights[i];
    final cumulative = (total * 100 * consumed / weight).round();
    result[rows[i].id] = (cumulative - allocated) / 100 / rows[i].quantity;
    allocated = cumulative;
  }
  return result;
}
