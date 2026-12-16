import 'dashboard_dialog.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../product_sale_logic.dart';

Future<ProductSale?> showProductSaleDialog(
  BuildContext context,
  Product product, {
  ProductSale? initial,
  List<Product> products = const [],
}) => showDialog<ProductSale>(
  context: context,
  builder: (_) =>
      _SaleDialog(product: product, initial: initial, products: products),
);

class _SaleDialog extends StatefulWidget {
  const _SaleDialog({
    required this.product,
    this.initial,
    required this.products,
  });
  final List<Product> products;
  final Product product;
  final ProductSale? initial;
  @override
  State<_SaleDialog> createState() => _SaleDialogState();
}

class _SaleDialogState extends State<_SaleDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController quantity, price, cost;
  late DateTime date;
  late String channel;
  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    quantity = TextEditingController(
      text: '${s?.quantity ?? 1}'.replaceFirst(RegExp(r'\.0$'), ''),
    );
    price = TextEditingController(
      text:
          '${s?.unitPrice ?? (widget.product.onSale ? widget.product.saleNewPrice : widget.product.myPrice)}',
    );
    final unitCost = s == null ? widget.product.unitCost : s.unitCost;
    cost = TextEditingController(text: unitCost == null ? '' : '$unitCost');
    date = DateTime.tryParse(s?.date ?? '') ?? DateTime.now();
    channel =
        s?.channel ??
        (widget.product.marketplace == 'avito' ? 'Авито' : 'Лично');
  }

  @override
  void dispose() {
    for (final c in [quantity, price, cost]) {
      c.dispose();
    }
    super.dispose();
  }

  double? number(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
  String money(double n) => '${n.toStringAsFixed(2)} ₽';
  String? validateMoney(String? value, {bool optional = false}) {
    if (optional && (value ?? '').trim().isEmpty) return null;
    final n = number(value ?? '');
    return n == null || !n.isFinite || n < 0 ? 'Укажите сумму от 0' : null;
  }

  @override
  Widget build(BuildContext context) {
    final qtyInput = number(quantity.text);
    final validQuantity =
        qtyInput != null &&
        qtyInput.isFinite &&
        qtyInput > 0 &&
        (widget.initial != null || qtyInput <= widget.product.quantity);
    final safeQty = validQuantity ? qtyInput : 0.0;
    final priceInput = number(price.text);
    final revenue =
        safeQty * (priceInput != null && priceInput.isFinite ? priceInput : 0);
    final snapshot = widget.product.avitoExpenses;
    final qty = safeQty;
    final existingUnits =
        rawProductSales(
              widget.products.isEmpty ? [widget.product] : widget.products,
            )
            .where(
              (s) => !s.refunded && s.sku.trim() == widget.product.sku.trim(),
            )
            .fold(0.0, (v, s) => v + s.quantity);
    final soldUnits = existingUnits + (widget.initial == null ? qty : 0);
    final expectsAvito =
        snapshot != null ||
        widget.product.avitoItemId.isNotEmpty ||
        widget.product.marketplace == 'avito';
    final extra = !expectsAvito
        ? widget.initial?.expenseTotal ?? 0.0
        : (widget.initial?.refunded == true)
        ? 0.0
        : snapshot == null || soldUnits <= 0
        ? null
        : snapshot.total / soldUnits * qty;
    final parsedCost = number(cost.text);
    final unitCost =
        parsedCost != null && parsedCost.isFinite && parsedCost >= 0
        ? parsedCost
        : null;
    final refunded = widget.initial?.refunded == true;
    final profit = refunded
        ? 0.0
        : unitCost == null || extra == null
        ? null
        : revenue - unitCost * qty - extra;
    return DashboardAlertDialog(
      title: Text(
        widget.initial == null
            ? 'Продажа товара'
            : refunded
            ? 'Расходы возврата'
            : 'Изменить продажу',
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${widget.product.sku} · ${widget.product.name}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: quantity,
                        readOnly: widget.initial != null,
                        decoration: const InputDecoration(
                          labelText: 'Количество',
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          final n = number(v ?? '');
                          return n == null ||
                                  !n.isFinite ||
                                  n <= 0 ||
                                  (widget.initial == null &&
                                      n > widget.product.quantity)
                              ? 'Проверьте остаток'
                              : null;
                        },
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: price,
                        readOnly: refunded,
                        decoration: const InputDecoration(
                          labelText: 'Цена за штуку, ₽',
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) => validateMoney(v),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (widget.initial == null)
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(
                      validQuantity
                          ? 'Сейчас: ${widget.product.quantity} шт. → После продажи: ${widget.product.quantity - qty} шт.'
                          : 'Укажите количество в пределах остатка',
                      key: ValueKey(validQuantity ? qty : -1),
                      style: TextStyle(
                        color: validQuantity
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: cost,
                  readOnly: refunded,
                  decoration: const InputDecoration(
                    labelText: 'Закупочная стоимость за штуку, ₽',
                    helperText: 'Можно оставить пустой, если неизвестна',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) => validateMoney(v, optional: true),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: channel,
                        decoration: const InputDecoration(
                          labelText: 'Канал продажи',
                        ),
                        items: {channel, 'Лично', 'Авито', 'Другое'}
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: refunded
                            ? null
                            : (v) => setState(() => channel = v!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined, size: 17),
                      label: Text(
                        '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}',
                      ),
                      onPressed: refunded
                          ? null
                          : () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: date,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                              );
                              if (picked != null) setState(() => date = picked);
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  !expectsAvito
                      ? 'Дополнительные расходы не начисляются.'
                      : snapshot == null
                      ? 'Расходы Авито пока не получены. Прибыль будет рассчитана после загрузки.'
                      : 'Расходы Авито — автоматически\n'
                            '${money(snapshot.total)} ÷ $soldUnits проданных шт. × $qty шт. = ${money(extra ?? 0)}\n'
                            'Период: ${snapshot.from} — ${snapshot.to}. Доли предыдущих продаж пересчитываются.',
                  key: const Key('automatic-avito-expenses'),
                ),
                const SizedBox(height: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withValues(alpha: .3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Выручка: ${money(refunded ? 0 : revenue)}'),
                      Text(
                        'Закупка: ${unitCost == null ? 'не указана' : money(refunded ? 0 : unitCost * qty)}',
                      ),
                      Text(
                        '${expectsAvito ? 'Расходы Авито' : 'Расходы'}: ${extra == null ? 'ожидают загрузки' : money(extra)}',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        profit == null
                            ? 'Прибыль не рассчитана: нет закупочной стоимости или расходов Авито'
                            : 'Прибыль: ${money(profit)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            Navigator.pop(
              context,
              ProductSale(
                id:
                    widget.initial?.id ??
                    'sale-${DateTime.now().microsecondsSinceEpoch}',
                sku: widget.initial?.sku ?? widget.product.sku,
                name: widget.initial?.name ?? widget.product.name,
                deliveryId:
                    widget.initial?.deliveryId ?? widget.product.deliveryId,
                quantity: number(quantity.text)!,
                unitPrice: number(price.text)!,
                unitCost: number(cost.text),
                date: date.toIso8601String(),
                channel: channel,
                expenses: widget.initial?.expenses ?? const {},
                refunded: refunded,
              ),
            );
          },
          child: Text(
            widget.initial == null ? 'Оформить продажу' : 'Сохранить',
          ),
        ),
      ],
    );
  }
}
