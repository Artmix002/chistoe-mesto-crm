import 'package:flutter/material.dart';

import '../finance.dart' show formatRubles;
import '../models.dart';
import '../stock_numbers.dart';
import 'dashboard_dialog.dart';

double? _number(String text) {
  final value = double.tryParse(
    text.trim().replaceAll(' ', '').replaceAll(',', '.'),
  );
  return value != null && value.isFinite && value >= 0 ? value : null;
}

class StockItemDialog extends StatefulWidget {
  const StockItemDialog({super.key, required this.item, required this.isNew});
  final StockItem item;
  final bool isNew;

  @override
  State<StockItemDialog> createState() => _StockItemDialogState();
}

class _StockItemDialogState extends State<StockItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item.name);
  late final _category = TextEditingController(
    text: widget.item.category == 'Без категории' ? '' : widget.item.category,
  );
  late final _unit = TextEditingController(text: widget.item.unit);
  late final _quantity = TextEditingController(
    text: widget.item.quantity.round().toString(),
  );
  late final _minimum = TextEditingController(
    text: widget.item.minQuantity.round().toString(),
  );
  late final _price = TextEditingController(
    text: widget.item.purchasePrice.round().toString(),
  );
  late final _supplier = TextEditingController(text: widget.item.supplier);

  @override
  void dispose() {
    for (final c in [
      _name,
      _category,
      _unit,
      _quantity,
      _minimum,
      _price,
      _supplier,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool number = false,
    bool required = false,
    bool readOnly = false,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        if (required && (value ?? '').trim().isEmpty) return 'Заполните поле';
        if (number && _number(value ?? '') == null) return 'Введите число от 0';
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) => DashboardAlertDialog(
    width: 520,
    scrollable: true,
    title: Text(widget.isNew ? 'Новая позиция склада' : 'Позиция склада'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          _field('Название', _name, required: true),
          LayoutBuilder(
            builder: (context, box) {
              final fields = [
                _field('Категория', _category),
                _field('Единица', _unit),
              ];
              return box.maxWidth < 360
                  ? Column(spacing: 12, children: fields)
                  : Row(
                      spacing: 12,
                      children: [
                        for (final field in fields) Expanded(child: field),
                      ],
                    );
            },
          ),
          LayoutBuilder(
            builder: (context, box) {
              final fields = [
                _field(
                  'Остаток',
                  _quantity,
                  number: true,
                  readOnly: !widget.isNew,
                ),
                _field('Минимум', _minimum, number: true),
              ];
              return box.maxWidth < 360
                  ? Column(spacing: 12, children: fields)
                  : Row(
                      spacing: 12,
                      children: [
                        for (final field in fields) Expanded(child: field),
                      ],
                    );
            },
          ),
          if (!widget.isNew)
            Text(
              'Остаток изменяется через «Движение».',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          _field('Закупочная цена за единицу, ₽', _price, number: true),
          _field('Поставщик', _supplier),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            StockItem(
              id: widget.item.id,
              name: _name.text.trim(),
              category: _category.text.trim().isEmpty
                  ? 'Без категории'
                  : _category.text.trim(),
              unit: _unit.text.trim().isEmpty ? 'шт.' : _unit.text.trim(),
              quantity: parseStockField(_quantity.text, widget.item.quantity)!,
              minQuantity: parseStockField(
                _minimum.text,
                widget.item.minQuantity,
              )!,
              purchasePrice: parseStockField(
                _price.text,
                widget.item.purchasePrice,
              )!,
              supplier: _supplier.text.trim(),
            ),
          );
        },
        child: const Text('Сохранить'),
      ),
    ],
  );
}

class StockMovementInput {
  const StockMovementInput(this.type, this.quantity, this.price, this.note);
  final String type, note;
  final double quantity, price;
}

class StockMovementDialog extends StatefulWidget {
  const StockMovementDialog({super.key, required this.item});
  final StockItem item;
  @override
  State<StockMovementDialog> createState() => _StockMovementDialogState();
}

class _StockMovementDialogState extends State<StockMovementDialog> {
  final _form = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  late final _price = TextEditingController(
    text: widget.item.purchasePrice.round().toString(),
  );
  String _type = 'Приход';

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DashboardAlertDialog(
    title: Text('Движение · ${widget.item.name}'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Текущий остаток: ${formatStockNumber(widget.item.quantity)} ${widget.item.unit}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in [
                'Приход',
                'Расход',
                'Списание',
                'Инвентаризация',
              ])
                ChoiceChip(
                  label: Text(type),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                ),
            ],
          ),
          TextFormField(
            controller: _quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _type == 'Инвентаризация'
                  ? 'Фактический остаток'
                  : 'Количество',
            ),
            validator: (text) {
              final value = _number(text ?? '');
              if (value == null || (_type != 'Инвентаризация' && value <= 0)) {
                return 'Укажите корректное количество';
              }
              if ((_type == 'Расход' || _type == 'Списание') &&
                  value > widget.item.quantity) {
                return 'Недостаточно остатка';
              }
              return null;
            },
          ),
          if (_type == 'Приход')
            TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Цена закупки за единицу, ₽',
              ),
              validator: (text) =>
                  _number(text ?? '') == null ? 'Введите число от 0' : null,
            ),
          TextFormField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Комментарий'),
            maxLines: 2,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            StockMovementInput(
              _type,
              _number(_quantity.text)!,
              _type == 'Приход'
                  ? parseStockField(_price.text, widget.item.purchasePrice)!
                  : widget.item.purchasePrice,
              _note.text.trim(),
            ),
          );
        },
        child: const Text('Записать'),
      ),
    ],
  );
}

class StockHistoryDialog extends StatelessWidget {
  const StockHistoryDialog({
    super.key,
    required this.item,
    required this.movements,
  });
  final StockItem item;
  final List<StockMovement> movements;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DashboardAlertDialog(
      width: 560,
      title: Text('История · ${item.name}'),
      content: movements.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Движений пока нет'),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final m in movements)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      m.type == 'Приход'
                          ? Icons.south_west_rounded
                          : Icons.swap_vert_rounded,
                      color: m.type == 'Приход'
                          ? const Color(0xFF63C4A9)
                          : colors.primary,
                    ),
                    title: Text(
                      '${m.type} · ${formatStockNumber(m.quantity)} ${item.unit}',
                    ),
                    subtitle: Text(
                      '${m.date.replaceFirst('T', ' ').split('.').first}${m.note.isEmpty ? '' : ' · ${m.note}'}',
                    ),
                    trailing: m.unitPrice > 0
                        ? Text(formatRubles(m.costAt(m.unitPrice)))
                        : null,
                  ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
