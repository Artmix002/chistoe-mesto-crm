import 'package:flutter/material.dart';

import '../finance.dart' show DealPerformanceMetric, formatRubles;
import 'dashboard_stat_card.dart';
import 'dashboard_glass.dart';

class OverviewMetric {
  const OverviewMetric({
    required this.title,
    required this.value,
    required this.icon,
    this.accentColor,
    this.amount,
    this.subtitle,
    this.onTap,
  });

  final String title;
  final String value;
  final double? amount;
  final IconData icon;
  final Color? accentColor;
  final String? subtitle;
  final VoidCallback? onTap;
}

class OverviewDashboard extends StatelessWidget {
  const OverviewDashboard({
    super.key,
    required this.metrics,
    required this.loading,
    required this.surfaceColor,
    required this.borderColor,
    required this.mainTextColor,
    required this.mutedTextColor,
    this.workspace,
    this.onNewAppointment,
    this.onNewDeal,
    this.chart,
    this.services,
    this.insights,
    this.onSearch,
    this.order = const ['metrics', 'chart', 'services', 'insights'],
    this.compact = const {},
    this.onLayout,
    this.onOpenBusinessAccount,
    this.businessBalance,
  });

  final List<String> order;
  final Set<String> compact;
  final void Function(List<String>, Set<String>)? onLayout;
  final List<OverviewMetric> metrics;
  final bool loading;
  final Color surfaceColor;
  final Color borderColor;
  final Color mainTextColor;
  final Color mutedTextColor;
  final Widget? workspace;
  final VoidCallback? onNewAppointment;
  final VoidCallback? onNewDeal;
  final Widget? chart;
  final Widget? services;
  final Widget? insights;
  final VoidCallback? onSearch;
  final VoidCallback? onOpenBusinessAccount;
  final double? businessBalance;

  @override
  Widget build(BuildContext context) {
    Widget card(OverviewMetric metric) => DashboardStatCard(
      title: metric.title,
      value: metric.value,
      amount: metric.amount,
      icon: metric.icon,
      surfaceColor: surfaceColor,
      borderColor: borderColor,
      mainTextColor: mainTextColor,
      mutedTextColor: mutedTextColor,
      accentColor: metric.accentColor,
      subtitle: metric.subtitle,
      onTap: metric.onTap,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = width < 600 ? 8.0 : 12.0;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final split = width >= 990 * scale && workspace != null;
        final workspaceWidth = split
            ? (width * .255).clamp(280.0, 340.0)
            : width;
        final analyticsWidth = split ? width - workspaceWidth - 16 : width;
        final columns =
            analyticsWidth >= 650 * scale &&
                !(compact.contains("metrics") && analyticsWidth >= 760 * scale)
            ? 4
            : analyticsWidth >= 310 * scale
            ? 2
            : 1;
        final actionCount =
            (onNewAppointment == null ? 0 : 1) + (onNewDeal == null ? 0 : 1);
        final pairedActions =
            !split && actionCount == 2 && width >= 328 * scale;
        final actionWidth = split
            ? workspaceWidth - 32
            : pairedActions
            ? (width - gap) / 2
            : width;
        final accent = Theme.of(context).colorScheme.primary;
        final buttonStyle =
            FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: mainTextColor,
              overlayColor: accent,
              elevation: 0,
              shadowColor: Colors.transparent,
              minimumSize: Size(0, split ? 52 : 64),
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: split ? 8 : 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: TextStyle(
                fontSize: actionWidth >= 224 ? 16 : 14,
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => BorderSide(
                  color: states.contains(WidgetState.focused)
                      ? accent
                      : borderColor.withValues(alpha: .55),
                ),
              ),
            );
        Widget action(
          String label,
          VoidCallback onPressed, {
          double delay = 0,
        }) => SizedBox(
          width: actionWidth,
          child: DashboardReveal(
            delay: delay,
            distance: 7,
            child: DashboardPressMotion(
              builder: (states) => DashboardGlass(
                padding: EdgeInsets.zero,
                surface: surfaceColor,
                border: borderColor,
                cornerRadius: 14,
                child: FilledButton(
                  statesController: states,
                  onPressed: onPressed,
                  style: buttonStyle,
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(child: Text(label)),
                      if (actionWidth >= 224 * scale)
                        Icon(Icons.add, size: 18, color: mutedTextColor),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final actions = Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            if (onNewAppointment != null)
              action('Новая запись', onNewAppointment!),
            if (onNewDeal != null)
              action('Новая сделка', onNewDeal!, delay: .16),
          ],
        );
        final analytics = _DashboardLayout(
          order: order,
          compact: compact,
          onLayout: onLayout,
          onSearch: onSearch,
          width: analyticsWidth,
          scale: scale,
          blocks: {
            'metrics': Column(
              children: [
                for (
                  var start = 0;
                  start < metrics.length;
                  start += columns
                ) ...[
                  if (start > 0) SizedBox(height: gap),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        for (
                          var index = start;
                          index < start + columns;
                          index++
                        )
                          Expanded(
                            child: index < metrics.length
                                ? DashboardReveal(
                                    delay: .04 + .065 * (index % 4),
                                    distance: 12,
                                    child: card(metrics[index]),
                                  )
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            if (chart != null) 'chart': chart!,
            if (services != null) 'services': services!,
            if (insights != null) 'insights': insights!,
          },
        );

        final operations = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (split && actionCount > 0)
              DashboardReveal(
                delay: .22,
                child: DashboardGlass(
                  padding: const EdgeInsets.all(12),
                  surface: surfaceColor,
                  border: borderColor,
                  child: actions,
                ),
              ),
            if (workspace != null)
              DashboardReveal(delay: .22, child: workspace!),
            if (loading || businessBalance != null) ...[
              const Divider(height: 1),
              if (businessBalance != null)
                DashboardGlass(
                  padding: EdgeInsets.zero,
                  surface: surfaceColor,
                  border: borderColor,
                  cornerRadius: 14,
                  animateHighlights: false,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onOpenBusinessAccount,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          spacing: 10,
                          children: [
                            Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 20,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            Expanded(
                              child: Text(
                                'Бизнес-счёт',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            Text(
                              formatRubles(businessBalance!),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (loading) const GlassSkeleton(),
            ],
          ],
        );
        if (split) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(child: analytics),
              SizedBox(width: workspaceWidth, child: operations),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (actionCount > 0) actions,
            analytics,
            if (workspace != null || loading || businessBalance != null)
              operations,
          ],
        );
      },
    );
  }
}

class OverviewServiceRevenue extends StatelessWidget {
  const OverviewServiceRevenue({
    super.key,
    required this.services,
    required this.surfaceColor,
    required this.borderColor,
  });

  final List<MapEntry<String, DealPerformanceMetric>> services;
  final Color surfaceColor, borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DashboardGlass(
      padding: const EdgeInsets.all(16),
      surface: surfaceColor,
      border: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text('Выручка по услугам', style: theme.textTheme.titleMedium),
          for (final (index, service) in services.indexed)
            Column(
              spacing: 6,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        service.key,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      formatRubles(service.value.revenue),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                ExcludeSemantics(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: service.value.revenue / services.first.value.revenue,
                    ),
                    duration: dashboardReduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 720),
                    curve: Interval(.12 * index, 1, curve: Curves.easeOutCubic),
                    builder: (context, amount, _) => LinearProgressIndicator(
                      value: amount,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(4),
                      color: colors.primary.withValues(
                        alpha: index == 0 ? 1 : .58,
                      ),
                      backgroundColor: colors.primary.withValues(alpha: .10),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class OverviewPeriodPicker extends StatelessWidget {
  const OverviewPeriodPicker({
    super.key,
    required this.selected,
    required this.options,
    required this.onChanged,
    this.dateRange,
  });

  final String selected;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final String? dateRange;

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final anchor = origin & box.size;
    final reduce = dashboardReduceMotion(context);
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть выбор периода',
      barrierColor: Colors.transparent,
      transitionDuration: reduce
          ? Duration.zero
          : const Duration(milliseconds: 320),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final media = MediaQuery.of(dialogContext);
        final width = (media.size.width - 24).clamp(0.0, 300.0);
        final left = (anchor.right - width).clamp(
          12.0,
          (media.size.width - width - 12).clamp(12.0, double.infinity),
        );
        final below =
            media.size.height - media.padding.bottom - anchor.bottom - 12;
        final above = anchor.top - media.padding.top - 12;
        final openBelow = below >= 180 || below >= above;
        final maxHeight = (openBelow ? below : above).clamp(
          0.0,
          media.size.height,
        );
        final colors = Theme.of(dialogContext).colorScheme;
        return Stack(
          children: [
            Positioned(
              left: left,
              top: openBelow ? anchor.bottom + 6 : null,
              bottom: openBelow ? null : media.size.height - anchor.top + 6,
              width: width,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: DashboardGlass(
                  surface: colors.surface,
                  border: colors.outlineVariant,
                  tintOpacity: .88,
                  cornerRadius: 22,
                  padding: const EdgeInsets.all(8),
                  child: Material(
                    color: Colors.transparent,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                            child: Text(
                              'Период данных',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          for (final (index, option) in options.indexed)
                            _PeriodOption(
                              label: _periodLabel(option),
                              selected: option == selected,
                              icon: option == 'Диапазон'
                                  ? Icons.date_range_outlined
                                  : option == 'Все время'
                                  ? Icons.all_inclusive_rounded
                                  : Icons.calendar_month_outlined,
                              delay: (index * .035).clamp(0.0, .35),
                              onTap: () =>
                                  Navigator.of(dialogContext).pop(option),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: anchor.top < MediaQuery.sizeOf(context).height / 2
                ? Alignment.topRight
                : Alignment.bottomRight,
            scale: Tween(begin: .91, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
    if (result != null && context.mounted) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconOnly =
            constraints.maxWidth <
            112 * MediaQuery.textScalerOf(context).scale(14) / 14;
        return Builder(
          builder: (buttonContext) => Tooltip(
            message: 'Выбрать период · ${dateRange ?? selected}',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _open(buttonContext),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: .55,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      if (!iconOnly) ...[
                        Flexible(
                          child: Text(
                            constraints.maxWidth <= 160 &&
                                    selected == 'Текущий месяц'
                                ? 'Этот месяц'
                                : _periodLabel(selected),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static String _periodLabel(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
    if (match == null) return value == 'Диапазон' ? 'Выбрать даты' : value;
    final month = int.tryParse(match.group(2)!);
    const months = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];
    if (month == null || month < 1 || month > 12) return value;
    return '${months[month - 1]} ${match.group(1)}';
  }
}

class _PeriodOption extends StatelessWidget {
  const _PeriodOption({
    required this.label,
    required this.selected,
    required this.icon,
    required this.delay,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final IconData icon;
  final double delay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: dashboardReduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 360),
      curve: Interval(delay, 1, curve: Curves.easeOutCubic),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: dashboardReduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: selected
                  ? colors.primary.withValues(alpha: .14)
                  : Colors.transparent,
              border: Border.all(
                color: selected
                    ? colors.primary.withValues(alpha: .30)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, color: colors.primary, size: 19),
              ],
            ),
          ),
        ),
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - value)),
          child: child,
        ),
      ),
    );
  }
}

class _DashboardLayout extends StatefulWidget {
  const _DashboardLayout({
    required this.order,
    required this.compact,
    required this.onLayout,
    required this.onSearch,
    required this.blocks,
    required this.width,
    required this.scale,
  });
  final List<String> order;
  final Set<String> compact;
  final void Function(List<String>, Set<String>)? onLayout;
  final VoidCallback? onSearch;
  final Map<String, Widget> blocks;
  final double width, scale;
  @override
  State<_DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<_DashboardLayout> {
  bool editing = false;
  static const labels = {
    'metrics': 'Показатели',
    'chart': 'График',
    'services': 'Услуги',
    'insights': 'Аналитика',
  };
  @override
  Widget build(BuildContext context) {
    final wide = widget.width >= 760 * widget.scale;
    final duration = dashboardReduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final order = widget.order.where(widget.blocks.containsKey).toList();
    Widget block(String id) {
      final narrow = widget.compact.contains(id);
      final content = DashboardReveal(
        delay: .055 * order.indexOf(id),
        distance: 10,
        child: widget.blocks[id]!,
      );
      return DragTarget<String>(
        key: ValueKey(id),
        onWillAcceptWithDetails: (d) =>
            editing && order.contains(d.data) && d.data != id,
        onAcceptWithDetails: (d) {
          final next = widget.order.toList();
          final index = next.indexOf(id);
          next.remove(d.data);
          next.insert(index, d.data);
          widget.onLayout!(next, widget.compact);
        },
        builder: (context, hover, _) => AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          width: narrow && wide ? (widget.width - 12) / 2 : widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: hover.isEmpty
                ? Colors.transparent
                : Theme.of(context).colorScheme.primary.withValues(alpha: .2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (editing)
                Row(
                  children: [
                    Expanded(
                      child: Draggable<String>(
                        data: id,
                        feedback: Material(
                          elevation: 8,
                          borderRadius: BorderRadius.circular(18),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(labels[id]!),
                          ),
                        ),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Row(
                            children: [
                              const Icon(Icons.drag_indicator),
                              Expanded(child: Text(labels[id]!)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (wide)
                      IconButton(
                        tooltip: narrow
                            ? 'На всю ширину'
                            : 'На половину ширины',
                        icon: Icon(
                          narrow ? Icons.open_in_full : Icons.close_fullscreen,
                        ),
                        onPressed: () {
                          final next = widget.compact.toSet();
                          if (!next.remove(id)) next.add(id);
                          widget.onLayout!(widget.order, next);
                        },
                      ),
                  ],
                ),
              content,
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onSearch != null || widget.onLayout != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.onSearch != null)
                Flexible(
                  child: TextButton.icon(
                    onPressed: widget.onSearch,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Поиск по CRM'),
                  ),
                ),
              if (widget.onLayout != null)
                IconButton(
                  tooltip: editing ? 'Готово' : 'Настроить дашборд',
                  onPressed: () => setState(() => editing = !editing),
                  icon: Icon(
                    editing ? Icons.check : Icons.dashboard_customize_outlined,
                  ),
                ),
            ],
          ),
        Wrap(spacing: 12, runSpacing: 12, children: order.map(block).toList()),
      ],
    );
  }
}
