import 'package:flutter/material.dart';

import '../calendar_logic.dart' show currentMonthPeriod;
import 'dashboard_glass.dart';
import 'finance_design.dart';
import 'glass_popup.dart';

/// Экран финансовых данных. Бизнес-состояние передаёт dashboard, а этот
/// компонент отвечает только за адаптивную компоновку и выбор фильтров.
class AccountingPage extends StatelessWidget {
  const AccountingPage({
    super.key,
    required this.lastSheetsSync,
    this.sourceStatuses,
    required this.sheetsOfflineMode,
    required this.loading,
    required this.canEditFinance,
    required this.onSync,
    required this.onClosePeriod,
    this.onOpenBusinessAccount,
    required this.from,
    required this.to,
    required this.onPeriodChanged,
    this.currentMonth = false,
    this.onCurrentMonth,
    this.sourceMessage,
    required this.categoryFilter,
    required this.categories,
    required this.onCategoryChanged,
    required this.onManageCategories,
    required this.sheetError,
    required this.intelligenceDashboard,
    required this.hasRows,
    required this.table,
    required this.localOperations,
    required this.reconciliationReport,
    required this.closedPeriodSummary,
  });

  final DateTime? lastSheetsSync;
  final List<String>? sourceStatuses;
  final bool sheetsOfflineMode;
  final bool loading;
  final bool canEditFinance;
  final Future<void> Function() onSync;
  final Future<void> Function() onClosePeriod;
  final Future<void> Function()? onOpenBusinessAccount;
  final DateTime? from;
  final DateTime? to;
  final ValueChanged<DateTimeRange?> onPeriodChanged;
  final bool currentMonth;
  final VoidCallback? onCurrentMonth;
  final String? sourceMessage;
  final String categoryFilter;
  final List<String> categories;
  final ValueChanged<String> onCategoryChanged;
  final Future<void> Function() onManageCategories;
  final String? sheetError;
  final Widget intelligenceDashboard;
  final bool hasRows;
  final Widget? table;
  final Widget localOperations;
  final Widget reconciliationReport;
  final String? closedPeriodSummary;

  String get _syncDescription {
    if (lastSheetsSync == null) return 'Данные хранятся на CRM-сервере';
    final time = lastSheetsSync!;
    return 'Данные хранятся на CRM-сервере • обновлено '
        '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')} '
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final showSheetError =
        sheetError != null &&
        !(sheetsOfflineMode && sheetError!.startsWith('CRM-сервер недоступен'));
    final periodLabel = currentMonth
        ? currentMonthPeriod
        : from == null || to == null
        ? 'За всё время'
        : '${from!.day.toString().padLeft(2, '0')}.${from!.month.toString().padLeft(2, '0')} – ${to!.day.toString().padLeft(2, '0')}.${to!.month.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Builder(
              builder: (anchor) => DashboardPressMotion(
                builder: (states) => OutlinedButton.icon(
                  statesController: states,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.onSurface,
                    backgroundColor: colors.onSurface.withValues(alpha: .05),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    side: BorderSide(
                      color: colors.onSurface.withValues(alpha: .18),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  icon: Icon(
                    Icons.date_range_rounded,
                    size: 19,
                    color: colors.primary,
                  ),
                  label: Text(periodLabel),
                  onPressed: () async {
                    final choice = await showGlassPopup<String>(
                      anchor,
                      title: 'Период',
                      options: const [
                        GlassPopupOption(
                          'month',
                          currentMonthPeriod,
                          icon: Icons.today_rounded,
                        ),
                        GlassPopupOption(
                          'all',
                          'За всё время',
                          icon: Icons.all_inclusive_rounded,
                        ),
                        GlassPopupOption(
                          'range',
                          'Другой период',
                          icon: Icons.date_range_rounded,
                        ),
                      ],
                    );
                    if (!anchor.mounted || choice == null) return;
                    if (choice == 'month') {
                      onCurrentMonth?.call();
                    } else if (choice == 'all') {
                      onPeriodChanged(null);
                    } else {
                      final picked = await showDateRangePicker(
                        context: anchor,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                        initialDateRange:
                            from == null ||
                                to == null ||
                                from!.year < 2020 ||
                                to!.year > 2100
                            ? null
                            : DateTimeRange(start: from!, end: to!),
                      );
                      if (picked != null && anchor.mounted) {
                        onPeriodChanged(picked);
                      }
                    }
                  },
                ),
              ),
            ),
            SizedBox(
              width: 205,
              child: GlassSelectField<String>(
                label: 'Категория операций',
                value: categoryFilter,
                options: [
                  const GlassPopupOption('Все категории', 'Все категории'),
                  for (final category in categories)
                    if (category != 'Все категории')
                      GlassPopupOption(category, category),
                ],
                onChanged: onCategoryChanged,
              ),
            ),
            IconButton(
              tooltip: 'Управление категориями',
              onPressed: canEditFinance ? onManageCategories : null,
              icon: const Icon(Icons.category_outlined, size: 20),
            ),
            DashboardPressMotion(
              builder: (states) => OutlinedButton.icon(
                statesController: states,
                onPressed: loading ? null : onSync,
                icon: loading
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(loading ? 'Синхронизация…' : 'Обновить'),
              ),
            ),
            if (onOpenBusinessAccount != null)
              DashboardPressMotion(
                builder: (states) => OutlinedButton.icon(
                  statesController: states,
                  onPressed: onOpenBusinessAccount,
                  icon: const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 18,
                  ),
                  label: const Text('Бизнес-счёт'),
                ),
              ),
            DashboardPressMotion(
              builder: (states) => OutlinedButton.icon(
                statesController: states,
                onPressed: canEditFinance ? onClosePeriod : null,
                icon: const Icon(Icons.lock_clock_outlined, size: 18),
                label: const Text('Закрыть период'),
              ),
            ),
          ],
        ),
        if (showSheetError || sheetsOfflineMode) ...[
          const SizedBox(height: 8),
          Text(
            showSheetError
                ? sheetError!
                : 'Показаны сохранённые данные. Источник недоступен.',
            style: TextStyle(color: colors.error),
          ),
        ],
        const SizedBox(height: 20),
        DashboardReveal(distance: 10, child: intelligenceDashboard),
        const SizedBox(height: 18),
        FinanceDetailSection(
          title: 'Операции бизнес-счёта',
          subtitle: 'Списания и пополнения по выбранной категории',
          icon: Icons.account_balance_wallet_outlined,
          child: localOperations,
        ),
        FinanceDetailSection(
          title: 'Финансовая история',
          subtitle: 'Архив и состояние синхронизации',
          icon: Icons.table_view_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final status in sourceStatuses ?? [_syncDescription])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    status,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              if (!loading && sourceMessage != null)
                Text(sourceMessage!, style: TextStyle(color: muted)),
              if (!loading && hasRows && table != null) table!,
              if (!loading && !hasRows)
                Text(
                  'Исходные строки пока отсутствуют.',
                  style: TextStyle(color: muted),
                ),
            ],
          ),
        ),
        FinanceDetailSection(
          title: 'Сверка источников',
          icon: Icons.fact_check_outlined,
          child: reconciliationReport,
        ),
        if (closedPeriodSummary != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              closedPeriodSummary!,
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
