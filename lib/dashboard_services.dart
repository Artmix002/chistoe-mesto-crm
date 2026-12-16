// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardServices on _DashboardState {
  void _audit(String action, String entity, [String details = '']) {
    auditEntries.add(
      AuditEntry(
        action: action,
        entity: entity,
        details: details,
        date: DateTime.now().toIso8601String(),
        actor: currentUser?.name ?? currentRole,
      ),
    );
    if (auditEntries.length > AppConstants.maxAuditEntries) {
      auditEntries.removeRange(
        0,
        auditEntries.length - AppConstants.maxAuditEntries,
      );
    }
    if (entity != 'Сессия') {
      localChangeQueue.enqueue(
        entity: entity,
        details: '$action: $details',
        payload: _syncPayload(entity),
      );
    }
    _saveCrmData();
    unawaited(_syncPendingChanges(silent: true));
  }

  Client? _findClientForUpsert(String name, String phone) {
    final normalized = normalizePhone(phone);
    if (normalized.isNotEmpty) {
      for (final item in clients) {
        if (normalizePhone(item.phone) == normalized ||
            item.phones.any((value) => normalizePhone(value) == normalized)) {
          return item;
        }
      }
    }
    final label = name.trim().toLowerCase();
    return label.isEmpty
        ? null
        : clients
              .where((item) => item.name.trim().toLowerCase() == label)
              .firstOrNull;
  }

  String _upsertClient({
    required String name,
    required String phone,
    required String car,
    String source = '',
    String note = '',
  }) {
    final client =
        _findClientForUpsert(name, phone) ??
        Client(
          id: stableClientId(phone: phone, name: name),
          name: name.trim(),
        );
    client.name = name.trim();
    client.phone = phone.trim();
    client.car = car.trim();
    if (client.phone.isNotEmpty && !client.phones.contains(client.phone)) {
      client.phones.add(client.phone);
    }
    if (client.car.isNotEmpty && !client.cars.contains(client.car)) {
      client.cars.add(client.car);
    }
    client.syncVehicleIds();
    client.source = source.trim();
    client.note = note.trim();
    client.lastContact = DateTime.now().toIso8601String();
    if (!clients.contains(client)) clients.add(client);
    _saveCrmData();
    return client.id;
  }

  List<BookingCatalogEntry> _servicePickerEntries() {
    // Legacy services share one default category. Use the actual work type
    // in the picker while honoring any category configured in the catalog.
    const serviceGroups = {
      'химчистка салона': 'Салон',
      'озонация': 'Салон',
      'установка чехлов': 'Салон',
      'полировка кузова': 'Кузов',
      'удаление сколов и царапин': 'Кузов',
      'керамика': 'Защита кузова',
      'мойка автомобиля': 'Мойка',
      'мойка двигателя': 'Мойка',
      'установка android магнитолы': 'Установка оборудования',
      'установка амбиентной подсветки': 'Установка оборудования',
      'установка камеры заднего вида': 'Установка оборудования',
    };
    String serviceGroup(ServiceCatalogItem item) {
      final currentCategory = item.category.trim();
      if (currentCategory.isEmpty ||
          currentCategory.toLowerCase() == 'основные услуги') {
        return serviceGroups[item.name.trim().toLowerCase()] ?? currentCategory;
      }
      return currentCategory;
    }

    return [
      for (final item in _activeServiceCatalog)
        if (item.name.trim().isNotEmpty)
          BookingCatalogEntry(
            name: item.name,
            category: serviceGroup(item),
            isService: true,
            detail:
                '${formatDealNumber(item.durationHours).replaceFirst('.', ',')} ч',
          ),
    ];
  }

  Future<void> _manageServices() async {
    if (!canManageIntegrations) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => DashboardAlertDialog(
          width: 680,
          title: const Text('Справочник услуг'),
          content: SizedBox(
            width: 640,
            height: 500,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      for (final item in serviceCatalog)
                        ListTile(
                          leading: Icon(
                            item.archived
                                ? Icons.inventory_2_outlined
                                : Icons.build_circle_outlined,
                            color: item.archived
                                ? _mutedTextColor
                                : const Color(0xFFF28C28),
                          ),
                          title: Text(
                            item.name,
                            style: TextStyle(
                              decoration: item.archived
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            '${item.category} • ${item.durationHours.toStringAsFixed(1)} ч'
                            '${item.botInstructions.trim().isNotEmpty ? ' • правила бота заданы' : ''}'
                            '${item.archived ? ' • в архиве' : ''}',
                          ),
                          trailing: Wrap(
                            spacing: 2,
                            children: [
                              IconButton(
                                tooltip: 'Редактировать',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () async {
                                  await _editServiceCatalogItem(item);
                                  setDialog(() {});
                                },
                              ),
                              IconButton(
                                tooltip: item.archived
                                    ? 'Восстановить'
                                    : 'Переместить в архив',
                                icon: Icon(
                                  item.archived
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined,
                                ),
                                onPressed: () async {
                                  item.archived = !item.archived;
                                  item.updatedAt = DateTime.now()
                                      .toIso8601String();
                                  _migrateLegacyServicesToCatalog();
                                  await _saveServices();
                                  await _syncServiceKnowledge(
                                    source: 'архив услуги',
                                  );
                                  _enqueueCloudSnapshot(
                                    'Справочник услуг',
                                    '${item.archived ? 'Архивирована' : 'Восстановлена'} услуга ${item.name}',
                                  );
                                  setDialog(() {});
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final item = ServiceCatalogItem(
                        id: stableWorkspaceId('service'),
                        name: '',
                      );
                      final saved = await _editServiceCatalogItem(
                        item,
                        persist: false,
                      );
                      if (saved) {
                        serviceCatalog.add(item);
                        _migrateLegacyServicesToCatalog();
                        await _saveServices();
                        await _syncServiceKnowledge(
                          source: 'добавлена услуга ${item.name}',
                        );
                        _enqueueCloudSnapshot(
                          'Справочник услуг',
                          'Добавлена услуга ${item.name}',
                        );
                        setDialog(() {});
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Добавить услугу'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<bool> _editServiceCatalogItem(
    ServiceCatalogItem item, {
    bool persist = true,
  }) async {
    final name = TextEditingController(text: item.name);
    final category = TextEditingController(text: item.category);
    final duration = TextEditingController(
      text: item.durationHours.toStringAsFixed(1),
    );
    final botInstructions = TextEditingController(text: item.botInstructions);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) => DashboardAlertDialog(
          width: 560,
          title: Text(item.name.isEmpty ? 'Новая услуга' : 'Услуга'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: item.name.isEmpty,
                    decoration: const InputDecoration(labelText: 'Название *'),
                  ),
                  TextField(
                    controller: category,
                    decoration: const InputDecoration(labelText: 'Категория'),
                  ),
                  TextField(
                    controller: duration,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Длительность, часов',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: botInstructions,
                    minLines: 3,
                    maxLines: 7,
                    decoration: const InputDecoration(
                      labelText: 'Правила для бота по этой услуге',
                      hintText:
                          'Например: какие вопросы уточнить, что входит в услугу, ограничения',
                      helperText:
                          'Сохраняется отдельным разделом базы знаний и обновляется автоматически.',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () {
                final duplicate = serviceCatalog.any(
                  (other) =>
                      other.id != item.id &&
                      other.name.trim().toLowerCase() ==
                          name.text.trim().toLowerCase(),
                );
                if (name.text.trim().isEmpty ||
                    duplicate ||
                    _num(duration.text) <= 0) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        duplicate
                            ? 'Услуга с таким названием уже есть'
                            : 'Укажите название и положительную длительность',
                      ),
                    ),
                  );
                  return;
                }
                item.name = name.text.trim();
                item.category = category.text.trim().isEmpty
                    ? 'Основные услуги'
                    : category.text.trim();
                item.durationHours = _num(duration.text);
                item.botInstructions = botInstructions.text.trim();
                item.updatedAt = DateTime.now().toIso8601String();
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    category.dispose();
    duration.dispose();
    botInstructions.dispose();
    if (saved == true && persist) {
      _migrateLegacyServicesToCatalog();
      await _saveServices();
      await _syncServiceKnowledge(source: 'изменена услуга ${item.name}');
      _enqueueCloudSnapshot('Справочник услуг', 'Изменена услуга ${item.name}');
    }
    return saved == true;
  }

  Future<void> _savePrefs() async {
    if (!mounted) return;
    await prefs.setBool("wrap", wrapDealText);
    await prefs.setStringList(
      "cols",
      visibleDealCols.map((e) => e.toString()).toList(),
    );
  }

  void _rebuildDealRows() {
    dealRows = [
      _DashboardState.dealHeaders,
      ...mergeDealRows(syncedDealRows, manualDealRows),
    ];
    typedDeals = dealRows.skip(1).map(Deal.fromRow).toList();
  }

  Future<void> _saveManualDeals() async {
    if (!await prefs.setString(
      'manual_deal_rows',
      jsonEncode(manualDealRows),
    )) {
      throw StateError('Не удалось сохранить сделки на устройстве.');
    }
  }
}
