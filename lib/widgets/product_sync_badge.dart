import 'package:flutter/material.dart';
import '../models.dart';

class ProductSyncBadge extends StatelessWidget {
  const ProductSyncBadge({
    super.key,
    required this.product,
    this.products = const [],
    this.expanded = false,
  });
  final Product product;
  final List<Product> products;
  final bool expanded;
  String count(dynamic v) =>
      v is num ? v.toStringAsFixed(v % 1 == 0 ? 0 : 2) : '—';
  @override
  Widget build(BuildContext context) {
    final stock = product.avitoStockSnapshot;
    final rows = products.where((p) => p.sku.trim() == product.sku.trim());
    final current = rows
        .where((p) => p.status == 'in_stock' && !p.sold)
        .fold(0.0, (v, p) => v + p.quantity);
    final changed =
        products.isNotEmpty && stock != null && stock['quantity'] != current;
    final checked = stock?['checkedAt'];
    final when = checked is num && checked > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            (checked * 1000).round(),
          ).toLocal()
        : null;
    final stale =
        when == null ||
        DateTime.now().difference(when) > const Duration(minutes: 30);
    final status = stock?['status'];
    final label = stock == null
        ? (product.avitoItemId.isEmpty ? 'Нет связи' : 'Ожидает сверки')
        : changed
        ? 'Нужна новая сверка'
        : stock['error'] != null
        ? 'Ошибка связи'
        : stale
        ? 'Данные устарели'
        : status == 'matches' || status == 'confirmed'
        ? 'Остаток совпадает'
        : status == 'different'
        ? 'Расхождение остатков'
        : status == 'unlimited'
        ? 'На Авито без лимита'
        : 'Ожидает сверки';
    final ok =
        !changed &&
        !stale &&
        (status == 'matches' || status == 'confirmed') &&
        stock?['error'] == null;
    final color = ok
        ? const Color(0xFF15803D)
        : Theme.of(context).colorScheme.error;
    final detail = stock == null
        ? 'Нет подтверждённого отчёта Авито по этому артикулу.'
        : 'В CRM на проверке: ${count(stock['quantity'])} шт. · На Авито: ${stock['unlimited'] == true ? 'без лимита' : '${count(stock['avitoQuantity'])} шт.'}'
              '${when == null ? '' : '\nПроверено: ${when.day}.${when.month}.${when.year} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}'}'
              '${stock['error'] == null ? '' : '\n${stock['error']}'}'
              '${changed ? '\nОстаток CRM изменился после проверки.' : ''}'
              '${stock['hasActiveOrders'] == true ? '\nЕсть активный заказ: учитывайте бронь Авито.' : ''}'
              '\n${stock['writesEnabled'] == true ? 'Автозапись включена; результат подтверждается проверкой.' : 'Режим сверки: CRM не записывает остаток на Авито.'}';
    if (!expanded)
      return Tooltip(
        message: '$label\n$detail',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              ok ? Icons.cloud_done_outlined : Icons.info_outline,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: color),
              ),
            ),
          ],
        ),
      );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: .3)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Авито · $label',
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
          const SizedBox(height: 6),
          Text(detail, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
