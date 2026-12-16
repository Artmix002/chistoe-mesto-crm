import 'dashboard_dialog.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../product_cost_allocation.dart';

class ProductCostDialog extends StatefulWidget {
  const ProductCostDialog({
    super.key,
    required this.products,
    required this.deliveries,
    required this.onApply,
    this.deliveryId = '',
  });
  final List<Product> products;
  final List<Delivery> deliveries;
  final String deliveryId;
  final Future<void> Function(
    String,
    double,
    ProductCostMethod,
    Map<String, double>,
  )
  onApply;
  @override
  State<ProductCostDialog> createState() => _ProductCostDialogState();
}

class _ProductCostDialogState extends State<ProductCostDialog> {
  late String deliveryId;
  final total = TextEditingController();
  ProductCostMethod method = ProductCostMethod.units;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    deliveryId = widget.deliveryId.isNotEmpty
        ? widget.deliveryId
        : widget.deliveries.firstOrNull?.id ?? '';
    _fill();
  }

  void _fill() {
    total.text =
        '${widget.deliveries.where((d) => d.id == deliveryId).firstOrNull?.totalCost ?? 0}';
  }

  @override
  void dispose() {
    total.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows =
        widget.products
            .where((p) => p.deliveryId == deliveryId && p.quantity > 0)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final amount = double.tryParse(total.text.replaceAll(',', '.'));
    Map<String, double>? preview;
    String? problem;
    try {
      preview = allocateDeliveryCost(rows, amount ?? double.nan, method);
    } catch (e) {
      problem = rows.isEmpty
          ? 'В поставке нет товаров с положительным количеством. Сначала выполните сверку остатков.'
          : e is ArgumentError
          ? '${e.message}'
          : '$e';
    }
    final costs = preview;
    return DashboardAlertDialog(
      title: const Text('Распределить закупку поставки'),
      content: SizedBox(
        width: 800,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: deliveryId.isEmpty ? null : deliveryId,
              decoration: const InputDecoration(labelText: 'Поставка'),
              items: [
                for (final d in widget.deliveries)
                  DropdownMenuItem(
                    value: d.id,
                    child: Text('#${d.number} ${d.name}'),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      deliveryId = v!;
                      _fill();
                    }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: total,
              enabled: !busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Полная закупочная стоимость поставки, ₽',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ProductCostMethod>(
              isExpanded: true,
              initialValue: method,
              decoration: const InputDecoration(
                labelText: 'Правило распределения',
              ),
              items: const [
                DropdownMenuItem(
                  value: ProductCostMethod.units,
                  child: Text('Поровну на каждую единицу'),
                ),
                DropdownMenuItem(
                  value: ProductCostMethod.revenue,
                  child: Text('Пропорционально цене продажи'),
                ),
              ],
              onChanged: busy ? null : (v) => setState(() => method = v!),
            ),
            const SizedBox(height: 10),
            const Text(
              'Предпросмотр заменяет закупку всех строк этой поставки и закупку в сохранённых продажах. Прибыль пересчитается. Расходы Авито и общая стоимость в настройках поставки не меняются.',
              style: TextStyle(fontSize: 12),
            ),
            if (problem != null || error != null)
              Text(
                error ?? problem!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in rows)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${p.sku} · ${p.name}'),
                      subtitle: Text(
                        '${p.quantity.toStringAsFixed(0)} шт. · ${{'in_stock': 'В наличии', 'sold': 'Продан', 'sent': 'Отправлен', 'shipped': 'Отправлен', 'return': 'Возврат'}[p.status] ?? p.status}',
                      ),
                      trailing: Text(
                        '${p.unitCost?.toStringAsFixed(2) ?? '—'} → ${costs?[p.id]?.toStringAsFixed(2) ?? '—'} ₽/шт.',
                      ),
                    ),
                ],
              ),
            ),
            if (costs != null)
              Text(
                'Итого: ${rows.fold(0.0, (v, p) => v + costs[p.id]! * p.quantity).toStringAsFixed(2)} ₽',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: busy || costs == null
              ? null
              : () async {
                  setState(() {
                    busy = true;
                    error = null;
                  });
                  try {
                    await widget.onApply(deliveryId, amount!, method, costs);
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (mounted)
                      setState(() {
                        error = '$e';
                        busy = false;
                      });
                  }
                },
          child: Text(busy ? 'Применяю…' : 'Применить распределение'),
        ),
      ],
    );
  }
}
