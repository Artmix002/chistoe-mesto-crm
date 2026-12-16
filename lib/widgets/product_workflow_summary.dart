import 'package:flutter/material.dart';
import '../models.dart';
import '../product_sale_logic.dart';

/// One SKU is the working unit, even when its stock is split across statuses.
class ProductWorkflowSummary extends StatefulWidget {
  const ProductWorkflowSummary({
    super.key,
    required this.product,
    required this.products,
  });
  final Product product;
  final List<Product> products;
  @override
  State<ProductWorkflowSummary> createState() => _ProductWorkflowSummaryState();
}

class _ProductWorkflowSummaryState extends State<ProductWorkflowSummary> {
  bool history = false;
  bool all = false;
  String money(num n) => '${n.toStringAsFixed(2)} ₽';
  String quantity(num n) => n.toStringAsFixed(n % 1 == 0 ? 0 : 2);
  String date(String value) {
    final d = DateTime.tryParse(value)?.toLocal();
    return d == null
        ? 'Дата не указана'
        : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  static const labels = {
    'in_stock': 'В наличии',
    'shipped': 'Отправлен',
    'returned': 'Возврат',
    'sold': 'Продан',
  };
  @override
  Widget build(BuildContext context) {
    final sku = widget.product.sku.trim();
    final rows = sku.isEmpty
        ? [widget.product]
        : widget.products.where((p) => p.sku.trim() == sku).toList();
    final sales = productSales(rows);
    final activeSales = sales.where((s) => !s.refunded).toList();
    final units = activeSales.fold(0.0, (v, s) => v + s.quantity);
    final revenue = activeSales.fold(0.0, (v, s) => v + s.revenue);
    final knownProfit = activeSales.every((s) => s.profit != null);
    final profit = activeSales.fold(0.0, (v, s) => v + (s.profit ?? 0));
    final events =
        <({String at, String title, String detail, IconData icon})>[
          for (final s in sales)
            (
              at: s.date,
              title:
                  '${s.refunded ? 'Продажа возвращена' : 'Продажа'} · ${quantity(s.quantity)} шт.',
              detail:
                  '${money(s.unitPrice)} / шт. · ${s.channel}\nРасходы: ${s.usesAvitoExpenses && s.avitoExpense == null ? 'ожидают загрузки' : money(s.expenseTotal)} · Прибыль: ${s.profit == null ? 'не рассчитана' : money(s.profit!)}',
              icon: s.refunded ? Icons.undo : Icons.receipt_long_outlined,
            ),
          for (final row in rows)
            for (final e in row.statusEvents.where((e) => e.status != 'sold'))
              (
                at: e.at,
                title:
                    '${labels[e.status] ?? e.status} · ${quantity(e.quantity)} шт.',
                detail: 'Перемещение товара',
                icon: Icons.swap_horiz,
              ),
        ]..sort(
          (a, b) => (DateTime.tryParse(b.at) ?? DateTime(2000)).compareTo(
            DateTime.tryParse(a.at) ?? DateTime(2000),
          ),
        );
    // Merged/imported rows can carry the same event. Show it once.
    final unique = {
      for (final e in events) '${e.at}|${e.title}|${e.detail}': e,
    }.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in labels.entries)
              Chip(
                avatar: Icon(
                  entry.key == 'sold'
                      ? Icons.check_circle_outline
                      : entry.key == 'shipped'
                      ? Icons.local_shipping_outlined
                      : entry.key == 'returned'
                      ? Icons.undo
                      : Icons.inventory_2_outlined,
                  size: 16,
                ),
                label: Text(
                  '${entry.value}: ${quantity(entry.key == 'sold' ? units : rows.where((p) => p.status == entry.key && !p.sold).fold(0.0, (v, p) => v + p.quantity))} шт.',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Итоги артикула'),
              icon: Icon(Icons.insights_outlined),
            ),
            ButtonSegment(
              value: true,
              label: Text('История'),
              icon: Icon(Icons.history),
            ),
          ],
          selected: {history},
          onSelectionChanged: (v) => setState(() => history = v.first),
        ),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: history
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (unique.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Операций пока нет'),
                      ),
                    for (final e in unique.take(all ? unique.length : 5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(e.icon),
                        title: Text(e.title),
                        subtitle: Text('${date(e.at)} · ${e.detail}'),
                      ),
                    if (unique.length > 5)
                      TextButton(
                        onPressed: () => setState(() => all = !all),
                        child: Text(
                          all
                              ? 'Свернуть историю'
                              : 'Все операции (${unique.length})',
                        ),
                      ),
                  ],
                )
              : Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Выручка: ${money(revenue)}'),
                      Text(
                        'Закупка проданных: ${activeSales.any((s) => s.unitCost == null) ? 'не полностью указана' : money(activeSales.fold(0.0, (v, s) => v + s.unitCost! * s.quantity))}',
                      ),
                      Text(
                        'Расходы продаж: ${activeSales.any((s) => s.usesAvitoExpenses && s.avitoExpense == null) ? 'ожидают загрузки' : money(activeSales.fold(0.0, (v, s) => v + s.expenseTotal))}',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Прибыль: ${knownProfit ? money(profit) : 'не рассчитана полностью'}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: knownProfit && profit < 0
                              ? Theme.of(context).colorScheme.error
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Итоги по всем продажам артикула. Возвращённые продажи исключены.',
                        style: TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
