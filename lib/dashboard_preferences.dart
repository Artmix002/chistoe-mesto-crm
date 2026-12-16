// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardPreferences on _DashboardState {
  Future<void> _loadPrefs() async {
    prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final motion = prefs.getString(CrmMotion.key);
    CrmMotion.current.value =
        CrmMotion.values.where((v) => v.name == motion).firstOrNull ??
        CrmMotion.standard;
    dashboardBackground = DashboardBackground.fromPreference(
      prefs.getString(DashboardBackground.preferenceKey),
    );
    blockOrder = {
      ...?prefs.getStringList('dashboard_blocks')?.where(blockOrder.contains),
      ...blockOrder,
    }.toList();
    compactBlocks = prefs.getStringList('dashboard_half_width')?.toSet() ?? {};
    final savedSeries = prefs.getStringList('dashboard_chart_series');
    if (savedSeries != null) {
      dashboardChartSeries = OverviewSeries.values
          .where((series) => savedSeries.contains(series.name))
          .toSet();
    }
    final savedTheme = prefs.getBool('dark_mode') ?? false;
    sidebarCollapsed = prefs.getBool('crm_sidebar_collapsed') ?? false;
    deletedProductIds.addAll(
      prefs.getStringList('crm_deleted_products') ?? const [],
    );
    deletedDeliveryIds.addAll(
      prefs.getStringList('crm_deleted_deliveries') ?? const [],
    );
    deletedOrderIds.addAll(
      prefs.getStringList('crm_deleted_orders') ?? const [],
    );
    ordersAvitoSyncedAt = prefs.getInt('crm_orders_synced_at') ?? 0;
    if (savedTheme != widget.darkMode) widget.onThemeChanged(savedTheme);
    // При входе через общий CRM-сервер ключи интеграций остаются только на
    // сервере. Не трогаем локальную связку ключей при каждом запуске — это
    // исключает лишний системный запрос macOS и не выдаёт секреты сотруднику.
    await _loadSecureTokens();
    if (!mounted) return;
    currentRole = prefs.getString('crm_role') ?? 'Владелец';
    if (currentRole == 'Просмотр') currentRole = 'Только просмотр';
    const roles = {
      'Владелец',
      'Администратор',
      'Мастер',
      'Бухгалтер',
      'Только просмотр',
    };
    if (!roles.contains(currentRole)) currentRole = 'Владелец';
    try {
      final savedProfiles = prefs.getString('crm_user_profiles');
      if (savedProfiles != null) {
        final restored = (jsonDecode(savedProfiles) as List)
            .whereType<Map>()
            .map(
              (item) => UserProfile.fromJson(Map<String, dynamic>.from(item)),
            )
            .where(
              (profile) =>
                  profile.id.isNotEmpty && roles.contains(profile.role),
            )
            .toList();
        if (restored.isNotEmpty) userProfiles = restored;
      }
    } catch (_) {}
    if (!userProfiles.any((profile) => profile.role == 'Владелец')) {
      userProfiles.insert(
        0,
        UserProfile(id: 'owner', name: 'Владелец', role: 'Владелец'),
      );
    }
    currentUserId = prefs.getString('crm_current_user') ?? currentUserId;
    final selectedUser = userProfiles.cast<UserProfile?>().firstWhere(
      (profile) => profile?.id == currentUserId && profile!.active,
      orElse: () => null,
    );
    final activeUser =
        selectedUser ??
        userProfiles.firstWhere(
          (profile) => profile.active,
          orElse: () => userProfiles.first,
        );
    currentUserId = activeUser.id;
    _loadSidebarPreferences();
    currentRole = activeUser.role;
    await _initializeAuth();
    if (!mounted) return;
    _loadContentDrafts();
    if (_session == null) {
      preferencesLoaded = true;
      return;
    }
    try {
      final queued = prefs.getString('pending_messages');
      if (queued != null) {
        pendingMessages.addAll(
          (jsonDecode(queued) as List).whereType<Map>().map(
            (e) => preparePendingMessage(Map<String, String>.from(e)),
          ),
        );
      }
    } catch (_) {}
    try {
      final savedChanges = prefs.getString('pending_changes');
      if (savedChanges != null) {
        localChangeQueue.load(jsonDecode(savedChanges) as List);
      }
    } catch (_) {}
    try {
      final savedNotifications = prefs.getString('crm_notifications');
      if (savedNotifications != null) {
        notifications.addAll(
          (jsonDecode(savedNotifications) as List).whereType<Map>().map(
            (item) => CrmNotification.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }
    } catch (_) {}
    notifications.removeWhere(
      (notification) => notification.title != 'Новая запись',
    );
    await prefs.setString(
      'crm_notifications',
      jsonEncode(notifications.map((item) => item.toJson()).toList()),
    );
    final savedSync = prefs.getString('sheets_last_sync');
    if (savedSync != null) lastSheetsSync = DateTime.tryParse(savedSync);
    lastDealsSync = DateTime.tryParse(prefs.getString('deals_last_sync') ?? '');
    lastDealsSheet = prefs.getString('deals_last_sheet');
    lastAccountingSync = DateTime.tryParse(
      prefs.getString('accounting_last_sync') ?? '',
    );
    lastExpensesSync = DateTime.tryParse(
      prefs.getString('expenses_last_sync') ?? '',
    );
    final savedClosedPeriods = prefs.getString('closed_accounting_periods');
    if (savedClosedPeriods != null) {
      try {
        closedAccountingPeriods.addAll(
          (jsonDecode(savedClosedPeriods) as List).whereType<Map>().map(
            (item) => Map<String, dynamic>.from(item),
          ),
        );
      } catch (_) {}
    }
    final savedClosed = prefs.getString('closed_accounting_period');
    if (savedClosed != null && closedAccountingPeriods.isEmpty) {
      try {
        closedAccountingPeriods.add(
          Map<String, dynamic>.from(jsonDecode(savedClosed)),
        );
      } catch (_) {}
    }
    if (closedAccountingPeriods.isNotEmpty) {
      closedAccountingPeriod = closedAccountingPeriods.last;
    }
    final savedServices = prefs.getStringList('available_services');
    final savedTemplates = prefs.getStringList('quick_reply_templates');
    if (savedTemplates != null && savedTemplates.isNotEmpty) {
      quickReplyTemplates = savedTemplates;
    }
    readMessageDialogs.addAll(
      prefs.getStringList('read_message_dialogs') ?? const [],
    );
    sentAppointmentReminderKeys.addAll(
      prefs.getStringList('sent_appointment_reminders') ?? const [],
    );
    try {
      final savedAssignees = prefs.getString('message_assignees');
      if (savedAssignees != null) {
        messageAssignees.addAll(
          Map<String, String>.from(jsonDecode(savedAssignees)),
        );
      }
      final savedTags = prefs.getString('message_tags');
      if (savedTags != null) {
        (jsonDecode(savedTags) as Map).forEach(
          (k, v) => messageTags[k.toString()] = (v as List)
              .map((x) => x.toString())
              .toList(),
        );
      }
      final savedVkAppointmentMessages = prefs.getString(
        'messenger_vk_appointment_messages',
      );
      if (savedVkAppointmentMessages != null) {
        final restored = jsonDecode(savedVkAppointmentMessages);
        if (restored is Map) {
          restored.forEach((key, value) {
            final messageId = value is num
                ? value.toInt()
                : int.tryParse(value.toString());
            if (messageId != null) {
              _vkAppointmentMessageIds[key.toString()] = messageId;
            }
          });
        }
      }
      _vkSummaryMessageId = prefs.getInt('messenger_vk_summary_message_id');
    } catch (_) {}
    final savedCategories = prefs.getStringList('accounting_categories');
    if (savedCategories != null && savedCategories.isNotEmpty) {
      accountingCategories = savedCategories;
    }
    try {
      final savedClients = prefs.getString('crm_clients');
      if (savedClients != null) {
        clients.addAll(
          (jsonDecode(savedClients) as List).whereType<Map>().map(
            (e) => Client.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      final savedStock = prefs.getString('crm_stock');
      if (savedStock != null) {
        stockItems.addAll(
          (jsonDecode(savedStock) as List).whereType<Map>().map(
            (e) => StockItem.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      final savedMoves = prefs.getString('crm_stock_movements');
      if (savedMoves != null) {
        stockMovements.addAll(
          (jsonDecode(savedMoves) as List).whereType<Map>().map(
            (e) => StockMovement.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      final savedProducts = prefs.getString('crm_products');
      if (savedProducts != null) {
        products.addAll(
          (jsonDecode(savedProducts) as List).whereType<Map>().map(
            (e) => Product.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      final savedDraft = prefs.getString('crm_product_draft');
      if (savedDraft != null) {
        try {
          productDraft = Product.fromJson(
            Map<String, dynamic>.from(jsonDecode(savedDraft) as Map),
          );
        } catch (_) {}
      }
      products.removeWhere(
        (item) =>
            item.name.trim().isEmpty &&
            item.sku.trim().isEmpty &&
            item.marketplaceUrl.trim().isEmpty &&
            item.quantity == 0 &&
            item.photos.isEmpty,
      );
      _normalizeProductSkus();
      _fillAvitoItemIds();
      final savedDeliveries = prefs.getString('crm_deliveries');
      if (savedDeliveries != null) {
        deliveries.addAll(
          (jsonDecode(savedDeliveries) as List).whereType<Map>().map(
            (e) => Delivery.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      _mergeDuplicateDeliveries(persist: false);
      final savedOrders = prefs.getString('crm_orders');
      if (savedOrders != null) {
        orders.addAll(
          (jsonDecode(savedOrders) as List).whereType<Map>().map(
            (e) => Order.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
      final savedAudit = prefs.getString('crm_audit');
      if (savedAudit != null) {
        auditEntries.addAll(
          (jsonDecode(savedAudit) as List).whereType<Map>().map(
            (e) => AuditEntry.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      }
    } catch (error) {
      CrmLogger.error(
        'Не удалось прочитать локальные данные CRM: клиенты не изменены',
        error: error,
        name: 'crm.persistence',
      );
    }
    final savedTransactions = prefs.getString('business_transactions');
    if (savedTransactions != null) {
      try {
        businessTransactions = (jsonDecode(savedTransactions) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } catch (_) {}
    }
    if (savedServices != null && savedServices.isNotEmpty) {
      availableServices = savedServices;
    }
    try {
      final savedDurations = prefs.getString('service_durations');
      if (savedDurations != null) {
        serviceDurations = (jsonDecode(savedDurations) as Map).map(
          (key, value) => MapEntry(
            key.toString(),
            (value as num?)?.toDouble() ??
                double.tryParse(value.toString().replaceAll(',', '.')) ??
                0,
          ),
        )..removeWhere((_, hours) => hours <= 0);
      }
    } catch (_) {}
    try {
      final savedCatalog = prefs.getString('service_catalog');
      if (savedCatalog != null) {
        final restored = (jsonDecode(savedCatalog) as List)
            .whereType<Map>()
            .map(
              (item) =>
                  ServiceCatalogItem.fromJson(Map<String, dynamic>.from(item)),
            )
            .where((item) => item.name.trim().isNotEmpty)
            .toList();
        if (restored.isNotEmpty) serviceCatalog = restored;
      }
    } catch (_) {}
    _migrateLegacyServicesToCatalog();
    try {
      final savedNotes = prefs.getString('dashboard_notes');
      if (savedNotes != null) {
        dashboardNotes.addAll(
          (jsonDecode(savedNotes) as List)
              .whereType<Map>()
              .map(
                (item) => StickyNote.fromJson(Map<String, dynamic>.from(item)),
              )
              .take(8),
        );
      }
      final savedPlans = prefs.getString('dashboard_revenue_plans');
      if (savedPlans != null) {
        revenuePlans.addAll(
          (jsonDecode(savedPlans) as List).whereType<Map>().map(
            (item) =>
                DashboardRevenuePlan.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }
      final savedKnowledge = prefs.getString('knowledge_base');
      if (savedKnowledge != null && savedKnowledge.trim().isNotEmpty) {
        knowledgeBase = savedKnowledge;
      }
      await _syncServiceKnowledge(source: 'синхронизация справочника услуг');
      final savedKnowledgeVersions = prefs.getString('knowledge_versions');
      if (savedKnowledgeVersions != null) {
        knowledgeVersions.addAll(
          (jsonDecode(savedKnowledgeVersions) as List).whereType<Map>().map(
            (item) =>
                KnowledgeBaseVersion.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }
      final savedAiSettings = prefs.getString('ai_settings');
      if (savedAiSettings != null) {
        aiSettings = AiSettings.fromJson(
          Map<String, dynamic>.from(jsonDecode(savedAiSettings) as Map),
        );
      }
      final savedConversations = prefs.getString('bot_test_conversations');
      if (savedConversations != null && aiSettings.storeConversationText) {
        botConversations.addAll(
          (jsonDecode(savedConversations) as List).whereType<Map>().map(
            (item) => BotConversation.fromJson(Map<String, dynamic>.from(item)),
          ),
        );
      }
      selectedBotConversationId = prefs.getString('bot_selected_conversation');
    } catch (error) {
      CrmLogger.error(
        'Не удалось прочитать рабочее пространство CRM',
        error: error,
        name: 'crm.workspace',
      );
    }
    calendarId = prefs.getString('calendar_id') ?? 'primary';
    calendarName = prefs.getString('calendar_name') ?? 'Основной календарь';
    try {
      final cachedCalendar = prefs.getString('calendar_events_cache');
      if (cachedCalendar != null) {
        calendarEvents = (jsonDecode(cachedCalendar) as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    } catch (_) {}
    _seenAppointmentIds.addAll(
      prefs.getStringList('seen_appointment_ids') ?? const [],
    );
    _appointmentNotificationsReady =
        prefs.getBool('appointment_notifications_ready') ?? false;
    _loadAvitoAccountsFromPrefs();
    _loadAvitoAiCache();
    await _loadSecureAvitoAccounts();
    // Сделки из листа нужны для накопительного бизнес-счёта уже на первом
    // экране. Запрос к другому листу может отменить обновление «Августа»,
    // поэтому сначала восстанавливаем последнюю подтверждённую копию, а затем
    // заменяем её свежими данными после успешной синхронизации.
    try {
      final cachedDeals = prefs.getString('cached_deals');
      if (cachedDeals != null) {
        final cachedRows = (jsonDecode(cachedDeals) as List)
            .whereType<List>()
            .map((row) => row.map((cell) => cell.toString()).toList())
            .toList();
        syncedDealRows = [
          for (final (index, row) in cachedRows.indexed)
            _archiveDealWithId(row, index),
        ];
      }
    } catch (_) {
      // При повреждённом кэше CRM продолжит загрузку непосредственно из Sheets.
      syncedDealRows = [];
    }
    try {
      final cachedExpenses = prefs.getString('cached_expenses');
      if (cachedExpenses != null) {
        expenseSheetRows = (jsonDecode(cachedExpenses) as List)
            .whereType<List>()
            .map((row) => row.map((cell) => cell.toString()).toList())
            .toList();
      }
    } catch (_) {
      expenseSheetRows = [];
    }
    try {
      final savedManual = prefs.getString('manual_deal_rows');
      if (savedManual != null) {
        manualDealRows = (jsonDecode(savedManual) as List)
            .map((row) => (row as List).map((cell) => cell.toString()).toList())
            .toList();
        _recalculateManualDeals();
      }
    } catch (_) {
      manualDealRows = [];
    }
    // Older builds exported manual deals to Documents but could lose the
    // preferences entry during an upgrade. Recover the newest export only
    // when the persisted collection is absent/empty.
    if (manualDealRows.isEmpty) {
      await _restoreManualDealsFromExport();
    }
    // When protected cloud synchronisation is configured, operational CRM_*
    // sheets are the source of truth for a fresh computer. We never overwrite
    // a device that still has unsent local changes.
    await _restoreCloudWorkspaceIfAvailable();
    // Бейджи «на Авито»: загружаем список SKU фида даже на старте, когда
    // очередь ещё не синхронизировалась и _refreshWorkspaceFromCloud может
    // выйти раньше времени.
    unawaited(_refreshFeedSkus());
    if (!mounted) return;
    setState(() {
      wrapDealText = prefs.getBool("wrap") ?? true;
      final savedWidths = prefs.getString('widths');
      if (savedWidths != null) {
        try {
          final decoded = jsonDecode(savedWidths) as Map;
          dealColWidths = decoded.map(
            (k, v) => MapEntry(int.parse(k.toString()), (v as num).toDouble()),
          );
        } catch (_) {
          dealColWidths = {};
        }
      }
      visibleDealCols =
          (prefs.getStringList("cols") ??
                  [
                    "0",
                    "1",
                    "2",
                    "4",
                    "5",
                    "6",
                    "9",
                    "11",
                    "13",
                    "12",
                    "14",
                    "15",
                    "16",
                  ])
              .map(int.parse)
              .where(
                (index) => !_DashboardState._hiddenDealColumns.contains(index),
              )
              .toSet();
      messengerConnected['telegram'] =
          prefs.getBool('messenger_telegram') ?? false;
      messengerConnected['vk'] = prefs.getBool('messenger_vk') ?? false;
      messengerConnected['instagram'] =
          prefs.getBool('messenger_instagram') ?? false;
      for (final key in messengerConnected.keys) {
        if (messengerConnected[key]!) messengerStatus[key] = 'Подключён';
      }
      avitoConnected = false;
      avitoStatus = avitoAccounts.isEmpty
          ? 'Не подключён'
          : 'Подключаю аккаунт…';
      calendarConnected = calendarAccessToken != null;
      _rebuildDealRows();
    });
    if (calendarAccessToken != null) {
      _loadCalendarList();
      _loadCalendarEvents();
    }
    if (!_serverConfigurationInitialized &&
        currentRole == 'Владелец' &&
        (calendarAccessToken != null ||
            messengerSecrets.isNotEmpty ||
            avitoAccounts.any(
              (account) =>
                  (account['clientSecret']?.toString().isNotEmpty ?? false),
            ) ||
            aiApiKey.isNotEmpty)) {
      await _migrateLocalConfiguration(clearLocalSecrets: false, silent: true);
    }
    _saveManualDeals();
    if (avitoAccounts.isNotEmpty) {
      _connectAvito(silent: true);
    }
    if (messengerConnected['vk'] == true) _loadVkConversations(silent: true);
    if (messengerConnected['telegram'] == true) {
      _loadTelegramUpdates(silent: true);
    }
    if (messengerConnected['instagram'] == true) {
      _loadInstagramConversations(silent: true);
    }
    // Load remote data only after preferences (and the configured sheet ID)
    // are ready. This avoids a first-frame race with `late SharedPreferences`.
    if (mounted) {
      await _loadDeals();
      await _loadAccounting();
      await _showOnboardingIfNeeded();
    }
    // From this point writes are safe: all persisted CRM collections have
    // been loaded and the first frame cannot overwrite them with defaults.
    _crmDataLoaded = true;
    preferencesLoaded = true;
    unawaited(_syncPendingChanges(silent: true));
    unawaited(_sendScheduledAppointmentReminders());
  }
}
