import 'models.dart';

class ProductIssue {
  const ProductIssue(this.product, this.kind, this.reason, this.action);
  final Product product;
  final String kind, reason, action;
}

List<ProductIssue> productIssues(List<Product> products) {
  final issues = <ProductIssue>[];
  final seen = <String>{};
  void add(Product p, String kind, String reason, String action) {
    if (seen.add('${p.sku.trim().isEmpty ? p.id : p.sku.trim()}:$kind'))
      issues.add(ProductIssue(p, kind, reason, action));
  }

  for (final p in products) {
    if (p.status == 'sold' || p.sold) continue;
    if (p.status == 'in_stock' && p.quantity <= 0)
      add(
        p,
        'quantity',
        'В наличии, но остаток ${p.quantity}',
        'Сверить количество',
      );
    if (p.quantity > 0 && p.unitCost == null)
      add(
        p,
        'cost',
        'Не указана закупка — прибыль неизвестна',
        'Указать закупку',
      );
    if (p.marketplace != 'avito' && p.avitoItemId.isEmpty) continue;
    if (p.avitoItemId.isEmpty)
      add(p, 'link', 'Нет подтверждённого ID объявления', 'Проверить связь');
    final stock = p.avitoStockSnapshot;
    if (stock?['error'] != null)
      add(p, 'stock', '${stock!['error']}', 'Сверка Авито');
    else if (stock?['status'] == 'different')
      add(p, 'stock', 'Остаток CRM и Авито различается', 'Сверка Авито');
    else if (stock == null)
      add(p, 'stock', 'Отчёт об остатке ещё не получен', 'Сверка Авито');
    if (p.avitoExpenses == null)
      add(p, 'expenses', 'Расходы Авито ещё не получены', 'Проверить расходы');
  }
  return issues;
}
