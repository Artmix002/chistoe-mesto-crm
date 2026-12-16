import 'dashboard_dialog.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../product_operations.dart';

class ProductOperationsDialog extends StatefulWidget {
  const ProductOperationsDialog({
    super.key,
    required this.products,
    required this.onUndo,
    this.deliveryId = '',
  });
  final List<Product> products;
  final String deliveryId;
  final Future<void> Function(Map<String, dynamic>) onUndo;
  @override
  State<ProductOperationsDialog> createState() =>
      _ProductOperationsDialogState();
}

class _ProductOperationsDialogState extends State<ProductOperationsDialog> {
  String? busy, error;
  @override
  Widget build(BuildContext context) {
    final records = productOperations(widget.products)
        .where(
          (e) =>
              widget.deliveryId.isEmpty || e['deliveryId'] == widget.deliveryId,
        )
        .toList();
    return DashboardAlertDialog(
      title: const Text('История операций и отмена'),
      content: SizedBox(
        width: 800,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Здесь сохраняются новые ручные операции. Отмена восстанавливает количество и продажи. Более поздние изменения защищены от перезаписи.',
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: records.isEmpty
                  ? const Center(child: Text('Новых операций пока нет'))
                  : ListView.builder(
                      itemCount: records.length,
                      itemBuilder: (context, i) {
                        final op = records[i];
                        final block = productUndoBlock(widget.products, op);
                        final d = DateTime.tryParse('${op['at']}')?.toLocal();
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            op['undoneAt'] != null
                                ? Icons.check
                                : Icons.history,
                          ),
                          title: Text('${op['label']} · ${op['sku']}'),
                          subtitle: Text(
                            '${d == null ? '' : '${d.day}.${d.month}.${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}'}${block == null ? '' : '\n$block'}',
                          ),
                          trailing: TextButton(
                            onPressed: block != null || busy != null
                                ? null
                                : () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => DashboardAlertDialog(
                                        title: const Text('Отменить операцию?'),
                                        content: Text(
                                          '${op['label']} · ${op['sku']}\nВосстановятся количество, статусы и записи продаж до операции.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: const Text('Оставить'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: const Text(
                                              'Отменить операцию',
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed != true || !mounted) return;
                                    setState(() {
                                      busy = '${op['id']}';
                                      error = null;
                                    });
                                    try {
                                      await widget.onUndo(op);
                                    } catch (e) {
                                      if (mounted) setState(() => error = '$e');
                                    } finally {
                                      if (mounted) setState(() => busy = null);
                                    }
                                  },
                            child: Text(
                              busy == op['id']
                                  ? 'Отменяю…'
                                  : op['undoneAt'] != null
                                  ? 'Отменена'
                                  : 'Отменить',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy != null ? null : () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
