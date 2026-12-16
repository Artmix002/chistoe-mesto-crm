import 'package:flutter/material.dart';

import 'calendar_visuals.dart';
import 'dashboard_dialog.dart';
import 'dashboard_glass.dart';

class CalendarConnectionPanel extends StatelessWidget {
  const CalendarConnectionPanel({
    super.key,
    required this.status,
    required this.loading,
    required this.canConfigure,
    required this.surfaceColor,
    required this.borderColor,
    required this.onConnect,
    this.hasClientSecret = false,
    this.onConfigureSecret,
  });

  final String? status;
  final bool loading;
  final bool canConfigure;
  final Color surfaceColor;
  final Color borderColor;
  final VoidCallback onConnect;
  final bool hasClientSecret;
  final VoidCallback? onConfigureSecret;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 460,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.calendar_month, color: Color(0xFFF28C28), size: 46),
          const SizedBox(height: 14),
          const Text(
            'Подключите Google Календарь',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            status ?? 'После подключения здесь появится календарь записей.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: loading || !canConfigure ? null : onConnect,
            icon: const Icon(Icons.link),
            label: const Text('Подключить'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF28C28),
              foregroundColor: Colors.white,
            ),
          ),
          if (onConfigureSecret != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: loading || !canConfigure ? null : onConfigureSecret,
              icon: Icon(hasClientSecret ? Icons.key : Icons.key_outlined),
              label: Text(
                hasClientSecret
                    ? 'Изменить client secret'
                    : 'Добавить client secret',
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

enum CalendarSettingsAction { choose, refresh, reconnect, configureSecret }

class CalendarSettingsDialog extends StatelessWidget {
  const CalendarSettingsDialog({
    super.key,
    required this.calendarName,
    required this.status,
    required this.canConfigure,
    this.hasClientSecret = false,
  });

  final String calendarName;
  final String? status;
  final bool canConfigure;
  final bool hasClientSecret;

  @override
  Widget build(BuildContext context) => DashboardAlertDialog(
    title: Row(
      spacing: 10,
      children: [
        Icon(
          Icons.tune_rounded,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const Expanded(child: Text('Настройки календаря')),
      ],
    ),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Подключённый календарь',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              calendarName,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (status != null && status!.isNotEmpty)
              Text(status!, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            for (final (index, item) in [
              (
                Icons.calendar_month_rounded,
                'Выбрать календарь',
                CalendarSettingsAction.choose,
                canConfigure,
              ),
              (
                Icons.refresh_rounded,
                'Обновить записи',
                CalendarSettingsAction.refresh,
                true,
              ),
              (
                Icons.link_rounded,
                'Подключить заново',
                CalendarSettingsAction.reconnect,
                canConfigure,
              ),
              (
                Icons.key_rounded,
                hasClientSecret
                    ? 'Изменить client secret'
                    : 'Добавить client secret',
                CalendarSettingsAction.configureSecret,
                canConfigure,
              ),
            ].indexed)
              DashboardReveal(
                delay: index * .06,
                distance: 6,
                duration: const Duration(milliseconds: 380),
                child: CalendarSurface(
                  radius: 13,
                  onTap: item.$4 ? () => Navigator.pop(context, item.$3) : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(
                        item.$1,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      Expanded(child: Text(item.$2)),
                      if (item.$4)
                        const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Готово'),
      ),
    ],
  );
}
