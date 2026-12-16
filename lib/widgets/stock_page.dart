import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../deal_logic.dart';
import '../finance.dart' show formatRubles, parseCrmDate;
import '../models.dart';
import '../stock_numbers.dart';
import 'dashboard_glass.dart';
import 'glass_popup.dart';

/// Independent warehouse workspace. All changes are delegated to the owner.
class StockPage extends StatefulWidget {
  const StockPage({
    super.key,
    required this.items,
    required this.movementCount,
    required this.query,
    required this.page,
    required this.pageSize,
    required this.canEdit,
    required this.onAdd,
    required this.onSearchChanged,
    required this.onPageChanged,
    required this.onEdit,
    required this.onMovement,
    required this.onShowMovements,
    required this.onDelete,
    this.categories = const [],
    this.categoryFilter = '',
    this.onCategoryChanged,
    this.totalValue = 0,
    this.lowStockCount = 0,
    this.movements = const [],
  });

  final List<StockItem> items;
  final int Function(StockItem) movementCount;
  final String query, categoryFilter;
  final int page, pageSize, lowStockCount;
  final bool canEdit;
  final VoidCallback onAdd;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<StockItem> onEdit, onMovement, onShowMovements;
  final Future<void> Function(StockItem) onDelete;
  final List<String> categories;
  final ValueChanged<String>? onCategoryChanged;
  final double totalValue;
  final List<StockMovement> movements;

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  late final _search = TextEditingController(text: widget.query);
  bool _onlyLow = false;
  int _days = 14;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final query = widget.query.trim().toLowerCase();
    final filtered =
        widget.items.where((item) {
          return (!_onlyLow || item.quantity <= item.minQuantity) &&
              (widget.categoryFilter.isEmpty ||
                  item.category == widget.categoryFilter) &&
              (query.isEmpty ||
                  '${item.name} ${item.supplier} ${item.category}'
                      .toLowerCase()
                      .contains(query));
        }).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final pagination = paginateDeals(
      filtered,
      requestedPage: widget.page,
      pageSize: widget.pageSize,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final cards = [
          _StockMetric(
            'Позиции',
            widget.items.length.toDouble(),
            Icons.inventory_2_outlined,
            colors.primary,
          ),
          _StockMetric(
            'Низкий остаток',
            widget.lowStockCount.toDouble(),
            Icons.warning_amber_rounded,
            const Color(0xFFF4A95F),
          ),
          _StockMetric(
            'Стоимость остатков',
            widget.totalValue,
            Icons.account_balance_wallet_outlined,
            const Color(0xFF68C5AE),
            money: true,
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < cards.length; i++)
                  SizedBox(
                    width: (constraints.maxWidth - 24) / 3 >= 170
                        ? (constraints.maxWidth - 24) / 3
                        : constraints.maxWidth,
                    child: DashboardReveal(
                      delay: i * .06,
                      distance: 10,
                      child: cards[i],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            DashboardReveal(
              delay: .08,
              distance: 10,
              child: DashboardGlass(
                surface: colors.surface,
                border: colors.outlineVariant,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Движение остатков',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Builder(
                          builder: (anchor) => DashboardPressMotion(
                            builder: (states) => OutlinedButton.icon(
                              statesController: states,
                              icon: const Icon(
                                Icons.expand_more_rounded,
                                size: 18,
                              ),
                              label: Text('$_days дн.'),
                              onPressed: () async {
                                final value = await showGlassPopup<int>(
                                  anchor,
                                  title: 'Период',
                                  selected: _days,
                                  options: const [
                                    GlassPopupOption(7, '7 дней'),
                                    GlassPopupOption(14, '14 дней'),
                                    GlassPopupOption(30, '30 дней'),
                                  ],
                                );
                                if (value != null && mounted) {
                                  setState(() => _days = value);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Количество операций по дням',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    _MovementChart(movements: widget.movements, days: _days),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Остатки',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                DashboardPressMotion(
                  builder: (states) => FilledButton.icon(
                    statesController: states,
                    onPressed: widget.canEdit ? widget.onAdd : null,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Добавить'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: wide ? 320 : math.min(constraints.maxWidth, 320),
                  child: TextField(
                    controller: _search,
                    onChanged: widget.onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Поиск по складу',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: colors.onSurface.withValues(alpha: .045),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
                if (widget.onCategoryChanged != null)
                  Builder(
                    builder: (anchor) => OutlinedButton.icon(
                      icon: const Icon(Icons.category_outlined, size: 18),
                      label: Text(
                        widget.categoryFilter.isEmpty
                            ? 'Категории'
                            : widget.categoryFilter,
                      ),
                      onPressed: () async {
                        final value = await showGlassPopup<String>(
                          anchor,
                          title: 'Категория',
                          selected: widget.categoryFilter,
                          options: [
                            const GlassPopupOption('', 'Все категории'),
                            for (final c in widget.categories)
                              GlassPopupOption(c, c),
                          ],
                        );
                        if (value != null) widget.onCategoryChanged!(value);
                      },
                    ),
                  ),
                FilterChip(
                  label: const Text('Низкий остаток'),
                  selected: _onlyLow,
                  onSelected: (value) {
                    setState(() => _onlyLow = value);
                    widget.onPageChanged(0);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Column(
                  children: [
                    Icon(
                      widget.items.isEmpty
                          ? Icons.inventory_2_outlined
                          : Icons.search_off_rounded,
                      size: 36,
                      color: muted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.items.isEmpty
                          ? 'Склад пока пуст'
                          : 'Позиции не найдены',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.items.isEmpty
                          ? 'Добавьте первую позицию для учёта остатков.'
                          : 'Измените поиск или фильтры.',
                      style: TextStyle(color: muted),
                    ),
                  ],
                ),
              )
            else
              DashboardGlass(
                surface: colors.surface,
                border: colors.outlineVariant,
                child: Column(
                  children: [
                    for (final (index, item) in pagination.items.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          color: colors.onSurface.withValues(alpha: .1),
                        ),
                      DashboardReveal(
                        delay: math.min(index * .025, .35),
                        distance: 6,
                        child: _StockRow(
                          item: item,
                          count: widget.movementCount(item),
                          canEdit: widget.canEdit,
                          onEdit: () => widget.onEdit(item),
                          onMovement: () => widget.onMovement(item),
                          onHistory: () => widget.onShowMovements(item),
                          onDelete: () => unawaited(widget.onDelete(item)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (pagination.pageCount > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Предыдущая страница',
                    onPressed: pagination.hasPrevious
                        ? () => widget.onPageChanged(pagination.page - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${pagination.page + 1} из ${pagination.pageCount}'),
                  IconButton(
                    tooltip: 'Следующая страница',
                    onPressed: pagination.hasNext
                        ? () => widget.onPageChanged(pagination.page + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _StockMetric extends StatelessWidget {
  const _StockMetric(
    this.title,
    this.value,
    this.icon,
    this.color, {
    this.money = false,
  });
  final String title;
  final double value;
  final bool money;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DashboardGlass(
      surface: scheme.surface,
      border: scheme.outlineVariant,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Semantics(
                  label: money ? formatRubles(value) : formatStockNumber(value),
                  child: ExcludeSemantics(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: value),
                      duration: dashboardReduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 560),
                      curve: Curves.easeOutCubic,
                      builder: (context, amount, _) => Text(
                        money
                            ? formatRubles(amount)
                            : formatStockNumber(amount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StockRow extends StatefulWidget {
  const _StockRow({
    required this.item,
    required this.count,
    required this.canEdit,
    required this.onEdit,
    required this.onMovement,
    required this.onHistory,
    required this.onDelete,
  });
  final StockItem item;
  final int count;
  final bool canEdit;
  final VoidCallback onEdit, onMovement, onHistory, onDelete;
  @override
  State<_StockRow> createState() => _StockRowState();
}

class _StockRowState extends State<_StockRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final item = widget.item;
    final low = item.quantity <= item.minQuantity;
    final accent = low ? const Color(0xFFE9A055) : const Color(0xFF64BDA5);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: dashboardReduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        color: colors.onSurface.withValues(alpha: _hovered ? .065 : 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(Icons.inventory_2_outlined, size: 20, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.category} · ${formatStockNumber(item.quantity)} ${item.unit} · ${formatRubles(item.purchasePrice)}/ед.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (low)
                    Text(
                      'Пополнить',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  Text(
                    'движений: ${widget.count}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Builder(
              builder: (anchor) => IconButton(
                tooltip: 'Действия с позицией',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: () async {
                  final choice = await showGlassPopup<String>(
                    anchor,
                    options: [
                      if (widget.canEdit)
                        const GlassPopupOption(
                          'movement',
                          'Движение',
                          icon: Icons.swap_vert_rounded,
                        ),
                      const GlassPopupOption(
                        'history',
                        'История',
                        icon: Icons.history_rounded,
                      ),
                      if (widget.canEdit) ...[
                        const GlassPopupOption(
                          'edit',
                          'Изменить',
                          icon: Icons.edit_outlined,
                        ),
                        const GlassPopupOption(
                          'delete',
                          'Удалить',
                          icon: Icons.delete_outline,
                          dividerBefore: true,
                        ),
                      ],
                    ],
                  );
                  switch (choice) {
                    case 'movement':
                      widget.onMovement();
                    case 'history':
                      widget.onHistory();
                    case 'edit':
                      widget.onEdit();
                    case 'delete':
                      widget.onDelete();
                  }
                },
              ),
            ),
            if (widget.canEdit)
              IconButton(
                tooltip: 'Движение',
                onPressed: widget.onMovement,
                icon: const Icon(Icons.swap_vert_rounded),
              ),
          ],
        ),
      ),
    );
  }
}

class _MovementChart extends StatefulWidget {
  const _MovementChart({required this.movements, required this.days});
  final List<StockMovement> movements;
  final int days;
  @override
  State<_MovementChart> createState() => _MovementChartState();
}

class _MovementChartState extends State<_MovementChart> {
  int? selected;
  @override
  void didUpdateWidget(covariant _MovementChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.days != widget.days) selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - widget.days + 1);
    final incoming = List<double>.filled(widget.days, 0);
    final outgoing = List<double>.filled(widget.days, 0);
    for (final movement in widget.movements) {
      final date = parseCrmDate(movement.date);
      if (date == null) continue;
      final index = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
      if (index < 0 || index >= widget.days) continue;
      if (movement.type == 'Приход') incoming[index]++;
      if (movement.type == 'Расход' || movement.type == 'Списание') {
        outgoing[index]++;
      }
    }
    const inColor = Color(0xFF63C4A9), outColor = Color(0xFFF3AA70);
    final colors = Theme.of(context).colorScheme;
    final reduce = dashboardReduceMotion(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          children: [
            _Legend('Приход', inColor),
            _Legend('Расход и списание', outColor),
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          label: 'График количества приходов и расходов за ${widget.days} дней',
          child: LayoutBuilder(
            builder: (context, constraints) {
              void select(Offset position) {
                final i =
                    ((position.dx - 12) /
                            math.max(1, constraints.maxWidth - 24) *
                            (widget.days - 1))
                        .round()
                        .clamp(0, widget.days - 1);
                if (i != selected) setState(() => selected = i);
              }

              return MouseRegion(
                onHover: (e) => select(e.localPosition),
                onExit: (_) => setState(() => selected = null),
                child: GestureDetector(
                  onTapDown: (e) => select(e.localPosition),
                  onPanUpdate: (e) => select(e.localPosition),
                  child: SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(widget.days),
                      tween: Tween(begin: reduce ? 1 : 0, end: 1),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (_, progress, _) => CustomPaint(
                        painter: _MovementPainter(
                          incoming,
                          outgoing,
                          selected,
                          progress,
                          colors.onSurface,
                          inColor,
                          outColor,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${start.day}.${start.month.toString().padLeft(2, '0')}',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
            if (selected != null)
              Flexible(
                child: Text(
                  '${start.add(Duration(days: selected!)).day} · приход ${incoming[selected!].toInt()} · расход ${outgoing[selected!].toInt()}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            Text(
              '${now.day}.${now.month.toString().padLeft(2, '0')}',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );
}

class _MovementPainter extends CustomPainter {
  const _MovementPainter(
    this.incoming,
    this.outgoing,
    this.selected,
    this.progress,
    this.ink,
    this.inColor,
    this.outColor,
  );
  final List<double> incoming, outgoing;
  final int? selected;
  final double progress;
  final Color ink, inColor, outColor;
  @override
  void paint(Canvas canvas, Size size) {
    final maxValue = math.max(1.0, [...incoming, ...outgoing].reduce(math.max));
    const pad = 12.0;
    final height = size.height - 16;
    final width = math.max(1.0, size.width - pad * 2);
    for (var i = 0; i <= 3; i++) {
      final y = 8 + height * i / 3;
      canvas.drawLine(
        Offset(pad, y),
        Offset(pad + width, y),
        Paint()..color = ink.withValues(alpha: .10),
      );
    }
    Offset point(int i, double value) => Offset(
      pad + width * i / (incoming.length - 1),
      8 + height * (1 - value / maxValue * progress),
    );
    void series(List<double> values, Color color) {
      final path = Path()
        ..moveTo(point(0, values[0]).dx, point(0, values[0]).dy);
      for (var i = 1; i < values.length; i++) {
        final a = point(i - 1, values[i - 1]), b = point(i, values[i]);
        final mid = (a.dx + b.dx) / 2;
        path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
      }
      final fill = Path.from(path)
        ..lineTo(pad + width, 8 + height)
        ..lineTo(pad, 8 + height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .22),
              color.withValues(alpha: .015),
            ],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }

    series(incoming, inColor);
    series(outgoing, outColor);
    if (selected != null && selected! < incoming.length) {
      final x = point(selected!, 0).dx;
      canvas.drawLine(
        Offset(x, 8),
        Offset(x, 8 + height),
        Paint()..color = ink.withValues(alpha: .35),
      );
      canvas.drawCircle(
        point(selected!, incoming[selected!]),
        4,
        Paint()..color = inColor,
      );
      canvas.drawCircle(
        point(selected!, outgoing[selected!]),
        4,
        Paint()..color = outColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MovementPainter old) => true;
}
