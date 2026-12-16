import 'package:flutter/material.dart';

import 'dashboard_glass.dart';
import 'glass_popup.dart';

Color dealStatusColor(String status) => switch (status) {
  'Новый лид' => const Color(0xFF91B7F5),
  'Написал' => const Color(0xFFB5A0ED),
  'Записан' => const Color(0xFFFFB77E),
  'В работе' => const Color(0xFF78C9D4),
  'Выполнен' => const Color(0xFF78C9A6),
  _ => const Color(0xFFD49D9D),
};

/// Compact glass control shared by the deals toolbar.
class DealsControl extends StatelessWidget {
  const DealsControl({
    super.key,
    required this.child,
    this.onPressed,
    this.tooltip,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(14);
    final button = DashboardPressMotion(
      builder: (states) => OutlinedButton(
        statesController: states,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          backgroundColor: (selected ? colors.primary : colors.onSurface)
              .withValues(alpha: selected ? .15 : .045),
          side: BorderSide(
            color: (selected ? colors.primary : colors.onSurface).withValues(
              alpha: selected ? .38 : .16,
            ),
          ),
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          minimumSize: const Size(44, 44),
        ),
        child: child,
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class DealsFilter<T> extends StatelessWidget {
  const DealsFilter({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final current = items.where((item) => item.value == value).firstOrNull;
    return Builder(
      builder: (anchorContext) => DealsControl(
        onPressed: () async {
          final result = await showGlassPopup<T>(
            anchorContext,
            title: label,
            selected: value,
            options: [
              for (final item in items)
                if (item.value != null)
                  GlassPopupOption<T>(
                    item.value as T,
                    item.child is Text
                        ? (item.child as Text).data ?? ''
                        : item.value.toString(),
                    enabled: item.enabled,
                  ),
            ],
          );
          if (result != null && anchorContext.mounted) onChanged(result);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  child: current?.child ?? const Text('Выбрать'),
                ),
              ],
            ),
            const SizedBox(width: 8),
            const Icon(Icons.expand_more_rounded, size: 19),
          ],
        ),
      ),
    );
  }
}

class DealStatusBadge extends StatelessWidget {
  const DealStatusBadge(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = dealStatusColor(status);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 7),
            ),
            const SizedBox(width: 6),
            Text(
              status,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DealsViewSwitch extends StatelessWidget {
  const DealsViewSwitch({
    super.key,
    required this.kanban,
    required this.onChanged,
  });
  final bool kanban;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 4,
      children: [
        for (final (value, label, icon) in const [
          (false, 'Таблица', Icons.table_rows_outlined),
          (true, 'Воронка', Icons.view_kanban_outlined),
        ])
          Semantics(
            selected: kanban == value,
            child: DealsControl(
              selected: kanban == value,
              onPressed: () => onChanged(value),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 17,
                    color: kanban == value
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(label),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class DealsOverview extends StatelessWidget {
  const DealsOverview({
    super.key,
    required this.count,
    required this.revenue,
    required this.completed,
  });
  final int count, completed;
  final String revenue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Wrap(
      spacing: 26,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (icon, label, value, tint) in [
          (Icons.receipt_long_outlined, 'Сделок', '$count', colors.primary),
          (
            Icons.payments_outlined,
            'Выручка',
            revenue,
            const Color(0xFF78C9A6),
          ),
          (
            Icons.task_alt_rounded,
            'Выполнено',
            '$completed',
            const Color(0xFF91B7F5),
          ),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 20, color: tint),
              ),
              const SizedBox(width: 9),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: dashboardReduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    child: Text(
                      value,
                      key: ValueKey(value),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}
