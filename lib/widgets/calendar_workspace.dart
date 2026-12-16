import 'package:flutter/material.dart';

import 'calendar_visuals.dart';
import 'dashboard_glass.dart';

/// Общая оболочка календаря: шапка, навигация, режимы, поиск и список
/// записей выбранного дня. Содержимое месяца/недели/дня передаётся снаружи,
/// чтобы API календаря и состояние синхронизации оставались в Dashboard.
class CalendarWorkspace extends StatelessWidget {
  const CalendarWorkspace({
    super.key,
    required this.calendarName,
    required this.viewMode,
    required this.viewDate,
    required this.selectedDay,
    required this.selectedDayEventCount,
    required this.canEdit,
    required this.surfaceColor,
    required this.borderColor,
    required this.mainTextColor,
    required this.mutedTextColor,
    required this.calendarBody,
    required this.selectedDayTiles,
    required this.onNewAppointment,
    this.onNewForDay,
    required this.onOpenSettings,
    required this.onMove,
    required this.onToday,
    required this.onViewModeChanged,
    required this.onSearchChanged,
  });

  final String calendarName;
  final String viewMode;
  final DateTime viewDate;
  final DateTime selectedDay;
  final int selectedDayEventCount;
  final bool canEdit;
  final Color surfaceColor;
  final Color borderColor;
  final Color mainTextColor;
  final Color mutedTextColor;
  final Widget calendarBody;
  final List<Widget> selectedDayTiles;
  final VoidCallback onNewAppointment;
  final VoidCallback? onNewForDay;
  final VoidCallback onOpenSettings;
  final ValueChanged<int> onMove;
  final VoidCallback onToday;
  final ValueChanged<String> onViewModeChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final buttonStyle = OutlinedButton.styleFrom(
            foregroundColor: mainTextColor,
            backgroundColor: colors.onSurface.withValues(alpha: .055),
            side: BorderSide(color: colors.onSurface.withValues(alpha: .18)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          );
          final actions = Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DashboardPressMotion(
                builder: (states) => OutlinedButton.icon(
                  statesController: states,
                  style: buttonStyle,
                  onPressed: canEdit ? onNewAppointment : null,
                  icon: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                  label: const Text('Новая запись'),
                ),
              ),
              DashboardPressMotion(
                builder: (states) => IconButton(
                  statesController: states,
                  tooltip: 'Настройки записей',
                  style: IconButton.styleFrom(
                    foregroundColor: mutedTextColor,
                    backgroundColor: colors.onSurface.withValues(alpha: .055),
                    side: BorderSide(
                      color: colors.onSurface.withValues(alpha: .18),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.tune_rounded, size: 20),
                ),
              ),
            ],
          );
          final navigation = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Назад',
                onPressed: () => onMove(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              TextButton(onPressed: onToday, child: const Text('Сегодня')),
              IconButton(
                tooltip: 'Вперёд',
                onPressed: () => onMove(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        Text(
                          _periodTitle,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: mainTextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        navigation,
                        actions,
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CalendarModes(
                          viewMode: viewMode,
                          onChanged: onViewModeChanged,
                        ),
                        SizedBox(
                          width: compact ? double.infinity : 240,
                          child: TextField(
                            onChanged: onSearchChanged,
                            decoration: InputDecoration(
                              hintText: 'Поиск по записям',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 19,
                              ),
                              isDense: true,
                              filled: true,
                              fillColor: colors.onSurface.withValues(
                                alpha: .045,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: colors.outlineVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    CalendarMotionSwitcher(
                      valueKey: (
                        viewMode,
                        viewDate.year,
                        viewDate.month,
                        viewMode == 'День' ? selectedDay.day : 0,
                      ),
                      child: calendarBody,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Divider(color: colors.onSurface.withValues(alpha: .12)),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.today_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                        Text(
                          _formatDay(selectedDay),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: mainTextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Записей: $selectedDayEventCount',
                          style: TextStyle(color: mutedTextColor),
                        ),
                        if (canEdit)
                          TextButton.icon(
                            onPressed: onNewForDay ?? onNewAppointment,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Запись на этот день'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    CalendarMotionSwitcher(
                      valueKey: (
                        _formatDay(selectedDay),
                        selectedDayEventCount,
                      ),
                      child: selectedDayTiles.isEmpty
                          ? const CalendarEmptyState(
                              message: 'На выбранный день записей нет',
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (
                                  var i = 0;
                                  i < selectedDayTiles.length;
                                  i++
                                )
                                  DashboardReveal(
                                    delay: (i * .06).clamp(0, .35),
                                    distance: 8,
                                    duration: const Duration(milliseconds: 420),
                                    child: selectedDayTiles[i],
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String get _periodTitle {
    if (viewMode == 'Месяц') {
      return '${_russianMonthName(viewDate.month)} ${viewDate.year}';
    }
    if (viewMode == 'Неделя') return 'Неделя ${_formatDay(selectedDay)}';
    if (viewMode == 'День') return _formatDay(selectedDay);
    return 'Записи';
  }
}

String _formatDay(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}';

String _russianMonthName(int month) => const [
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
][month - 1];

class _CalendarModes extends StatelessWidget {
  const _CalendarModes({required this.viewMode, required this.onChanged});
  final String viewMode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (label, icon) in const [
          ('Месяц', Icons.calendar_view_month_rounded),
          ('Неделя', Icons.view_week_rounded),
          ('День', Icons.view_day_rounded),
          ('Список', Icons.view_list_rounded),
        ])
          Semantics(
            selected: label == viewMode,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onChanged(label),
              child: AnimatedContainer(
                duration: dashboardReduceMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: (label == viewMode ? colors.primary : colors.onSurface)
                      .withValues(alpha: label == viewMode ? .17 : .045),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: label == viewMode
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontWeight: label == viewMode
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
