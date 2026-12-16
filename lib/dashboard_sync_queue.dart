// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardSyncQueue on _DashboardState {
  String _revisionScope(String scope) =>
      scope == 'dashboardNotes' || scope == 'revenuePlans'
      ? 'workspace'
      : scope;

  Map<String, dynamic> _syncPayload(String entity) {
    final payload = buildSyncPayload(
      entity == 'Заметки' || entity == 'План выручки'
          ? 'Рабочее пространство'
          : entity,
      clients: clients,
      stockItems: stockItems,
      stockMovements: stockMovements,
      products: products.map((item) => item.toJson()),
      deliveries: deliveries.map((item) => item.toJson()),
      orders: orders.map((item) => item.toJson()),
      deletedProductIds: deletedProductIds,
      deletedDeliveryIds: deletedDeliveryIds,
      deletedOrderIds: deletedOrderIds,
      manualDeals: manualDealRows,
      businessTransactions: businessTransactions,
      closedPeriods: closedAccountingPeriods,
      closedPeriod: closedAccountingPeriod,
      serviceCatalog: serviceCatalog.map((item) => item.toJson()),
      stickyNotes: dashboardNotes.map((item) => item.toJson()),
      revenuePlans: revenuePlans.map((item) => item.toJson()),
      knowledgeBase: knowledgeBase,
      knowledgeVersions: knowledgeVersions.map((item) => item.toJson()),
      appointments: calendarEvents.map(Map<String, dynamic>.from),
      auditEntries: auditEntries.map((item) => item.toJson()),
      pendingMessages: pendingMessages,
      messageAssignees: messageAssignees,
      messageTags: messageTags,
      quickReplyTemplates: quickReplyTemplates,
      vkAppointmentMessageIds: _vkAppointmentMessageIds,
      vkSummaryMessageId: _vkSummaryMessageId,
      accountingCategories: accountingCategories,
      dashboardPeriod: currentMonthPeriod,
    );
    final scope = payload['scope']?.toString() ?? '';
    const recordScopes = {
      'clients',
      'stock',
      'products',
      'deliveries',
      'orders',
      'manualDeals',
      'finance',
      'appointments',
      'serviceCatalog',
      'workspace',
      'dashboardNotes',
      'revenuePlans',
      'auditOnly',
      'knowledgeBase',
      'messages',
    };
    if (recordScopes.contains(scope)) payload['mergeProtocol'] = 1;
    payload['baseRevision'] = _cloudRevisions[_revisionScope(scope)] ?? 0;
    return payload;
  }

  void _enqueueCloudSnapshot(String entity, String details) {
    localChangeQueue.enqueue(
      entity: entity,
      details: details,
      payload: _syncPayload(entity),
    );
    unawaited(_saveCrmData());
    // Несколько сохранений подряд (например, правка карточки товара) уходят
    // одним свежим снимком. Пользователю не нужно ждать периодического таймера.
    _scheduleAutomaticSync(delay: const Duration(milliseconds: 500));
  }

  void _scheduleAutomaticSync({
    Duration delay = Duration.zero,
    bool refreshFromCloud = false,
  }) {
    if (!mounted || !_crmDataLoaded) return;
    automaticSyncDebounce?.cancel();
    automaticSyncDebounce = Timer(delay, () {
      unawaited(_runAutomaticSync(refreshFromCloud: refreshFromCloud));
    });
  }

  Future<void> _runAutomaticSync({bool refreshFromCloud = false}) async {
    if (!mounted) return;
    if (pendingChangesSyncing) {
      _scheduleAutomaticSync(
        delay: const Duration(seconds: 1),
        refreshFromCloud: refreshFromCloud,
      );
      return;
    }
    await _autoResolveSyncConflicts();
    if (localChangeQueue.hasRetryableItems(DateTime.now())) {
      await _syncPendingChanges(silent: true, respectBackoff: true);
    }
    if (refreshFromCloud || localChangeQueue.items.isEmpty) {
      await _refreshWorkspaceFromCloud();
    }
  }
}
