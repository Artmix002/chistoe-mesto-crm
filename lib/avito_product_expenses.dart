import 'models.dart';
import 'product_sale_logic.dart';

void attachAvitoExpenses(
  List<Product> products,
  Map<String, dynamic>? state,
  String userId,
) {
  final validProfile =
      userId.isNotEmpty && '${state?['userId'] ?? ''}' == userId;
  final data = validProfile && state?['expensesBySku'] is Map
      ? state!['expensesBySku'] as Map
      : const {};
  final stockRows = validProfile && state?['stockRows'] is List
      ? (state!['stockRows'] as List).whereType<Map>()
      : <Map>[];
  final stocks = <String, Map<String, dynamic>>{
    for (final row in stockRows)
      '${row['sku'] ?? ''}'.trim(): Map<String, dynamic>.from(row),
  };
  final units = <String, double>{};
  for (final sale in rawProductSales(products).where((s) => !s.refunded)) {
    units[sale.sku.trim()] = (units[sale.sku.trim()] ?? 0) + sale.quantity;
  }
  for (final p in products) {
    final stock = stocks[p.sku.trim()];
    p.avitoStockSnapshot =
        stock != null &&
            (p.avitoItemId.isEmpty ||
                '${stock['itemId'] ?? ''}' == p.avitoItemId)
        ? {
            ...stock,
            'checkedAt': state?['stockCheckedAt'],
            'writesEnabled': state?['stockWritesEnabled'] == true,
          }
        : null;
    p.avitoExpenses = null;
    p.avitoSoldUnits = units[p.sku.trim()] ?? 0;
    p.avitoExpenseError = null;
    final raw = data[p.sku.trim()];
    if (raw is! Map) {
      p.avitoExpenseError = validProfile
          ? 'Расходы ещё не получены или нет однозначной связи с объявлением'
          : 'Профиль расходов не подключён';
      continue;
    }
    final itemId = '${raw['itemId'] ?? ''}';
    if (p.avitoItemId.isNotEmpty && p.avitoItemId != itemId) {
      p.avitoExpenseError = 'ID объявления не совпадает с данными расходов';
      continue;
    }
    final total = raw['total'];
    final period = raw['period'];
    if (total is! num ||
        !total.isFinite ||
        total < 0 ||
        period is! Map ||
        '${raw['userId']}' != userId)
      continue;
    p.avitoExpenses = AvitoProductExpenses(
      total: total.toDouble(),
      money: (raw['money'] as num?)?.toDouble(),
      bonus: (raw['bonus'] as num?)?.toDouble(),
      from: '${period['from'] ?? ''}',
      to: '${period['to'] ?? ''}',
      checkedAt: ((raw['checkedAt'] as num?)?.toDouble() ?? 0).round(),
      itemId: itemId,
      userId: userId,
    );
  }
}
