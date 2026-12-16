// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAccounting on _DashboardState {
  Future<void> _loadAccounting() async {
    final requestId = ++_accountingRequestId;
    final cancellation = _beginAccountingRequest();
    _startSheetLoad(clearError: true);
    try {
      final history = await _serverRepository.readFinancialHistory(
        area: 'finance',
        cancellation: cancellation,
      );
      if (requestId != _accountingRequestId) return;
      final rows = history['accounting'];
      final expenses = history['expenses'];
      if (rows == null || expenses == null) {
        throw StateError('Финансовый архив отсутствует.');
      }
      accountingRows = rows;
      expenseSheetRows = expenses;
      accountingPage = 0;
      accountingOffline = false;
      expensesOffline = false;
      final syncedAt = DateTime.now();
      lastAccountingSync = lastExpensesSync = lastSheetsSync = syncedAt;
      await prefs.setString('cached_accounting', jsonEncode(rows));
      await prefs.setString('cached_expenses', jsonEncode(expenses));
      await prefs.setString('accounting_last_sync', syncedAt.toIso8601String());
      await prefs.setString('expenses_last_sync', syncedAt.toIso8601String());
    } catch (error) {
      if (error is RequestCancelledException ||
          requestId != _accountingRequestId)
        return;
      accountingOffline = expensesOffline = true;
    } finally {
      if (requestId == _accountingRequestId) {
        sheetsOfflineMode = accountingOffline || expensesOffline;
      }
      _finishSheetLoad();
    }
  }

  String _formatSheetSync(DateTime time) =>
      '${_formatCrmDate(time)} '
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  String _accountingSourceStatus(
    String sheet,
    DateTime? lastSync, {
    required bool offline,
    required bool hasCache,
  }) {
    final status = offline
        ? (hasCache ? 'недоступен, показаны сохранённые данные' : 'недоступен')
        : (lastSync == null ? 'синхронизация ещё не подтверждена' : 'обновлён');
    final time = lastSync == null ? '' : ' • ${_formatSheetSync(lastSync)}';
    return '$sheet • $status$time';
  }

  Future<void> _closeAccountingPeriod() async {
    if (!_canEdit('finance')) return;
    if (accountingFrom == null || accountingTo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Выберите период с начальной и конечной датой.'),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (d) => DashboardAlertDialog(
        title: const Text('Закрыть период?'),
        content: Text(
          'Период с ${_formatCrmDate(accountingFrom!)} по ${_formatCrmDate(accountingTo!)}. Итоги будут сохранены как контрольный снимок.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final today = DateTime.now();
    final from = accountingFrom ?? DateTime(today.year, today.month, 1);
    final to = accountingTo ?? DateTime(today.year, today.month + 1, 0);
    final summary = summarizeDeals(
      typedDeals.where(
        (deal) => isDateWithinPeriod(deal.date, from: from, to: to),
      ),
    );
    final revenue = summary.revenue;
    final expenses = summary.expenses;
    final period = <String, dynamic>{
      'closedAt': DateTime.now().toIso8601String(),
      'from': from.toIso8601String(),
      'to': to.toIso8601String(),
      'revenue': revenue,
      'expenses': expenses,
      'profit': revenue - expenses,
      'workerPayout': summary.workerPayout,
      'businessReserve': summary.businessReserve,
      'ownerProfit': summary.effectiveOwnerProfit,
      'dealCount': summary.dealCount,
    };
    closedAccountingPeriods.add(period);
    closedAccountingPeriod = period;
    await prefs.setString(
      'closed_accounting_periods',
      jsonEncode(closedAccountingPeriods),
    );
    await prefs.setString(
      'closed_accounting_period',
      jsonEncode(closedAccountingPeriod),
    );
    if (!mounted) return;
    _audit(
      'Закрытие периода',
      'Бухгалтерия',
      'Владельцам: ${_money(summary.effectiveOwnerProfit)}',
    );
    setState(() {});
  }

  Widget _accounting() {
    final periodRows = accountingRowsForPeriod(
      accountingRows,
      from: accountingFrom,
      to: accountingTo,
    );
    final sourceMessage = accountingRows.isEmpty
        ? null
        : periodRows.isEmpty
        ? 'В архиве отчётов нет дат операций. Для просмотра сводки выберите «За всё время».'
        : periodRows.length == 1
        ? 'За выбранный период в архиве отчётов нет строк.'
        : null;
    return AccountingPage(
      lastSheetsSync: lastAccountingSync,
      sheetsOfflineMode: accountingOffline || expensesOffline,
      sourceStatuses: [
        _accountingSourceStatus(
          'Архив отчётов',
          lastAccountingSync,
          offline: accountingOffline,
          hasCache: accountingRows.isNotEmpty,
        ),
        _accountingSourceStatus(
          'Финансовая история',
          lastExpensesSync,
          offline: expensesOffline,
          hasCache: businessTransactions.any(
            (row) => row['source'] == 'google_sheets',
          ),
        ),
      ],
      loading: loading,
      canEditFinance: _canEdit('finance'),
      onSync: _loadAccounting,
      onClosePeriod: _closeAccountingPeriod,
      onOpenBusinessAccount: _openBusinessAccount,
      from: accountingFrom,
      to: accountingTo,
      currentMonth: accountingCurrentMonth,
      onCurrentMonth: () => setState(() {
        accountingAllTime = false;
        accountingCustomPeriod = null;
        accountingPage = 0;
      }),
      onPeriodChanged: (range) => setState(() {
        accountingAllTime = range == null;
        accountingCustomPeriod = range;
        accountingPage = 0;
      }),
      categoryFilter: accountingCategoryFilter,
      categories: accountingCategories,
      onCategoryChanged: (category) =>
          setState(() => accountingCategoryFilter = category),
      onManageCategories: _manageAccountingCategories,
      sheetError: null,
      intelligenceDashboard: FinanceIntelligenceDashboard(
        deals: typedDeals,
        transactions: businessTransactions,
        from: accountingFrom,
        to: accountingTo,
      ),
      hasRows: accountingRows.isNotEmpty,
      sourceMessage: sourceMessage,
      table: periodRows.length <= 1
          ? null
          : AccountingTable(
              rows: periodRows,
              page: accountingPage,
              pageSize: _DashboardState.accountingPageSize,
              onPageChanged: (page) => setState(() => accountingPage = page),
            ),
      localOperations: _localOperations(),
      reconciliationReport: _reconciliationReport(),
      closedPeriodSummary: closedAccountingPeriod == null
          ? null
          : 'Последнее закрытие: ${(closedAccountingPeriod!['closedAt'] ?? '').toString().replaceFirst('T', ' ').split('.').first} • '
                'прибыль ${_money((closedAccountingPeriod!['profit'] as num?)?.toDouble() ?? 0)}',
    );
  }

  Future<void> _manageAccountingCategories() async {
    if (!_canEdit('finance')) return;
    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => AccountingCategoriesDialog(
        categories: accountingCategories,
        onSave: (categories) async {
          accountingCategories
            ..clear()
            ..addAll(categories);
          await _saveAccountingCategories();
          if (mounted) setState(() {});
        },
      ),
    );
  }
}
