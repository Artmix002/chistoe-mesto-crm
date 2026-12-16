import 'package:flutter/material.dart';
import '../models.dart';
import '../product_sku.dart';
import '../cached_photo.dart';

class ProductImportReview extends StatefulWidget {
  const ProductImportReview({
    super.key,
    required this.items,
    required this.deliveries,
    required this.existing,
    required this.onSave,
    required this.onEdit,
    required this.mediaBaseUrl,
  });
  final List<Product> items, existing;
  final List<Delivery> deliveries;
  final String mediaBaseUrl;
  final Future<void> Function(List<Product>) onSave;
  final Future<void> Function(Product) onEdit;
  @override
  State<ProductImportReview> createState() => _ProductImportReviewState();
}

class _ProductImportReviewState extends State<ProductImportReview> {
  final form = GlobalKey<FormState>();
  late final Set<String> selected;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    selected = widget.items.map((p) => p.id).toSet();
  }

  double? number(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Проверка импорта · ${widget.items.length} товаров'),
    ),
    body: Form(
      key: form,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Checkbox(
                  value: selected.length == widget.items.length
                      ? true
                      : selected.isEmpty
                      ? false
                      : null,
                  tristate: true,
                  onChanged: saving
                      ? null
                      : (_) => setState(() {
                          if (selected.length == widget.items.length) {
                            selected.clear();
                          } else {
                            selected.addAll(widget.items.map((p) => p.id));
                          }
                        }),
                  semanticLabel: 'Выбрать все товары',
                ),
                const Expanded(
                  child: Text(
                    'Проверьте артикулы, количество и закупочную стоимость. Сохранятся только выбранные товары.',
                  ),
                ),
                if (widget.deliveries.isNotEmpty)
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Общая поставка для выбранных',
                      ),
                      items: widget.deliveries
                          .map(
                            (d) => DropdownMenuItem(
                              value: d.id,
                              child: Text(
                                '#${d.number} ${d.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: saving
                          ? null
                          : (v) => setState(() {
                              for (final p in widget.items.where(
                                (p) => selected.contains(p.id),
                              )) {
                                p.deliveryId = v ?? '';
                              }
                            }),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.items.length,
              itemBuilder: (context, index) {
                final p = widget.items[index];
                final enabled = selected.contains(p.id) && !saving;
                return Card(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              value: selected.contains(p.id),
                              onChanged: saving
                                  ? null
                                  : (v) => setState(() {
                                      if (v == true) {
                                        selected.add(p.id);
                                      } else {
                                        selected.remove(p.id);
                                      }
                                    }),
                            ),
                            if (p.photos.isNotEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: CachedPhoto(
                                  url: p.photos.first.startsWith('http')
                                      ? p.photos.first
                                      : '${widget.mediaBaseUrl}${p.photos.first}',
                                  width: 54,
                                  height: 54,
                                ),
                              ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                p.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (p.avitoItemId.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'ID ${p.avitoItemId}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            TextButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      await widget.onEdit(p);
                                      if (mounted) setState(() {});
                                    },
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Все данные'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, c) => Wrap(
                            spacing: 16,
                            runSpacing: 14,
                            children: [
                              SizedBox(
                                width: 130,
                                child: TextFormField(
                                  key: ValueKey('${p.id}:${p.sku}'),
                                  initialValue: p.sku,
                                  enabled: enabled,
                                  decoration: const InputDecoration(
                                    labelText: 'Артикул',
                                  ),
                                  onChanged: (v) => p.sku = v.trim(),
                                  validator: (v) => !enabled
                                      ? null
                                      : (v ?? '').trim().isEmpty
                                      ? 'Укажите артикул'
                                      : [
                                          ...widget.existing,
                                          ...widget.items.where(
                                            (other) =>
                                                other.id != p.id &&
                                                selected.contains(other.id),
                                          ),
                                        ].any(
                                          (other) =>
                                              skuEquals(other.sku, v ?? ''),
                                        )
                                      ? 'Уже существует'
                                      : null,
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: TextFormField(
                                  initialValue: '${p.quantity}',
                                  enabled: enabled,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Количество',
                                  ),
                                  onChanged: (v) => p.quantity = number(v) ?? 0,
                                  validator: (v) {
                                    final n = number(v ?? '');
                                    return !enabled
                                        ? null
                                        : n == null || !n.isFinite || n <= 0
                                        ? 'Больше нуля'
                                        : null;
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 200,
                                child: TextFormField(
                                  initialValue: p.unitCost == null
                                      ? ''
                                      : '${p.unitCost}',
                                  enabled: enabled,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Закупка за штуку, ₽',
                                  ),
                                  onChanged: (v) => p.costPrice = number(v),
                                  validator: (v) {
                                    final n = number(v ?? '');
                                    return !enabled || (v ?? '').trim().isEmpty
                                        ? null
                                        : n == null || !n.isFinite || n < 0
                                        ? 'Проверьте сумму'
                                        : null;
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 260,
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('${p.id}:${p.deliveryId}'),
                                  initialValue: p.deliveryId.isEmpty
                                      ? null
                                      : p.deliveryId,
                                  decoration: const InputDecoration(
                                    labelText: 'Поставка',
                                  ),
                                  items: widget.deliveries
                                      .map(
                                        (d) => DropdownMenuItem(
                                          value: d.id,
                                          child: Text(
                                            '#${d.number} ${d.name}',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: enabled
                                      ? (v) => p.deliveryId = v ?? ''
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text('Сохранить выбранные (${selected.length})'),
                  onPressed: saving || selected.isEmpty
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          setState(() {
                            saving = true;
                            error = null;
                          });
                          try {
                            await widget.onSave(
                              widget.items
                                  .where((p) => selected.contains(p.id))
                                  .toList(),
                            );
                            if (context.mounted) Navigator.pop(context);
                          } catch (e) {
                            if (mounted) {
                              setState(() {
                                saving = false;
                                error = 'Не удалось сохранить: $e';
                              });
                            }
                          }
                        },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
