import 'package:flutter/material.dart';

import '../deal_logic.dart';
import '../finance.dart' show formatRubles;
import 'dashboard_glass.dart';
import 'deals_design.dart';

class DealsKanbanBoard extends StatelessWidget {
  const DealsKanbanBoard({
    super.key,
    required this.rows,
    required this.canEdit,
    required this.onShowTable,
    required this.onAddDeal,
    required this.onOpenDeal,
    this.showToolbar = true,
    this.onStage,
    this.onOpenFrom,
  });

  static const statuses = [
    'Новый лид',
    'Написал',
    'Записан',
    'В работе',
    'Выполнен',
    'Отказался',
    'Не приехал',
  ];

  final Iterable<List<String>> rows;
  final bool canEdit, showToolbar;
  final VoidCallback onShowTable, onAddDeal;
  final ValueChanged<List<String>> onOpenDeal;
  final void Function(List<String>, String, Rect)? onStage;
  final void Function(List<String>, Rect)? onOpenFrom;
  Widget _item(List<String> row, String status, double width) {
    return Builder(
      builder: (ctx) {
        void open() {
          final box = ctx.findRenderObject() as RenderBox;
          if (onOpenFrom == null) {
            onOpenDeal(row);
            return;
          }
          onOpenFrom!(row, box.localToGlobal(Offset.zero) & box.size);
        }

        final card = _DealCard(
          row: row,
          status: status,
          onTap: canEdit ? open : null,
        );
        if (!canEdit || onStage == null) return card;
        return LongPressDraggable<List<String>>(
          data: row,
          delay: const Duration(milliseconds: 230),
          childWhenDragging: Opacity(opacity: .25, child: card),
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: width - 20,
              child: DashboardGlass(
                surface: Theme.of(ctx).colorScheme.surface,
                border: dealStatusColor(status),
                tintOpacity: .88,
                child: _DealCard(row: row, status: status),
              ),
            ),
          ),
          child: DashboardReveal(key: ObjectKey(row), distance: 8, child: card),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final grouped = <String, List<List<String>>>{
      for (final status in statuses) status: [],
    };
    for (final row in rows) {
      final status = row.length > 16 && grouped.containsKey(row[16])
          ? row[16]
          : statuses.first;
      grouped[status]!.add(row);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showToolbar) ...[
          Wrap(
            spacing: 8,
            children: [
              TextButton(onPressed: onShowTable, child: const Text('Таблица')),
              DealsControl(
                onPressed: canEdit ? onAddDeal : null,
                child: const Text('Новая сделка'),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final columnWidth = ((constraints.maxWidth / statuses.length) - 12)
                .clamp(164.0, 248.0);
            return SizedBox(
              height: 490,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, status) in statuses.indexed)
                      DashboardReveal(
                        delay: (index * .035).clamp(0, .25),
                        distance: 9,
                        child: DragTarget<List<String>>(
                          onWillAcceptWithDetails: (d) =>
                              canEdit &&
                              onStage != null &&
                              rows.contains(d.data) &&
                              !grouped[status]!.contains(d.data),
                          onAcceptWithDetails: (d) => onStage!(
                            d.data,
                            status,
                            d.offset & Size(columnWidth - 20, 110),
                          ),
                          builder: (context, hover, _) => AnimatedContainer(
                            duration: dashboardReduceMotion(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 170),
                            width: columnWidth,
                            margin: const EdgeInsets.only(right: 12),
                            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                            decoration: BoxDecoration(
                              color: hover.isEmpty
                                  ? colors.onSurface.withValues(alpha: .035)
                                  : dealStatusColor(
                                      status,
                                    ).withValues(alpha: .17),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: colors.onSurface.withValues(alpha: .12),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: dealStatusColor(status),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        status,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${grouped[status]!.length}',
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Divider(
                                  height: 1,
                                  color: dealStatusColor(
                                    status,
                                  ).withValues(alpha: .45),
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: grouped[status]!.isEmpty
                                      ? Center(
                                          child: Text(
                                            'Нет сделок',
                                            style: TextStyle(
                                              color: colors.onSurfaceVariant,
                                              fontSize: 12,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          itemCount: grouped[status]!.length,
                                          itemBuilder: (context, i) => _item(
                                            grouped[status]![i],
                                            status,
                                            columnWidth,
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _DealCard extends StatefulWidget {
  const _DealCard({required this.row, required this.status, this.onTap});
  final List<String> row;
  final String status;
  final VoidCallback? onTap;

  @override
  State<_DealCard> createState() => _DealCardState();
}

class _DealCardState extends State<_DealCard> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    String value(int i) => i < widget.row.length ? widget.row[i].trim() : '';
    final title = value(17).isNotEmpty
        ? value(17)
        : value(1).isNotEmpty
        ? value(1)
        : 'Без имени';
    final amount = value(5);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MouseRegion(
        onEnter: (_) => setState(() => hover = true),
        onExit: (_) => setState(() => hover = false),
        child: AnimatedContainer(
          duration: dashboardReduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: colors.onSurface.withValues(alpha: hover ? .10 : .055),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: (hover ? dealStatusColor(widget.status) : colors.onSurface)
                  .withValues(alpha: hover ? .48 : .12),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (value(3).isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        value(3),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (value(0).isNotEmpty)
                          Text(
                            value(0),
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        if (amount.isNotEmpty)
                          Text(
                            formatRubles(parseLocalizedNumber(amount)),
                            style: TextStyle(
                              color: dealStatusColor(widget.status),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
