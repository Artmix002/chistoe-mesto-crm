import 'package:flutter/material.dart';

import 'dashboard_glass.dart';

/// Transitions between calendar periods and view modes.
class CalendarMotionSwitcher extends StatelessWidget {
  const CalendarMotionSwitcher({
    super.key,
    required this.valueKey,
    required this.child,
  });

  final Object valueKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = dashboardReduceMotion(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 340),
      reverseDuration: reduce
          ? Duration.zero
          : const Duration(milliseconds: 160),
      layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(.015, .025), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(valueKey), child: child),
    );
  }
}

/// A lightweight glass surface for calendar cells and appointment cards.
class CalendarSurface extends StatefulWidget {
  const CalendarSurface({
    super.key,
    required this.child,
    this.selected = false,
    this.highlighted = false,
    this.flat = false,
    this.grid = false,
    this.radius = 16,
    this.onTap,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final bool selected, highlighted, flat, grid;
  final double radius;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  State<CalendarSurface> createState() => _CalendarSurfaceState();
}

class _CalendarSurfaceState extends State<CalendarSurface> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final glassTint = colors.brightness == Brightness.dark
        ? const Color(0xFF8FC6E0)
        : const Color(0xFF397E9D);
    final radius = BorderRadius.circular(widget.radius);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: dashboardReduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: widget.flat
            ? BoxDecoration(
                color:
                    (widget.selected || widget.highlighted
                            ? colors.primary
                            : colors.onSurface)
                        .withValues(
                          alpha: widget.selected || widget.highlighted
                              ? .15
                              : _hover
                              ? .06
                              : 0,
                        ),
                border: widget.grid
                    ? Border(
                        right: BorderSide(
                          color: colors.onSurface.withValues(alpha: .10),
                        ),
                        bottom: BorderSide(
                          color: colors.onSurface.withValues(alpha: .10),
                        ),
                      )
                    : Border(
                        bottom: BorderSide(
                          color: colors.onSurface.withValues(alpha: .10),
                        ),
                      ),
              )
            : BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    (widget.selected ? colors.primary : colors.onSurface)
                        .withValues(
                          alpha: widget.selected
                              ? .19
                              : _hover
                              ? .10
                              : .045,
                        ),
                    glassTint.withValues(alpha: _hover ? .09 : .045),
                  ],
                ),
                border: Border.all(
                  color: widget.selected
                      ? colors.primary.withValues(alpha: .65)
                      : colors.onSurface.withValues(
                          alpha: _hover || widget.highlighted ? .25 : .12,
                        ),
                ),
              ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: widget.flat ? BorderRadius.zero : radius,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class CalendarEmptyState extends StatelessWidget {
  const CalendarEmptyState({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 30,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class CalendarDayCell extends StatelessWidget {
  const CalendarDayCell({
    super.key,
    required this.day,
    required this.selected,
    required this.today,
    required this.events,
    required this.onSelect,
    required this.onOpen,
    required this.onDrop,
  });

  final DateTime day;
  final bool selected, today;
  final List<Map<String, dynamic>> events;
  final VoidCallback onSelect;
  final ValueChanged<Map<String, dynamic>> onOpen, onDrop;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DragTarget<Map<String, dynamic>>(
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, rejected) => Semantics(
        label:
            '${MaterialLocalizations.of(context).formatFullDate(day)}, записей: ${events.length}',
        selected: selected,
        button: true,
        child: Padding(
          padding: EdgeInsets.zero,
          child: CalendarSurface(
            flat: true,
            grid: true,
            radius: 12,
            selected: selected,
            highlighted: candidates.isNotEmpty,
            onTap: onSelect,
            padding: const EdgeInsets.all(5),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final preview =
                    constraints.maxWidth >= 74 && constraints.maxHeight >= 38;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (events.isNotEmpty && preview)
                          Flexible(
                            child: Text(
                              '${events.length}',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 10,
                              ),
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: today ? colors.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            '${day.day}',
                            style: TextStyle(
                              color: today
                                  ? colors.onPrimary
                                  : colors.onSurface,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (events.isNotEmpty)
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: preview
                              ? Material(
                                  color: colors.primary.withValues(alpha: .13),
                                  borderRadius: BorderRadius.circular(6),
                                  child: InkWell(
                                    onTap: () => onOpen(events.first),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        events.first['summary']?.toString() ??
                                            'Запись',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.onSurface,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox.square(dimension: 6),
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class CalendarWeekColumn extends StatelessWidget {
  const CalendarWeekColumn({
    super.key,
    required this.day,
    required this.name,
    required this.selected,
    required this.events,
    required this.onSelect,
    required this.onOpen,
  });

  final DateTime day;
  final String name;
  final bool selected;
  final List<Map<String, dynamic>> events;
  final VoidCallback onSelect;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.zero,
      child: CalendarSurface(
        flat: true,
        grid: true,
        radius: 15,
        selected: selected,
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onSelect,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(
                  '$name ${day.day}',
                  style: TextStyle(
                    color: selected ? colors.primary : colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final event in events)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: CalendarSurface(
                        radius: 9,
                        onTap: () => onOpen(event),
                        padding: const EdgeInsets.all(7),
                        child: Text(
                          event['summary']?.toString() ?? 'Запись',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TimeRail extends StatelessWidget {
  const TimeRail({super.key, required this.now});
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fraction = (now.hour * 60 + now.minute) / 1440;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Text('00'),
          const SizedBox(width: 10),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                LinearProgressIndicator(
                  value: fraction,
                  minHeight: 2,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: .15),
                ),
                Align(
                  alignment: Alignment(2 * fraction - 1, 0),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                      boxShadow: [BoxShadow(color: accent, blurRadius: 9)],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const Text('24'),
          const SizedBox(width: 16),
          Text(
            'Сейчас ${TimeOfDay.fromDateTime(now).format(context)}',
            style: TextStyle(color: accent),
          ),
        ],
      ),
    );
  }
}
