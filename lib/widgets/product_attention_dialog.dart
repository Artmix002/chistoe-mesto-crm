import 'dashboard_dialog.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../product_issues.dart';

class ProductAttentionDialog extends StatefulWidget {
  const ProductAttentionDialog({
    super.key,
    required this.products,
    required this.onOpen,
    required this.onEdit,
    required this.onReconcile,
    required this.onAvito,
    required this.canEdit,
  });
  final List<Product> products;
  final ValueChanged<Product> onOpen, onEdit;
  final VoidCallback onReconcile, onAvito;
  final bool canEdit;
  @override
  State<ProductAttentionDialog> createState() => _ProductAttentionDialogState();
}

class _ProductAttentionDialogState extends State<ProductAttentionDialog> {
  String kind = 'all';
  static const labels = {
    'all': 'Все',
    'quantity': 'Количество',
    'cost': 'Закупка',
    'link': 'Связь',
    'stock': 'Остатки Авито',
    'expenses': 'Расходы',
  };
  @override
  Widget build(BuildContext context) {
    final issues = productIssues(widget.products);
    final visible = issues
        .where((e) => kind == 'all' || e.kind == kind)
        .toList();
    return DashboardAlertDialog(
      title: Text('Требуют внимания · ${issues.length}'),
      content: SizedBox(
        width: 860,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in labels.entries)
                  ChoiceChip(
                    label: Text(
                      '${entry.value} (${entry.key == 'all' ? issues.length : issues.where((e) => e.kind == entry.key).length})',
                    ),
                    selected: kind == entry.key,
                    onSelected: (_) => setState(() => kind = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('Проблем в этой группе нет'))
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final issue = visible[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.info_outline),
                          title: Text(
                            '${issue.product.sku} · ${issue.product.name}',
                          ),
                          subtitle: Text(issue.reason),
                          onTap: () {
                            Navigator.pop(context);
                            widget.onOpen(issue.product);
                          },
                          trailing: TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                              if (issue.kind == 'quantity') {
                                widget.canEdit
                                    ? widget.onReconcile()
                                    : widget.onOpen(issue.product);
                              } else if (issue.kind == 'cost' ||
                                  issue.kind == 'link') {
                                widget.canEdit
                                    ? widget.onEdit(issue.product)
                                    : widget.onOpen(issue.product);
                              } else {
                                widget.onAvito();
                              }
                            },
                            child: Text(issue.action),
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
