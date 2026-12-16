// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardCloud on _DashboardState {
  Future<void> _restoreCloudWorkspaceIfAvailable() async {
    if (syncEndpoint.isEmpty || syncToken.isEmpty) {
      return;
    }
    final queueGeneration = localChangeQueue.localGeneration;
    final requestedEndpoint = syncEndpoint;
    final requestedToken = syncToken;
    try {
      final snapshot = await _serverRepository.readWorkspace(
        cancellation: _lifecycleCancellation,
      );
      // Пока запрос выполнялся, пользователь мог изменить данные, а очередь —
      // даже успеть синхронизироваться. Устаревший ответ нельзя применять.
      if (localChangeQueue.localGeneration != queueGeneration ||
          syncEndpoint != requestedEndpoint ||
          syncToken != requestedToken) {
        return;
      }
      if (snapshot == null) return;
      final cloud = snapshot.workspace;
      if (localChangeQueue.items.isEmpty) {
        await _reconcileProductCatalogWithCloud(cloud);
      }
      // Reconciliation can await local storage or enqueue a newer snapshot.
      // Never apply the earlier server response over changes made meanwhile.
      if (localChangeQueue.localGeneration != queueGeneration ||
          syncEndpoint != requestedEndpoint ||
          syncToken != requestedToken) {
        return;
      }
      if (localChangeQueue.items.isEmpty) _seedMissingCloudScopes(cloud);
      final dirty = localChangeQueue.items
          .map((item) => item.payload['scope']?.toString() ?? '')
          .toSet();
      final protectedKeys = <String, List<String>>{
        'clients': ['clients'],
        'stock': ['stockItems', 'stockMovements'],
        'products': ['products'],
        'deliveries': ['deliveries'],
        'orders': ['orders'],
        'manualDeals': ['manualDeals', 'manualDealHeaders'],
        'finance': ['transactions', 'closedPeriods', 'financeSettings'],
        'appointments': ['appointments'],
        'serviceCatalog': ['serviceCatalog'],
        'workspace': ['notes', 'revenuePlans'],
        'dashboardNotes': ['notes'],
        'revenuePlans': ['revenuePlans'],
        'knowledgeBase': ['knowledge', 'knowledgeVersions'],
        'messages': ['messageSettings'],
        'auditOnly': ['audit'],
      };
      // Keep local edits intact while allowing unrelated server sections to load.
      final filtered = Map<String, dynamic>.from(cloud);
      for (final scope in dirty) {
        for (final key in protectedKeys[scope] ?? const <String>[]) {
          filtered.remove(key);
        }
      }
      for (final entry in snapshot.revisions.entries) {
        if (!dirty.any((scope) => _revisionScope(scope) == entry.key)) {
          _cloudRevisions[entry.key] = entry.value;
        }
      }
      if (filtered.isEmpty) return;
      List<Map<String, dynamic>> objects(String key) =>
          (filtered[key] as List? ?? const [])
              .whereType<Map>()
              .map((value) => Map<String, dynamic>.from(value))
              .toList();
      final cloudClients = objects('clients');
      if (filtered.containsKey('clients')) {
        clients
          ..clear()
          ..addAll(cloudClients.map(Client.fromJson));
      }
      final cloudStock = objects('stockItems');
      if (filtered.containsKey('stockItems')) {
        stockItems
          ..clear()
          ..addAll(cloudStock.map(StockItem.fromJson));
      }
      final cloudMovements = objects('stockMovements');
      if (filtered.containsKey('stockMovements')) {
        stockMovements
          ..clear()
          ..addAll(cloudMovements.map(StockMovement.fromJson));
      }
      final cloudProducts = objects('products');
      if (filtered.containsKey('products')) {
        products
          ..clear()
          ..addAll(cloudProducts.map(Product.fromJson));
      }
      _normalizeProductSkus();
      _fillAvitoItemIds();
      final cloudDeliveries = objects('deliveries');
      if (filtered.containsKey('deliveries')) {
        deliveries
          ..clear()
          ..addAll(cloudDeliveries.map(Delivery.fromJson));
      }
      _mergeDuplicateDeliveries(persist: false);
      final cloudOrders = objects('orders');
      if (filtered.containsKey('orders')) {
        orders
          ..clear()
          ..addAll(cloudOrders.map(Order.fromJson));
      }
      final cloudDeals = filtered['manualDeals'];
      if (cloudDeals is List) {
        manualDealRows = cloudDeals
            .whereType<List>()
            .map((row) => row.map((value) => value.toString()).toList())
            .toList();
        _recalculateManualDeals();
        _rebuildDealRows();
      }
      final cloudTransactions = objects('transactions');
      if (filtered.containsKey('transactions')) {
        businessTransactions = cloudTransactions;
      }
      final cloudClosed = objects('closedPeriods');
      if (filtered.containsKey('closedPeriods')) {
        closedAccountingPeriods
          ..clear()
          ..addAll(cloudClosed);
        closedAccountingPeriod = closedAccountingPeriods.isEmpty
            ? null
            : closedAccountingPeriods.last;
      }
      final cloudAppointments = objects('appointments');
      if (filtered.containsKey('appointments') && !_usesGoogleCalendar) {
        calendarEvents = cloudAppointments;
      }
      final cloudCatalog = objects('serviceCatalog');
      if (filtered.containsKey('serviceCatalog')) {
        serviceCatalog = cloudCatalog
            .map(ServiceCatalogItem.fromJson)
            .where((item) => item.name.trim().isNotEmpty)
            .toList();
        _migrateLegacyServicesToCatalog();
      }
      final cloudNotes = objects('notes');
      if (filtered.containsKey('notes')) {
        dashboardNotes
          ..clear()
          ..addAll(cloudNotes.map(StickyNote.fromJson).take(8));
      }
      final cloudPlans = objects('revenuePlans');
      if (filtered.containsKey('revenuePlans')) {
        revenuePlans
          ..clear()
          ..addAll(cloudPlans.map(DashboardRevenuePlan.fromJson));
      }
      final cloudFinanceSettings = filtered['financeSettings'];
      if (cloudFinanceSettings is Map) {
        final categories = cloudFinanceSettings['categories'];
        if (categories is List && categories.isNotEmpty) {
          accountingCategories = categories
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList();
        }
      }
      final cloudMessageSettings = filtered['messageSettings'];
      if (cloudMessageSettings is Map) {
        final templates = cloudMessageSettings['quickReplyTemplates'];
        if (templates is List && templates.isNotEmpty) {
          quickReplyTemplates = templates
              .map((value) => value.toString())
              .toList();
        }
        final assignees = cloudMessageSettings['assignees'];
        if (assignees is Map) {
          messageAssignees
            ..clear()
            ..addAll(
              assignees.map(
                (key, value) => MapEntry(key.toString(), value.toString()),
              ),
            );
        }
        final tags = cloudMessageSettings['tags'];
        if (tags is Map) {
          messageTags
            ..clear()
            ..addAll(
              tags.map(
                (key, value) => MapEntry(
                  key.toString(),
                  (value as List? ?? const [])
                      .map((tag) => tag.toString())
                      .toList(),
                ),
              ),
            );
        }
        final queue = cloudMessageSettings['pendingMessages'];
        if (queue is List) {
          pendingMessages
            ..clear()
            ..addAll(
              queue.whereType<Map>().map(
                (item) => Map<String, String>.from(
                  item.map(
                    (key, value) => MapEntry(key.toString(), value.toString()),
                  ),
                ),
              ),
            );
        }
        final vkAppointmentMessages =
            cloudMessageSettings['vkAppointmentMessageIds'];
        if (vkAppointmentMessages is Map) {
          _vkAppointmentMessageIds
            ..clear()
            ..addEntries(
              vkAppointmentMessages.entries.map((entry) {
                final value = entry.value;
                final messageId = value is num
                    ? value.toInt()
                    : int.tryParse(value.toString());
                return messageId == null
                    ? null
                    : MapEntry(entry.key.toString(), messageId);
              }).whereType<MapEntry<String, int>>(),
            );
        }
        final summaryValue = cloudMessageSettings['vkSummaryMessageId'];
        if (summaryValue != null && summaryValue.toString().isNotEmpty) {
          _vkSummaryMessageId = summaryValue is num
              ? summaryValue.toInt()
              : int.tryParse(summaryValue.toString());
        }
      }
      final cloudAudit = filtered['audit'];
      if (cloudAudit is List) {
        auditEntries
          ..clear()
          ..addAll(
            cloudAudit.whereType<Map>().map(
              (item) => AuditEntry.fromJson(Map<String, dynamic>.from(item)),
            ),
          );
      }
      final cloudKnowledge = objects('knowledge');
      final cloudKnowledgeText = cloudKnowledge.isEmpty
          ? ''
          : cloudKnowledge.first['content']?.toString().trim() ?? '';
      if (cloudKnowledgeText.isNotEmpty) knowledgeBase = cloudKnowledgeText;
      if (filtered.containsKey('serviceCatalog')) {
        await _syncServiceKnowledge(
          source: 'синхронизация услуг из облака',
          sync: false,
        );
      }
      final cloudKnowledgeVersions = objects('knowledgeVersions');
      if (filtered.containsKey('knowledgeVersions')) {
        knowledgeVersions
          ..clear()
          ..addAll(cloudKnowledgeVersions.map(KnowledgeBaseVersion.fromJson));
      }
      await _saveServices();
      await _saveManualDeals();
      await _saveMessageMeta(sync: false);
      await _saveAccountingCategories(sync: false);
      // _crmDataLoaded is intentionally still false during startup, so save
      // the restored cache explicitly without enabling early user writes.
      await prefs.setString(
        'crm_clients',
        jsonEncode(clients.map((item) => item.toJson()).toList()),
      );
      await prefs.setString(
        'crm_stock',
        jsonEncode(stockItems.map((item) => item.toJson()).toList()),
      );
      await prefs.setString(
        'crm_stock_movements',
        jsonEncode(stockMovements.map((item) => item.toJson()).toList()),
      );
      await prefs.setString(
        'business_transactions',
        jsonEncode(businessTransactions),
      );
      await prefs.setString(
        'closed_accounting_periods',
        jsonEncode(closedAccountingPeriods),
      );
      await prefs.setString(
        'calendar_events_cache',
        jsonEncode(calendarEvents),
      );
      await _recordIncomingAppointments(calendarEvents);
      await _saveWorkspaceData(sync: false);
      await _saveKnowledgeBase(
        source: 'Восстановление из облака',
        addVersion: false,
        sync: false,
      );
      lastSheetsSync = DateTime.now();
      await prefs.setString(
        'sheets_last_sync',
        lastSheetsSync!.toIso8601String(),
      );
    } catch (error) {
      // The local cache remains usable; this is not an error that can erase it.
      CrmLogger.error(
        'Не удалось восстановить облачное рабочее пространство',
        error: error,
        name: 'crm.cloud',
      );
    }
  }

  /// На первом компьютере данные могли существовать только локально. Если
  /// сервер ещё не получил конкретный раздел, отправляем его снимок один раз.
  /// Наличие ключа в ответе (даже с пустым списком) означает, что сервер уже
  /// является источником истины и локальный кэш не отправляется поверх него.
  void _seedMissingCloudScopes(Map<String, dynamic> cloud) {
    void seed({
      required String cloudKey,
      required String entity,
      required String details,
      required bool hasLocalData,
    }) {
      if (cloud.containsKey(cloudKey) || !hasLocalData) return;
      _enqueueCloudSnapshot(entity, details);
    }

    seed(
      cloudKey: 'clients',
      entity: 'Клиент',
      details: 'Первичная автоматическая выгрузка клиентов',
      hasLocalData: clients.isNotEmpty,
    );
    seed(
      cloudKey: 'stockItems',
      entity: 'Склад',
      details: 'Первичная автоматическая выгрузка склада',
      hasLocalData: stockItems.isNotEmpty || stockMovements.isNotEmpty,
    );
    seed(
      cloudKey: 'products',
      entity: 'Товар на продажу',
      details: 'Первичная автоматическая выгрузка товаров',
      hasLocalData: products.isNotEmpty,
    );
    seed(
      cloudKey: 'deliveries',
      entity: 'Поставка',
      details: 'Первичная автоматическая выгрузка поставок',
      hasLocalData: deliveries.isNotEmpty,
    );
    seed(
      cloudKey: 'orders',
      entity: 'Заказ',
      details: 'Первичная автоматическая выгрузка заказов',
      hasLocalData: orders.isNotEmpty,
    );
    seed(
      cloudKey: 'manualDeals',
      entity: 'Сделка',
      details: 'Первичная автоматическая выгрузка сделок',
      hasLocalData: manualDealRows.isNotEmpty,
    );
    seed(
      cloudKey: 'transactions',
      entity: 'Бухгалтерия',
      details: 'Первичная автоматическая выгрузка бухгалтерии',
      hasLocalData:
          businessTransactions.isNotEmpty || closedAccountingPeriods.isNotEmpty,
    );
    seed(
      cloudKey: 'serviceCatalog',
      entity: 'Справочник услуг',
      details: 'Первичная автоматическая выгрузка услуг',
      hasLocalData: serviceCatalog.isNotEmpty,
    );
    if (!_usesGoogleCalendar) {
      seed(
        cloudKey: 'appointments',
        entity: 'Запись',
        details: 'Первичная автоматическая выгрузка записей',
        hasLocalData: calendarEvents.isNotEmpty,
      );
    }
  }

  /// После перехода со старой версии в очереди могло не быть уже созданных
  /// товаров. Один раз сверяем их с серверным снимком: передаём только
  /// отсутствующие или более новые локальные карточки. Удаления намеренно не
  /// отправляем, чтобы старый кэш не мог снять с сервера чужой товар.
  Future<void> _reconcileProductCatalogWithCloud(
    Map<String, dynamic> cloud,
  ) async {
    const marker = 'crm_products_reconciled_v1';
    if (prefs.getBool(marker) == true ||
        products.isEmpty ||
        !cloud.containsKey('products')) {
      return;
    }
    final remote = cloud['products'];
    if (remote is! List) return;
    final remoteUpdatedAt = <String, int>{
      for (final value in remote.whereType<Map>())
        if (value['id']?.toString().isNotEmpty ?? false)
          value['id'].toString():
              (value['updatedAt'] as num?)?.toInt() ??
              int.tryParse(value['updatedAt']?.toString() ?? '') ??
              0,
    };
    final hasNewerLocalProduct = products.any(
      (product) =>
          !remoteUpdatedAt.containsKey(product.id) ||
          product.updatedAt > (remoteUpdatedAt[product.id] ?? 0),
    );
    await prefs.setBool(marker, true);
    if (!hasNewerLocalProduct) return;

    final payload = _syncPayload('Товар на продажу')
      ..['deletedIds'] = const <String>[];
    localChangeQueue.enqueue(
      entity: 'Товар на продажу',
      details: 'Автоматическая сверка каталога товаров',
      payload: payload,
    );
    unawaited(_saveCrmData());
    _scheduleAutomaticSync(delay: const Duration(milliseconds: 500));
  }

  Future<void> _refreshWorkspaceFromCloud() async {
    if (_workspaceRefreshInProgress ||
        _workspaceSaveInProgress ||
        !_crmDataLoaded ||
        _session == null ||
        pendingChangesSyncing) {
      return;
    }
    _workspaceRefreshInProgress = true;
    try {
      await _restoreCloudWorkspaceIfAvailable();
      if (mounted) setState(() {});
    } finally {
      _workspaceRefreshInProgress = false;
    }
    // Значок «на Авито» обновляем отдельно после синхронизации товаров:
    // список SKU фида приходит с сервера, данные для него не в workspace.
    unawaited(_refreshFeedSkus());
    unawaited(_refreshAvitoCatalog());
  }

  /// Загружает каталог отдельным запросом. Это намеренно не ждёт синхронизации
  /// заметок, сообщений или других разделов: на новом Windows-компьютере
  /// товары должны появляться сразу после входа.
  Future<int> _refreshProductsFromCloud({bool force = false}) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) {
      throw StateError('Войдите в общую CRM по PIN.');
    }
    if (_productCloudRefreshInProgress || (!force && products.isNotEmpty)) {
      return products.length;
    }
    _productCloudRefreshInProgress = true;
    try {
      final remoteProducts = await service.readProducts(session.token);
      if (!mounted || (!force && products.isNotEmpty)) return products.length;
      products
        ..clear()
        ..addAll(remoteProducts.map(Product.fromJson));
      _normalizeProductSkus();
      _fillAvitoItemIds();
      await _saveCrmData();
      if (mounted) setState(() {});
      return products.length;
    } catch (error) {
      CrmLogger.error(
        'Не удалось загрузить товары с сервера',
        error: error,
        name: 'crm.products',
      );
      rethrow;
    } finally {
      _productCloudRefreshInProgress = false;
    }
  }

  /// Обновляет список SKU товаров, которые есть в фиде автозагрузки Авито.
  /// Значок «на Авито» в разделе «Товары» строится по этому списку; если
  /// сервер недоступен, список остаётся прежним (последним известным).
  Future<void> _refreshFeedSkus() async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return;
    try {
      final result = await service.avitoFeedSkus(session.token);
      final skus = result['skus'];
      if (skus is! List) return;
      feedSkus
        ..clear()
        ..addAll(skus.map((value) => value.toString()));
      feedSkusLoaded = true;
      if (mounted) setState(() {});
    } catch (_) {
      // Офлайн или сервер недоступен: оставляем последний известный список.
    }
  }

  Future<void> _refreshProductAvitoExpenses({bool force = false}) async {
    final userId = '${_activeAvitoAccount?['userId'] ?? ''}';
    if (_avitoExpenseProfile != userId) {
      _avitoExpenseProfile = userId;
      _avitoExpenseState = null;
      _avitoExpensesFetchedAt = null;
    }
    attachAvitoExpenses(products, _avitoExpenseState, userId);
    final service = _authService;
    final session = _session;
    if (service == null || session == null || _avitoExpensesLoading) return;
    if (!force &&
        _avitoExpensesFetchedAt != null &&
        DateTime.now().difference(_avitoExpensesFetchedAt!) <
            const Duration(minutes: 1))
      return;
    _avitoExpensesLoading = true;
    _avitoExpensesFetchedAt = DateTime.now();
    try {
      final result = await service.avitoSyncStatus(session.token);
      if (!mounted || '${_activeAvitoAccount?['userId'] ?? ''}' != userId)
        return;
      _avitoExpenseState = result;
      attachAvitoExpenses(products, result, userId);
      await prefs.setString('crm_avito_expenses_$userId', jsonEncode(result));
      if (mounted) setState(() {});
    } catch (_) {
      // Read-only cache keeps the last confirmed period visible while offline.
      if (_avitoExpenseState == null) {
        try {
          final raw = prefs.getString('crm_avito_expenses_$userId');
          if (raw != null)
            _avitoExpenseState = Map<String, dynamic>.from(jsonDecode(raw));
          attachAvitoExpenses(products, _avitoExpenseState, userId);
          if (mounted) setState(() {});
        } catch (_) {}
      }
    } finally {
      _avitoExpensesLoading = false;
    }
  }

  /// Диагностический лог приложения (временный, для разбора зависаний).
}
