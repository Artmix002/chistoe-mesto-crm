// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardOnboarding on _DashboardState {
  Future<void> _showOnboardingIfNeeded() async {
    if (prefs.getBool('onboarding_completed') == true || !mounted) return;
    final progress = OnboardingProgress(
      sheetConfigured: true,
      calendarConfigured: calendarConnected,
      channelConfigured:
          avitoAccounts.isNotEmpty ||
          messengerConnected.values.any((value) => value),
    );
    final completed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (d) => DashboardAlertDialog(
        title: const Text('Добро пожаловать в «Чистое место»'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Подключите рабочие сервисы — затем создайте первого клиента и проведите его до оплаты.',
              ),
              const SizedBox(height: 14),
              _onboardingStep(
                done: progress.calendarConfigured,
                title: 'Google Календарь',
                subtitle: 'Записи, переносы и напоминания',
              ),
              _onboardingStep(
                done: progress.channelConfigured,
                title: 'Каналы сообщений',
                subtitle: 'Avito, VK, Telegram или Instagram — необязательно',
                optional: true,
              ),
              const SizedBox(height: 8),
              Text(
                'Локальные изменения сохраняются автоматически; при сбое сети показывается последняя копия данных.',
                style: TextStyle(color: _mutedTextColor, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Позже'),
          ),
          if (progress.isReadyToFinish)
            ElevatedButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Начать работу'),
            )
          else
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(d, false);
                setState(() => selected = progress.nextPageIndex);
              },
              icon: const Icon(Icons.arrow_forward),
              label: Text(progress.nextStep),
            ),
        ],
      ),
    );
    if (completed == true) await prefs.setBool('onboarding_completed', true);
  }

  Widget _onboardingStep({
    required bool done,
    required String title,
    required String subtitle,
    bool optional = false,
  }) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      done ? Icons.check_circle : Icons.radio_button_unchecked,
      color: done ? Colors.green : _mutedTextColor,
    ),
    title: Text('$title${optional ? ' · необязательно' : ''}'),
    subtitle: Text(subtitle),
  );

  Future<void> _saveServices() async {
    await prefs.setStringList('available_services', availableServices);
    await prefs.setString('service_durations', jsonEncode(serviceDurations));
    await prefs.setString(
      'service_catalog',
      jsonEncode(serviceCatalog.map((item) => item.toJson()).toList()),
    );
  }

  /// Keeps one readable Markdown section per service in the bot knowledge
  /// base. Sections are keyed by the stable service ID so renaming a service
  /// never leaves stale rules behind.
  Future<void> _syncServiceKnowledge({
    String source = 'справочник услуг',
    bool sync = true,
  }) async {
    var updated = knowledgeBase;
    for (final item in serviceCatalog) {
      final marker = RegExp.escape(item.id);
      final sectionPattern = RegExp(
        '<!-- service:$marker -->[\\s\\S]*?<!-- /service:$marker -->\\s*',
      );
      if (item.archived) {
        updated = updated.replaceAll(sectionPattern, '');
        continue;
      }
      final instructions = item.botInstructions.trim().isEmpty
          ? '- Дополнительные правила для этой услуги не заданы.'
          : item.botInstructions
                .trim()
                .split(RegExp(r'[\\r\\n]+'))
                .map(
                  (line) => line.trim().startsWith('-')
                      ? line.trim()
                      : '- ${line.trim()}',
                )
                .where((line) => line.trim() != '-')
                .join('\n');
      final section =
          '''<!-- service:${item.id} -->
## Услуга: ${item.name}
- Категория: ${item.category}
- Длительность: ${item.durationHours.toStringAsFixed(1)} ч
### Правила ответа по услуге
$instructions
<!-- /service:${item.id} -->
''';
      if (sectionPattern.hasMatch(updated)) {
        updated = updated.replaceFirst(sectionPattern, section);
      } else {
        updated = '${updated.trim()}\n\n$section';
      }
    }
    if (updated == knowledgeBase) return;
    knowledgeBase = updated.trim();
    await _saveKnowledgeBase(source: source, addVersion: false, sync: sync);
  }

  void _migrateLegacyServicesToCatalog() {
    final byName = {
      for (final item in serviceCatalog) item.name.trim().toLowerCase(): item,
    };
    for (final name in availableServices) {
      final normalized = name.trim().toLowerCase();
      if (normalized.isEmpty || byName.containsKey(normalized)) continue;
      final item = ServiceCatalogItem(
        id: stableWorkspaceId('service'),
        name: name.trim(),
        durationHours: serviceDurations[name] ?? 1,
      );
      serviceCatalog.add(item);
      byName[normalized] = item;
    }
    availableServices = serviceCatalog
        .where((item) => !item.archived)
        .map((item) => item.name)
        .toList();
    serviceDurations = {
      for (final item in serviceCatalog.where((item) => !item.archived))
        item.name: item.durationHours,
    };
  }

  ServiceCatalogItem? _serviceByName(String value) {
    final wanted = value.trim().toLowerCase();
    return serviceCatalog.cast<ServiceCatalogItem?>().firstWhere(
      (item) => item?.name.trim().toLowerCase() == wanted,
      orElse: () => null,
    );
  }

  List<ServiceCatalogItem> get _activeServiceCatalog =>
      serviceCatalog.where((item) => !item.archived).toList();

  Future<void> _saveWorkspaceData({
    bool sync = true,
    String entity = 'Рабочее пространство',
    String details = 'Обновлены настройки дашборда',
  }) async {
    _workspaceSaveInProgress = true;
    try {
      await prefs.setString(
        'dashboard_notes',
        jsonEncode(dashboardNotes.map((item) => item.toJson()).toList()),
      );
      await prefs.setString(
        'dashboard_revenue_plans',
        jsonEncode(revenuePlans.map((item) => item.toJson()).toList()),
      );
      if (sync && _crmDataLoaded) {
        _enqueueCloudSnapshot(entity, details);
      }
    } finally {
      _workspaceSaveInProgress = false;
    }
  }

  Future<void> _saveKnowledgeBase({
    required String source,
    String comment = '',
    bool addVersion = true,
    bool sync = true,
  }) async {
    if (addVersion) {
      knowledgeVersions.add(
        KnowledgeBaseVersion(
          id: stableWorkspaceId('knowledge'),
          content: knowledgeBase,
          createdAt: DateTime.now().toIso8601String(),
          source: source,
          comment: comment,
        ),
      );
      if (knowledgeVersions.length > 30) knowledgeVersions.removeAt(0);
    }
    await prefs.setString('knowledge_base', knowledgeBase);
    await prefs.setString(
      'knowledge_versions',
      jsonEncode(knowledgeVersions.map((item) => item.toJson()).toList()),
    );
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/crm-knowledge-base.md');
      await file.writeAsString(knowledgeBase, flush: true);
    } catch (error) {
      CrmLogger.error(
        'Не удалось сохранить читаемый файл базы знаний',
        error: error,
        name: 'crm.knowledge',
      );
    }
    if (sync && _crmDataLoaded) {
      _enqueueCloudSnapshot('База знаний', 'Изменение: $source');
    }
  }

  Future<void> _saveBotConversations() async {
    if (aiSettings.storeConversationText) {
      await prefs.setString(
        'bot_test_conversations',
        jsonEncode(botConversations.map((item) => item.toJson()).toList()),
      );
    } else {
      await prefs.remove('bot_test_conversations');
    }
    if (selectedBotConversationId != null) {
      await prefs.setString(
        'bot_selected_conversation',
        selectedBotConversationId!,
      );
    } else {
      await prefs.remove('bot_selected_conversation');
    }
  }
}
