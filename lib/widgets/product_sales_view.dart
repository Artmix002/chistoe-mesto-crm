import 'dashboard_dialog.dart';
import 'package:flutter/material.dart';
import '../calendar_logic.dart' show calendarMonth, currentMonthPeriod;
import '../finance.dart' show isDateWithinPeriod;
import '../models.dart';
import '../product_sale_logic.dart';

class ProductSalesView extends StatefulWidget {
  const ProductSalesView({
    super.key,
    required this.products,
    required this.deliveryId,
    required this.query,
    this.onEdit,
    this.onReturn,
  });
  final List<Product> products;
  final String deliveryId, query;
  final Future<void> Function(ProductSale)? onEdit;
  final void Function(Product)? onReturn;
  @override
  State<ProductSalesView> createState() => _ProductSalesViewState();
}

class _ProductSalesViewState extends State<ProductSalesView> {
  DateTimeRange? customPeriod;
  bool allTime = false;
  String money(double v) => '${v.toStringAsFixed(2)} ₽';
  @override
  Widget build(BuildContext context) {
    final month = calendarMonth(DateTime.now());
    final period = allTime
        ? null
        : customPeriod ?? DateTimeRange(start: month.start, end: month.end);
    final rows = productSales(widget.products).where((s) {
      return (widget.deliveryId.isEmpty || s.deliveryId == widget.deliveryId) &&
          '${s.sku} ${s.name}'.toLowerCase().contains(
            widget.query.toLowerCase(),
          ) &&
          (period == null ||
              isDateWithinPeriod(s.date, from: period.start, to: period.end));
    }).toList();
    final revenue = rows.fold(0.0, (v, s) => v + s.revenue);
    final expenses = rows.fold(0.0, (v, s) => v + s.expenseTotal);
    final unknown = rows.where((s) => s.profit == null).length;
    final unknownExpenses = rows
        .where(
          (s) => s.usesAvitoExpenses && s.avitoExpense == null && !s.refunded,
        )
        .length;
    final profit = rows.fold(0.0, (v, s) => v + (s.profit ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Выручка: ${money(revenue)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              unknownExpenses > 0
                  ? 'Расходы получены частично: ${money(expenses)} · ожидают $unknownExpenses продаж'
                  : 'Расходы: ${money(expenses)}',
            ),
            Text(
              unknown > 0
                  ? 'Прибыль не рассчитана: нет стоимости или расходов у $unknown продаж'
                  : 'Прибыль: ${money(profit)}',
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range, size: 18),
              label: Text(
                period == null
                    ? 'За всё время'
                    : customPeriod == null
                    ? currentMonthPeriod
                    : '${period.start.day}.${period.start.month} — ${period.end.day}.${period.end.month}',
              ),
              onPressed: () async {
                final value = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  initialDateRange:
                      period ??
                      DateTimeRange(start: month.start, end: month.end),
                );
                if (value != null && mounted) {
                  setState(() {
                    allTime = false;
                    customPeriod = value;
                  });
                }
              },
            ),
            if (period != null)
              TextButton(
                onPressed: () => setState(() {
                  allTime = true;
                  customPeriod = null;
                }),
                child: const Text('За всё время'),
              ),
            if (allTime || customPeriod != null)
              TextButton(
                onPressed: () => setState(() {
                  allTime = false;
                  customPeriod = null;
                }),
                child: const Text(currentMonthPeriod),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: Text('Продаж пока нет')),
          ),
        for (final sale in rows)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${sale.sku} · ${sale.name}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (sale.refunded) const Chip(label: Text('Возврат')),
                      if (widget.onEdit != null)
                        IconButton(
                          tooltip: 'Изменить продажу и расходы',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () async {
                            await widget.onEdit!(sale);
                            if (mounted) setState(() {});
                          },
                        ),
                      if (!sale.refunded && widget.onReturn != null)
                        IconButton(
                          tooltip: 'Оформить возврат',
                          icon: const Icon(Icons.assignment_return_outlined),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (c) => DashboardAlertDialog(
                                title: const Text('Оформить возврат?'),
                                content: const Text(
                                  'Продажа будет отменена, товар перейдёт в статус «Возврат». Фактические расходы сохранятся.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c, false),
                                    child: const Text('Отмена'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('Оформить возврат'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            final owner = widget.products
                                .where(
                                  (p) =>
                                      p.status == 'sold' &&
                                      (sale.id == 'legacy:${p.id}' ||
                                          p.sales.any((s) => s.id == sale.id)),
                                )
                                .firstOrNull;
                            if (owner != null) widget.onReturn!(owner);
                          },
                        ),
                    ],
                  ),
                  Text(
                    '${sale.date.isEmpty ? 'Дата не указана' : sale.date.split('T').first} · ${sale.channel} · ${sale.quantity} шт. × ${money(sale.unitPrice)}',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 24,
                    runSpacing: 8,
                    children: [
                      Text('Выручка ${money(sale.revenue)}'),
                      Text(
                        'Закупка ${sale.unitCost == null ? 'не указана' : money(sale.refunded ? 0 : sale.unitCost! * sale.quantity)}',
                      ),
                      Text(
                        sale.usesAvitoExpenses && sale.avitoExpense == null
                            ? 'Расходы Авито: ожидают загрузки'
                            : 'Расходы ${money(sale.expenseTotal)}',
                      ),
                      Text(
                        sale.profit == null
                            ? 'Прибыль не рассчитана'
                            : 'Прибыль ${money(sale.profit!)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: sale.profit == null
                              ? null
                              : sale.profit! < 0
                              ? Colors.red
                              : const Color(0xFF16A34A),
                        ),
                      ),
                    ],
                  ),
                  if (sale.usesAvitoExpenses && sale.avitoExpense != null)
                    Text('Авито автоматически: ${money(sale.avitoExpense!)}')
                  else if (!sale.usesAvitoExpenses &&
                      sale.expenses.values.any((v) => v > 0))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        sale.expenses.entries
                            .where((e) => e.value > 0)
                            .map((e) => '${e.key}: ${money(e.value)}')
                            .join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
