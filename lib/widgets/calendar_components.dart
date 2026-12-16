import 'package:flutter/material.dart';

import 'calendar_visuals.dart';
import 'dashboard_glass.dart';

class CalendarAppointmentInfoRow extends StatelessWidget {
  const CalendarAppointmentInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.mutedTextColor,
    required this.mainTextColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color mutedTextColor;
  final Color mainTextColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: .045),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.onSurface.withValues(alpha: .10)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 95,
            child: Text(
              label,
              style: TextStyle(color: mutedTextColor, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: mainTextColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CalendarEventTile extends StatelessWidget {
  const CalendarEventTile({
    super.key,
    required this.event,
    required this.selectedDay,
    required this.mainTextColor,
    required this.mutedTextColor,
    required this.canEdit,
    required this.timeLabel,
    required this.onOpen,
    required this.onEdit,
    required this.onCancel,
    this.onRepeat,
    required this.onMoveToDay,
  });

  final Map<String, dynamic> event;
  final DateTime selectedDay;
  final Color mainTextColor;
  final Color mutedTextColor;
  final bool canEdit;
  final String Function(Map<String, dynamic> event) timeLabel;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onCancel;
  final ValueChanged<Map<String, dynamic>>? onRepeat;
  final void Function(Map<String, dynamic> event, DateTime day) onMoveToDay;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final private = (event['extendedProperties'] as Map?)?['private'] as Map?;
    final status = private?['status']?.toString() ?? '';
    Widget card({bool highlighted = false}) => CalendarSurface(
      flat: true,
      highlighted: highlighted,
      onTap: () => onOpen(event),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 430;
          final actions = Wrap(
            spacing: 2,
            children: [
              IconButton(
                tooltip: 'Открыть карточку',
                onPressed: () => onOpen(event),
                icon: const Icon(Icons.open_in_new_rounded, size: 19),
              ),
              if (canEdit) ...[
                IconButton(
                  tooltip: 'Изменить',
                  onPressed: () => onEdit(event),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
                IconButton(
                  tooltip: 'Удалить',
                  onPressed: () => onCancel(event),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: colors.error,
                  ),
                ),
                if (onRepeat != null)
                  IconButton(
                    tooltip: 'Повторить через неделю',
                    onPressed: () => onRepeat!(event),
                    icon: const Icon(Icons.copy_rounded, size: 19),
                  ),
              ],
            ],
          );
          final info = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.event_note_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title,
                      style: TextStyle(
                        color: mainTextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      timeLabel(event),
                      style: TextStyle(color: mutedTextColor, fontSize: 13),
                    ),
                    if (status.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: colors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
          return compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    info,
                    Align(alignment: Alignment.centerRight, child: actions),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: info),
                    actions,
                  ],
                );
        },
      ),
    );
    final target = DragTarget<Map<String, dynamic>>(
      onAcceptWithDetails: canEdit
          ? (details) => onMoveToDay(details.data, selectedDay)
          : null,
      builder: (context, candidates, rejected) => Padding(
        padding: EdgeInsets.zero,
        child: card(highlighted: candidates.isNotEmpty),
      ),
    );
    if (!canEdit) return target;
    return LongPressDraggable<Map<String, dynamic>>(
      data: event,
      childWhenDragging: Opacity(opacity: .25, child: target),
      feedback: DashboardReveal(
        distance: -8,
        duration: const Duration(milliseconds: 160),
        child: Material(
          borderRadius: BorderRadius.circular(18),
          elevation: 12,
          child: SizedBox(width: 320, child: card(highlighted: true)),
        ),
      ),
      child: target,
    );
  }

  String get _title {
    final title = event['summary']?.toString() ?? '';
    return title.isEmpty ? 'Без названия' : title;
  }
}
