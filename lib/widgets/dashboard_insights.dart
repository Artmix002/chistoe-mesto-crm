import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../finance.dart';
import '../models.dart' show Deal;
import 'dashboard_dialog.dart';

class DashboardInsights extends StatefulWidget {
  const DashboardInsights({
    super.key,
    required this.current,
    required this.previous,
    required this.newClients,
    required this.returningClients,
    required this.daysElapsed,
    required this.daysInPeriod,
    required this.isCurrentMonth,
  });

  final List<Deal> current;
  final List<Deal> previous;
  final int newClients, returningClients, daysElapsed, daysInPeriod;
  final bool isCurrentMonth;

  @override
  State<DashboardInsights> createState() => _DashboardInsightsState();
}

class _DashboardInsightsState extends State<DashboardInsights> {
  static const labels = [
    'Сравнение с прошлым месяцем',
    'Средний чек',
    'Клиенты',
    'Прогноз выручки',
    'Загруженность по исполнителям',
    'Услуги по прибыли',
  ];
  Set<String> visible = labels.toSet();
  bool loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loaded) {
      loaded = true;
      SharedPreferences.getInstance().then((prefs) {
        final value = prefs.getStringList('dashboard_insights');
        if (mounted && value != null) setState(() => visible = value.toSet());
      });
    }
  }

  Future<void> configure() async {
    final selected = {...visible};
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => DashboardAlertDialog(
          title: const Text('Показатели дашборда'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final label in labels)
                  CheckboxListTile(
                    title: Text(label),
                    value: selected.contains(label),
                    onChanged: (value) => refresh(() {
                      if (value == true) {
                        selected.add(label);
                      } else {
                        selected.remove(label);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => visible = result);
    await (await SharedPreferences.getInstance()).setStringList(
      'dashboard_insights',
      result.toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final revenue = widget.current.fold<double>(0, (a, d) => a + d.revenue);
    final previous = widget.previous.fold<double>(0, (a, d) => a + d.revenue);
    final report = summarizeDealPerformance(widget.current);
    final services = report.byService.entries.toList()
      ..sort((a, b) => b.value.profit.compareTo(a.value.profit));
    final workers = report.byPerformer.entries.toList()
      ..sort((a, b) => b.value.dealCount.compareTo(a.value.dealCount));
    final delta = previous == 0 ? null : (revenue - previous) / previous * 100;
    final values = <String, String>{
      if (widget.isCurrentMonth)
        labels[0]: delta == null
            ? 'Нет базы для сравнения'
            : '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(0)}%',
      labels[1]: formatRubles(
        widget.current.isEmpty ? 0 : revenue / widget.current.length,
      ),
      labels[2]:
          'Новых: ${widget.newClients} · повторных: ${widget.returningClients}',
      if (widget.isCurrentMonth && widget.daysElapsed > 0)
        labels[3]: formatRubles(
          revenue / widget.daysElapsed * widget.daysInPeriod,
        ),
      if (workers.isNotEmpty)
        labels[4]: workers
            .take(3)
            .map((e) => '${e.key} · ${e.value.dealCount}')
            .join('\n'),
      if (services.isNotEmpty)
        labels[5]: services
            .take(3)
            .map((e) => '${e.key} · ${formatRubles(e.value.profit)}')
            .join('\n'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Аналитика',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Настроить аналитику',
              onPressed: configure,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final entry in values.entries)
              if (visible.contains(entry.key))
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 150,
                    maxWidth: 280,
                  ),
                  child: Card(
                    color: Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: .35),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.key,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            entry.value,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
