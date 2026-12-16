// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardLocalStorage on _DashboardState {
  Future<void> _loadSecureTokens() async {
    try {
      // После миграции общая CRM получает только сессионный токен. Ключи
      // интеграций не считываются и не возвращаются на компьютеры сотрудников.
      if (prefs.getBool('crm_server_managed_secrets') == true) return;
      final secureAccess = await secretStore.read('calendar_access_token');
      final secureRefresh = await secretStore.read('calendar_refresh_token');
      final secureCalendarClientSecret = await secretStore.read(
        'calendar_client_secret',
      );
      final secureSyncEndpoint = await secretStore.read('sync_endpoint');
      final secureSyncToken = await secretStore.read('sync_token');
      final secureAiApiKey = await secretStore.read('ai_api_key');
      if (secureAccess != null && secureAccess.isNotEmpty) {
        calendarAccessToken = secureAccess;
      }
      if (secureRefresh != null && secureRefresh.isNotEmpty) {
        calendarRefreshToken = secureRefresh;
      }
      if (secureCalendarClientSecret != null &&
          secureCalendarClientSecret.isNotEmpty) {
        calendarClientSecret = secureCalendarClientSecret;
      }
      if (secureSyncEndpoint != null && secureSyncEndpoint.isNotEmpty) {
        syncEndpoint = secureSyncEndpoint;
      } else if (AppConfig.syncEndpoint.isNotEmpty) {
        await secretStore.write('sync_endpoint', AppConfig.syncEndpoint);
      }
      if (secureSyncToken != null && secureSyncToken.isNotEmpty) {
        syncToken = secureSyncToken;
      }
      if (secureAiApiKey != null && secureAiApiKey.isNotEmpty) {
        aiApiKey = secureAiApiKey;
      }
      if (shouldMigrateSecret(secureAccess)) {
        final legacy = prefs.getString('calendar_access_token');
        if (legacy != null && legacy.isNotEmpty) {
          await secretStore.write('calendar_access_token', legacy);
          calendarAccessToken = legacy;
        }
        await prefs.remove('calendar_access_token');
      }
      if (shouldMigrateSecret(secureRefresh)) {
        final legacy = prefs.getString('calendar_refresh_token');
        if (legacy != null && legacy.isNotEmpty) {
          await secretStore.write('calendar_refresh_token', legacy);
          calendarRefreshToken = legacy;
        }
        await prefs.remove('calendar_refresh_token');
      }
      await prefs.remove('calendar_access_token');
      await prefs.remove('calendar_refresh_token');
      for (final channel in ['telegram', 'vk', 'instagram']) {
        final key = 'messenger_${channel}_token';
        final secure = await secretStore.read(key);
        final legacy = prefs.getString(key);
        final value = secure ?? legacy;
        if (value != null && value.isNotEmpty) {
          messengerSecrets[channel] = value;
          if (secure == null) await secretStore.write(key, value);
          await prefs.remove(key);
        }
      }
    } catch (error) {
      CrmLogger.error(
        'Не удалось завершить миграцию защищённых настроек',
        error: error,
        name: 'crm.security',
      );
    }
  }

  String _messengerToken(String channel) => messengerSecrets[channel] ?? '';

  Future<Map<String, dynamic>> _proxyIntegration(
    String action,
    Map<String, dynamic> payload,
  ) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) {
      throw StateError('Войдите в общую CRM, чтобы использовать интеграцию.');
    }
    final response = await service.proxy(session.token, {
      'action': action,
      'payload': payload,
    });
    final body = response['body'];
    if (body is! Map) {
      throw StateError('CRM-сервер вернул некорректный ответ интеграции.');
    }
    return Map<String, dynamic>.from(body);
  }

  Future<void> _saveMessageMeta({bool sync = true}) async {
    await prefs.setString('message_assignees', jsonEncode(messageAssignees));
    await prefs.setString('message_tags', jsonEncode(messageTags));
    await prefs.setStringList('quick_reply_templates', quickReplyTemplates);
    await prefs.setStringList(
      'read_message_dialogs',
      readMessageDialogs.toList(),
    );
    await prefs.setString('pending_messages', jsonEncode(pendingMessages));
    await prefs.setString(
      'messenger_vk_appointment_messages',
      jsonEncode(_vkAppointmentMessageIds),
    );
    if (_vkSummaryMessageId == null) {
      await prefs.remove('messenger_vk_summary_message_id');
    } else {
      await prefs.setInt(
        'messenger_vk_summary_message_id',
        _vkSummaryMessageId!,
      );
    }
    if (sync && _crmDataLoaded) {
      _enqueueCloudSnapshot('Сообщения', 'Обновлены общие настройки сообщений');
    }
  }

  Future<void> _backupLocalData() async {
    if (!_canEdit('admin')) return;
    final dir = await getApplicationDocumentsDirectory();
    if (!mounted) return;
    final file = File(
      '${dir.path}/crm-backup-${DateTime.now().millisecondsSinceEpoch}.json',
    );
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': SheetsSchema.version,
        'createdAt': DateTime.now().toIso8601String(),
        'clients': clients.map((e) => e.toJson()).toList(),
        'stock': stockItems.map((e) => e.toJson()).toList(),
        'movements': stockMovements.map((e) => e.toJson()).toList(),
        'audit': auditEntries.map((e) => e.toJson()).toList(),
        'transactions': businessTransactions,
        'manualDeals': manualDealRows,
        'closedPeriods': closedAccountingPeriods,
        'pendingChanges': localChangeQueue.toJson(),
        'settings': {
          'role': currentRole,
          'darkMode': widget.darkMode,
          'wrapDealText': wrapDealText,
          'visibleDealCols': visibleDealCols,
          'dealColWidths': dealColWidths.map(
            (key, value) => MapEntry(key.toString(), value),
          ),
          'quickReplyTemplates': quickReplyTemplates,
          'messageAssignees': messageAssignees,
          'messageTags': messageTags,
          'availableServices': availableServices,
          'serviceDurations': serviceDurations,
          'serviceCatalog': serviceCatalog
              .map((item) => item.toJson())
              .toList(),
          'dashboardNotes': dashboardNotes
              .map((item) => item.toJson())
              .toList(),
          'revenuePlans': revenuePlans.map((item) => item.toJson()).toList(),
          'dashboardPeriod': dashboardPeriod,
          'dashboardPeriodFrom': dashboardCustomFrom?.toIso8601String(),
          'dashboardPeriodTo': dashboardCustomTo?.toIso8601String(),
          'knowledgeBase': knowledgeBase,
          'knowledgeVersions': knowledgeVersions
              .map((item) => item.toJson())
              .toList(),
          'accountingCategories': accountingCategories,
          'accountingCategoryFilter': accountingCategoryFilter,
          'calendarId': calendarId,
          'calendarName': calendarName,
          'calendarViewMode': calendarViewMode,
          'periodFilter': periodFilter,
          'customDealFrom': customFrom?.toIso8601String(),
          'customDealTo': customTo?.toIso8601String(),
          'dealsOldestFirst': dealsOldestFirst,
          'dealsKanban': dealsKanban,
          'userProfiles': userProfiles
              .map((profile) => profile.toJson())
              .toList(),
          'currentUserId': currentUserId,
        },
      }),
      flush: true,
    );
    await temporary.rename(file.path);
    final backups =
        (await dir
              .list()
              .where(
                (e) =>
                    e.path.contains('crm-backup-') && e.path.endsWith('.json'),
              )
              .toList())
          ..sort((a, b) => b.path.compareTo(a.path));
    for (final old in backups.skip(10)) {
      if (old.path != file.path && old is File) await old.delete();
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Резервная копия сохранена: ${file.path}')),
      );
    }
  }

  Future<void> _restoreLocalData() async {
    if (!_canEdit('admin')) return;
    final dir = await getApplicationDocumentsDirectory();
    if (!mounted) return;
    final files =
        (await dir
              .list()
              .where(
                (e) =>
                    e.path.contains('crm-backup-') && e.path.endsWith('.json'),
              )
              .toList())
          ..sort((a, b) => b.path.compareTo(a.path));
    if (files.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Резервных копий нет')));
      }
      return;
    }
    Map data;
    try {
      final raw = await File(files.first.path).readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Ожидался JSON-объект');
      data = decoded;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Последняя резервная копия повреждена')),
        );
      }
      return;
    }
    if (data['schemaVersion'] is num &&
        (data['schemaVersion'] as num).toInt() > SheetsSchema.version) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Резервная копия создана более новой версией CRM'),
          ),
        );
      }
      return;
    }
    clients
      ..clear()
      ..addAll(
        (data['clients'] as List? ?? []).whereType<Map>().map(
          (e) => Client.fromJson(Map<String, dynamic>.from(e)),
        ),
      );
    stockItems
      ..clear()
      ..addAll(
        (data['stock'] as List? ?? []).whereType<Map>().map(
          (e) => StockItem.fromJson(Map<String, dynamic>.from(e)),
        ),
      );
    stockMovements
      ..clear()
      ..addAll(
        (data['movements'] as List? ?? []).whereType<Map>().map(
          (e) => StockMovement.fromJson(Map<String, dynamic>.from(e)),
        ),
      );
    auditEntries
      ..clear()
      ..addAll(
        (data['audit'] as List? ?? []).whereType<Map>().map(
          (e) => AuditEntry.fromJson(Map<String, dynamic>.from(e)),
        ),
      );
    businessTransactions = (data['transactions'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    closedAccountingPeriods
      ..clear()
      ..addAll(
        (data['closedPeriods'] as List? ?? const []).whereType<Map>().map(
          (item) => Map<String, dynamic>.from(item),
        ),
      );
    if (closedAccountingPeriods.isNotEmpty) {
      closedAccountingPeriod = closedAccountingPeriods.last;
    }
    manualDealRows = (data['manualDeals'] as List? ?? [])
        .whereType<List>()
        .map((row) => row.map((cell) => cell.toString()).toList())
        .toList();
    localChangeQueue.load(data['pendingChanges'] as List? ?? const []);
    final settings = data['settings'];
    if (settings is Map) {
      final role = settings['role']?.toString();
      const allowedRoles = {
        'Владелец',
        'Администратор',
        'Мастер',
        'Бухгалтер',
        'Только просмотр',
      };
      if (role != null && allowedRoles.contains(role)) currentRole = role;
      if (settings['darkMode'] is bool) {
        final value = settings['darkMode'] as bool;
        widget.onThemeChanged(value);
        await prefs.setBool('dark_mode', value);
      }
      if (settings['wrapDealText'] is bool) {
        wrapDealText = settings['wrapDealText'] as bool;
      }
      final savedColumns = (settings['visibleDealCols'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toSet();
      if (savedColumns.isNotEmpty) {
        visibleDealCols = savedColumns.where((index) {
          return !_DashboardState._hiddenDealColumns.contains(index);
        }).toSet();
      }
      final widths = settings['dealColWidths'];
      if (widths is Map) {
        dealColWidths = widths.map(
          (key, value) => MapEntry(
            int.tryParse(key.toString()) ?? 0,
            (value as num?)?.toDouble() ?? dealColWidth,
          ),
        );
      }
      final templates = settings['quickReplyTemplates'];
      if (templates is List && templates.isNotEmpty) {
        quickReplyTemplates = templates
            .map((value) => value.toString())
            .toList();
      }
      final assignees = settings['messageAssignees'];
      if (assignees is Map) {
        messageAssignees
          ..clear()
          ..addAll(
            assignees.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
          );
      }
      final tags = settings['messageTags'];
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
      final restoredServices = settings['availableServices'];
      if (restoredServices is List && restoredServices.isNotEmpty) {
        availableServices = restoredServices
            .map((value) => value.toString().trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList();
      }
      final restoredDurations = settings['serviceDurations'];
      if (restoredDurations is Map) {
        serviceDurations = restoredDurations.map(
          (key, value) => MapEntry(
            key.toString(),
            (value as num?)?.toDouble() ??
                double.tryParse(value.toString().replaceAll(',', '.')) ??
                0,
          ),
        )..removeWhere((_, hours) => hours <= 0);
      }
      final restoredCatalog = settings['serviceCatalog'];
      if (restoredCatalog is List) {
        final catalog = restoredCatalog
            .whereType<Map>()
            .map(
              (item) =>
                  ServiceCatalogItem.fromJson(Map<String, dynamic>.from(item)),
            )
            .where((item) => item.name.trim().isNotEmpty)
            .toList();
        if (catalog.isNotEmpty) serviceCatalog = catalog;
      }
      final restoredNotes = settings['dashboardNotes'];
      if (restoredNotes is List) {
        dashboardNotes
          ..clear()
          ..addAll(
            restoredNotes
                .whereType<Map>()
                .map(
                  (item) =>
                      StickyNote.fromJson(Map<String, dynamic>.from(item)),
                )
                .take(8),
          );
      }
      final restoredPlans = settings['revenuePlans'];
      if (restoredPlans is List) {
        revenuePlans
          ..clear()
          ..addAll(
            restoredPlans.whereType<Map>().map(
              (item) => DashboardRevenuePlan.fromJson(
                Map<String, dynamic>.from(item),
              ),
            ),
          );
      }
      final restoredDashboardPeriod = settings['dashboardPeriod']?.toString();
      if (restoredDashboardPeriod != null &&
          restoredDashboardPeriod.isNotEmpty) {
        dashboardPeriod = restoredDashboardPeriod;
      }
      dashboardCustomFrom = DateTime.tryParse(
        settings['dashboardPeriodFrom']?.toString() ?? '',
      );
      dashboardCustomTo = DateTime.tryParse(
        settings['dashboardPeriodTo']?.toString() ?? '',
      );
      final restoredKnowledgeBase = settings['knowledgeBase']?.toString();
      if (restoredKnowledgeBase != null &&
          restoredKnowledgeBase.trim().isNotEmpty) {
        knowledgeBase = restoredKnowledgeBase;
      }
      final restoredKnowledgeVersions = settings['knowledgeVersions'];
      if (restoredKnowledgeVersions is List) {
        knowledgeVersions
          ..clear()
          ..addAll(
            restoredKnowledgeVersions.whereType<Map>().map(
              (item) => KnowledgeBaseVersion.fromJson(
                Map<String, dynamic>.from(item),
              ),
            ),
          );
      }
      _migrateLegacyServicesToCatalog();
      final restoredCategories = settings['accountingCategories'];
      if (restoredCategories is List && restoredCategories.isNotEmpty) {
        accountingCategories = restoredCategories
            .map((value) => value.toString().trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList();
      }
      final categoryFilter = settings['accountingCategoryFilter']?.toString();
      if (categoryFilter != null &&
          (categoryFilter == 'Все категории' ||
              accountingCategories.contains(categoryFilter))) {
        accountingCategoryFilter = categoryFilter;
      }
      final restoredCalendarId = settings['calendarId']?.toString().trim();
      if (restoredCalendarId != null && restoredCalendarId.isNotEmpty) {
        calendarId = restoredCalendarId;
      }
      final restoredCalendarName = settings['calendarName']?.toString().trim();
      if (restoredCalendarName != null && restoredCalendarName.isNotEmpty) {
        calendarName = restoredCalendarName;
      }
      const calendarModes = {'Месяц', 'Неделя', 'День', 'Список'};
      final restoredCalendarMode = settings['calendarViewMode']?.toString();
      if (restoredCalendarMode != null &&
          calendarModes.contains(restoredCalendarMode)) {
        calendarViewMode = restoredCalendarMode;
      }
      const periodFilters = {
        currentMonthPeriod,
        'Неделя',
        'Месяц',
        'Диапазон',
        'Все',
      };
      final restoredPeriodFilter = settings['periodFilter']?.toString();
      if (restoredPeriodFilter != null &&
          periodFilters.contains(restoredPeriodFilter)) {
        periodFilter = restoredPeriodFilter;
      }
      customFrom = DateTime.tryParse(
        settings['customDealFrom']?.toString() ?? '',
      );
      customTo = DateTime.tryParse(settings['customDealTo']?.toString() ?? '');
      if (settings['dealsOldestFirst'] is bool) {
        dealsOldestFirst = settings['dealsOldestFirst'] as bool;
      }
      if (settings['dealsKanban'] is bool) {
        dealsKanban = settings['dealsKanban'] as bool;
      }
      final profiles = settings['userProfiles'];
      if (profiles is List) {
        final restored = profiles
            .whereType<Map>()
            .map(
              (item) => UserProfile.fromJson(Map<String, dynamic>.from(item)),
            )
            .where((profile) => profile.id.isNotEmpty)
            .toList();
        if (restored.isNotEmpty) userProfiles = restored;
      }
      final restoredUserId = settings['currentUserId']?.toString();
      if (restoredUserId != null &&
          userProfiles.any((profile) => profile.id == restoredUserId)) {
        currentUserId = restoredUserId;
        currentRole = userProfiles
            .firstWhere((profile) => profile.id == currentUserId)
            .role;
      }
    }
    _rebuildDealRows();
    await _saveUserProfiles();
    await prefs.setString(
      'closed_accounting_periods',
      jsonEncode(closedAccountingPeriods),
    );
    if (closedAccountingPeriod != null) {
      await prefs.setString(
        'closed_accounting_period',
        jsonEncode(closedAccountingPeriod),
      );
    }
    await _savePrefs();
    await _saveServices();
    await _saveAccountingCategories();
    await _saveMessageMeta();
    await prefs.setString('calendar_id', calendarId);
    await prefs.setString('calendar_name', calendarName);
    await _saveCrmData();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Восстановлена копия: ${files.first.path}')),
      );
    }
  }

  Future<T> _withRetry<T>(
    Future<T> Function() operation, {
    int attempts = 3,
  }) async {
    Object? last;
    for (var i = 0; i < attempts; i++) {
      try {
        return await operation();
      } catch (e) {
        last = e;
        if (i + 1 < attempts) {
          await Future<void>.delayed(Duration(milliseconds: 400 * (i + 1)));
        }
      }
    }
    throw last ?? Exception('Операция не выполнена');
  }

  Future<void> _retryPendingMessages() async {
    if (pendingMessages.isEmpty ||
        !_canEdit('messages') ||
        pendingMessagesRetrying) {
      return;
    }
    pendingMessagesRetrying = true;
    try {
      final queue = List<Map<String, String>>.from(pendingMessages);
      for (final item in queue) {
        final attemptTime = DateTime.now();
        if (!isPendingRetryReady(item, attemptTime)) continue;
        markPendingAttempt(item, attemptTime);
        await _saveMessageMeta();
        try {
          if (item['channel'] == 'vk') {
            final data = await _withRetry(
              () => _vkRequest('messages.send', {
                'peer_id': item['peer'] ?? '',
                'random_id': item['vkRandomId'] ?? '',
                'message': item['text'] ?? '',
              }),
            );
            if (data['error'] != null) {
              throw Exception('VK не принял сообщение');
            }
          } else if (item['channel'] == 'telegram') {
            final token = _messengerToken('telegram');
            if (token.isEmpty) throw Exception('Telegram не подключён');
            final response = await _withRetry(
              () => _apiClient.post(
                Uri.https('api.telegram.org', '/bot$token/sendMessage'),
                body: {
                  'chat_id': item['chat'] ?? '',
                  'text': item['text'] ?? '',
                },
                retries: 0,
              ),
            );
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            if (data['ok'] != true) {
              throw Exception('Telegram не принял сообщение');
            }
          } else if (item['channel'] == 'avito') {
            final accountId = item['account'] ?? avitoUserId ?? '';
            if (accountId.isEmpty) {
              throw Exception('Avito аккаунт не подключён');
            }
            final response = await _withRetry(
              () => _avitoPost(
                Uri.parse(
                  'https://api.avito.ru/messenger/v1/accounts/$accountId/chats/${item['chat']}/messages',
                ),
                headers: _avitoHeaders(),
                body: jsonEncode({
                  'type': 'text',
                  'message': {'text': item['text'] ?? ''},
                }),
              ),
            );
            if (response.statusCode < 200 || response.statusCode >= 300) {
              throw Exception('Avito не принял сообщение');
            }
          } else if (item['channel'] == 'instagram') {
            final token = _messengerToken('instagram');
            final account =
                prefs.getString('messenger_instagram_account') ?? '';
            final recipient = item['chat'] ?? '';
            if (token.isEmpty || account.isEmpty || recipient.isEmpty) {
              throw Exception('Instagram не подключён');
            }
            final response = await _withRetry(
              () => _apiClient.post(
                Uri.https('graph.facebook.com', '/v20.0/$account/messages', {
                  'access_token': token,
                }),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'recipient': {'id': recipient},
                  'message': {'text': item['text'] ?? ''},
                }),
                retries: 0,
              ),
            );
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            if (response.statusCode < 200 ||
                response.statusCode >= 300 ||
                data['error'] != null) {
              throw Exception('Instagram не принял сообщение');
            }
          } else {
            throw Exception('Неизвестный канал отправки');
          }
          pendingMessages.removeWhere((queued) => queued['id'] == item['id']);
        } catch (_) {
          // Оставляем элемент в очереди с тем же идентификатором доставки.
        }
      }
      if (pendingMessages.isNotEmpty) {
        if (mounted) setState(() {});
      }
      await _saveMessageMeta();
    } finally {
      pendingMessagesRetrying = false;
    }
  }

  Future<void> _enqueuePendingMessage(Map<String, String> message) async {
    final prepared = preparePendingMessage(message);
    if (!isSupportedOutgoingChannel(prepared['channel'])) {
      CrmLogger.error(
        'Очередь: неизвестный канал отправки',
        name: 'crm.messages',
      );
      _pushNotification(
        CrmNotificationLevel.error,
        'Сообщение не поставлено в очередь',
        'Неизвестный канал отправки.',
      );
      return;
    }
    final duplicate = pendingMessages.any(
      (item) => isSamePendingDelivery(item, prepared),
    );
    if (!duplicate) pendingMessages.add(prepared);
    await _saveMessageMeta();
  }

  Future<void> _saveAccountingCategories({bool sync = true}) async {
    await prefs.setStringList('accounting_categories', accountingCategories);
    if (sync && _crmDataLoaded) {
      _enqueueCloudSnapshot('Бухгалтерия', 'Обновлены категории бухгалтерии');
    }
  }

  Future<void> _saveCrmData() async {
    if (!_crmDataLoaded) {
      CrmLogger.debug(
        'Пропущено раннее сохранение CRM до завершения загрузки',
        name: 'crm.persistence',
      );
      return;
    }
    // Keep a one-step recovery copy if a transient load/parse problem would
    // otherwise replace a populated client list with an empty one.
    final previousClients = prefs.getString('crm_clients');
    final nextClients = jsonEncode(clients.map((e) => e.toJson()).toList());
    if (clients.isEmpty &&
        previousClients != null &&
        previousClients.trim().isNotEmpty &&
        previousClients.trim() != '[]') {
      await prefs.setString('crm_clients_previous', previousClients);
      await prefs.setString(
        'crm_clients_previous_at',
        DateTime.now().toIso8601String(),
      );
    }
    await prefs.setString('crm_clients', nextClients);
    await prefs.setString(
      'crm_stock',
      jsonEncode(stockItems.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'crm_stock_movements',
      jsonEncode(stockMovements.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'crm_products',
      jsonEncode(products.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'crm_deliveries',
      jsonEncode(deliveries.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'crm_orders',
      jsonEncode(orders.map((e) => e.toJson()).toList()),
    );
    await prefs.setInt('crm_orders_synced_at', ordersAvitoSyncedAt);
    await prefs.setStringList(
      'crm_deleted_products',
      deletedProductIds.toList(),
    );
    await prefs.setStringList(
      'crm_deleted_deliveries',
      deletedDeliveryIds.toList(),
    );
    await prefs.setStringList('crm_deleted_orders', deletedOrderIds.toList());
    await prefs.setString(
      'crm_audit',
      jsonEncode(auditEntries.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'pending_changes',
      jsonEncode(localChangeQueue.toJson()),
    );
    await _saveWorkspaceData(sync: false);
    await _saveKnowledgeBase(
      source: 'Автоматическое сохранение',
      addVersion: false,
      sync: false,
    );
    await _saveBotConversations();
  }

  void _pushNotification(
    CrmNotificationLevel level,
    String title,
    String message,
  ) {
    CrmLogger.debug('$title: $message', name: 'crm.notification');
  }

  void _pushIncomingAppointmentNotification(Map<String, dynamic> event) {
    notifications.insert(
      0,
      CrmNotification(
        id: 'notification-${DateTime.now().microsecondsSinceEpoch}',
        title: 'Новая запись',
        message: CrmLogger.redact(
          '${event['summary']?.toString().trim().isNotEmpty == true ? event['summary'] : 'Без названия'} · ${_eventTime(event)}',
        ),
        level: CrmNotificationLevel.info,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
    if (notifications.length > 100) {
      notifications.removeRange(100, notifications.length);
    }
    if (mounted) setState(() {});
    unawaited(
      prefs.setString(
        'crm_notifications',
        jsonEncode(notifications.map((item) => item.toJson()).toList()),
      ),
    );
  }

  Future<void> _recordIncomingAppointments(
    Iterable<Map<String, dynamic>> events,
  ) async {
    final received = events
        .where((event) => event['id']?.toString().trim().isNotEmpty == true)
        .toList(growable: false);
    if (!_appointmentNotificationsReady) {
      _seenAppointmentIds.addAll(
        received.map((event) => event['id'].toString()),
      );
      _appointmentNotificationsReady = true;
    } else {
      for (final event in received) {
        final id = event['id'].toString();
        if (_seenAppointmentIds.add(id)) {
          final private =
              ((event['extendedProperties'] as Map?)?['private'] as Map?) ??
              const {};
          if (private['createdBy']?.toString() != currentUserId) {
            _pushIncomingAppointmentNotification(event);
          }
        }
      }
    }
    if (_seenAppointmentIds.length > 500) {
      final idsToRemove = _seenAppointmentIds
          .take(_seenAppointmentIds.length - 500)
          .toList(growable: false);
      _seenAppointmentIds.removeAll(idsToRemove);
    }
    await prefs.setStringList(
      'seen_appointment_ids',
      _seenAppointmentIds.toList(),
    );
    await prefs.setBool('appointment_notifications_ready', true);
  }

  Future<void> _showNotificationCenter() async {
    if (notifications.any((item) => !item.read)) {
      for (final item in notifications) {
        item.read = true;
      }
      await prefs.setString(
        'crm_notifications',
        jsonEncode(notifications.map((item) => item.toJson()).toList()),
      );
      if (mounted) setState(() {});
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => NotificationCenterDialog(
        notifications: notifications,
        onClear: () async {
          notifications.clear();
          await prefs.remove('crm_notifications');
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Future<void> _exportPendingChanges() async {
    if (localChangeQueue.items.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/crm-pending-changes-${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(localChangeQueue.toJson()),
      flush: true,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Очередь изменений сохранена: ${file.path}')),
      );
    }
  }

  Future<void> _retryConflictChanges() async {
    if (localChangeQueue.reviewCount == 0 || !mounted) return;
    await _reviewSyncConflicts();
  }

  Future<void> _syncPendingChanges({
    bool silent = false,
    bool respectBackoff = false,
  }) async {
    if (localChangeQueue.items.isEmpty || pendingChangesSyncing) return;
    const invalidChangeMessage =
        'Повреждённое локальное изменение не отправлено. Экспортируйте очередь для восстановления.';
    final invalidChanges = localChangeQueue.invalidTransportItems.toList();
    if (invalidChanges.isNotEmpty) {
      localChangeQueue.markTransportValidationError(
        invalidChanges.map((item) => item.id),
        invalidChangeMessage,
      );
      await _saveCrmData();
      if (mounted) {
        setState(() => pendingChangesSyncError = invalidChangeMessage);
        if (!silent) {
          _pushNotification(
            CrmNotificationLevel.warning,
            'Требуется восстановление очереди',
            '$invalidChangeMessage Некорректных записей: ${invalidChanges.length}.',
          );
        }
      }
    }
    final candidates = localChangeQueue.items
        .where((item) => !item.needsReview)
        .where(SyncQueue.isTransportReady)
        .where(
          (item) =>
              !respectBackoff ||
              SyncQueue.isReadyForRetry(item, DateTime.now()),
        )
        .toList(growable: false);
    if (candidates.isEmpty) return;
    final endpoint = Uri.tryParse(syncEndpoint);
    if (endpoint == null || syncToken.trim().isEmpty) {
      if (!silent && mounted) {
        _pushNotification(
          CrmNotificationLevel.warning,
          'Синхронизация не настроена',
          'Укажите HTTPS endpoint и токен в настройках.',
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Синхронизация недоступна: войдите в общую CRM.'),
          ),
        );
      }
      return;
    }
    final batch = ChangesSyncRepository.nextBatch(candidates);
    final ids = batch.map((item) => item.id).toList();
    if (mounted) {
      setState(() {
        pendingChangesSyncing = true;
        pendingChangesSyncError = invalidChanges.isEmpty
            ? null
            : invalidChangeMessage;
      });
    }
    try {
      final result = await ChangesSyncRepository(
        endpoint: endpoint,
        token: syncToken,
      ).push(batch, cancellation: _lifecycleCancellation);
      if (result.acceptedIds.isEmpty && result.conflictIds.isEmpty) {
        throw StateError('Сервер не подтвердил ни одного изменения');
      }
      // Revisions describe the snapshot actually loaded locally. Advance them
      // only when the corresponding server data has been applied.
      localChangeQueue.removeAccepted(result.acceptedIds);
      if (result.conflictIds.isNotEmpty) {
        final scopes = result.conflictScopes.join(', ');
        final message =
            'Конфликт синхронизации${scopes.isEmpty ? '' : ' ($scopes)'}. '
            'Данные другого устройства сохранены на сервере; локальная правка '
            'осталась в очереди для проверки.';
        localChangeQueue.markNeedsReview(result.conflictIds, error: message);
        await _saveCrmData();
        if (mounted) {
          setState(() => pendingChangesSyncError = message);
          _pushNotification(
            CrmNotificationLevel.warning,
            'Конфликт синхронизации',
            '$message Безопасно экспортируйте очередь в настройках перед разбором.',
          );
          if (!silent) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message)));
          }
        }
        return;
      }
      await _saveCrmData();
      CrmLogger.info(
        'Подтверждено изменений: ${result.acceptedIds.length}',
        name: 'crm.sync',
      );
      if (!mounted) return;
      setState(() => lastPendingChangesSync = DateTime.now());
      unawaited(_refreshWorkspaceFromCloud());
      _pushNotification(
        CrmNotificationLevel.success,
        'Синхронизация завершена',
        'Подтверждено изменений: ${result.acceptedIds.length}',
      );
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Синхронизировано: ${result.acceptedIds.length}'),
          ),
        );
      }
    } on RequestCancelledException {
      // Закрытие окна отменяет сетевой запрос, но не является неудачной
      // синхронизацией: запись остаётся в очереди без искусственной задержки.
      return;
    } catch (error) {
      final safeError = CrmLogger.redact(error.toString());
      localChangeQueue.markAttempt(ids, error: safeError);
      await _saveCrmData();
      CrmLogger.error('Ошибка синхронизации: $safeError', name: 'crm.sync');
      if (!mounted) return;
      final newError = pendingChangesSyncError != safeError;
      setState(() => pendingChangesSyncError = safeError);
      if (newError) {
        _pushNotification(
          CrmNotificationLevel.error,
          'Ошибка синхронизации',
          safeError,
        );
      }
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Изменения остались в очереди: $safeError')),
        );
      }
    } finally {
      if (mounted) setState(() => pendingChangesSyncing = false);
    }
  }
}
