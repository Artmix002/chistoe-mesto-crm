// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardClients on _DashboardState {
  Widget _crm() {
    final search = crmSearchController;
    const pageSize = 50;
    return StatefulBuilder(
      builder: (context, refresh) {
        final sources = clients
            .map((c) => c.source)
            .where((v) => v.trim().isNotEmpty)
            .toSet();
        final assignees = clients
            .map((c) => c.responsible)
            .where((v) => v.trim().isNotEmpty)
            .toSet();
        final selectedSource = sources.contains(clientSourceFilter)
            ? clientSourceFilter
            : 'Все источники';
        final selectedAssignee = assignees.contains(clientResponsibleFilter)
            ? clientResponsibleFilter
            : 'Все ответственные';
        Widget filter({
          required String label,
          required String value,
          required List<DropdownMenuItem<String>> items,
          required ValueChanged<String?> onChanged,
        }) => SizedBox(
          width: 156,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isDense: true,
                isExpanded: true,
                value: value,
                items: items,
                onChanged: onChanged,
              ),
            ),
          ),
        );
        final filtered = clients
            .where(
              (c) => clientMatchesQuery(
                query: search.text,
                name: c.name,
                phone: c.phone,
                car: c.car,
                source: c.source,
                status: c.status,
                phones: c.phones,
                cars: c.cars,
              ),
            )
            .where(
              (c) =>
                  selectedSource == 'Все источники' ||
                  c.source == selectedSource,
            )
            .where(
              (c) =>
                  clientStatusFilter == 'Все статусы' ||
                  c.status == clientStatusFilter,
            )
            .where(
              (c) =>
                  selectedAssignee == 'Все ответственные' ||
                  c.responsible == selectedAssignee,
            )
            .where((c) {
              if (clientContactPeriod == currentMonthPeriod) {
                final month = calendarMonth(now);
                return isDateWithinPeriod(
                  c.lastContact,
                  from: month.start,
                  to: month.end,
                );
              }
              final days = clientContactPeriod == 'Все контакты'
                  ? null
                  : clientContactPeriod == 'Последняя неделя'
                  ? 7
                  : 30;
              return clientContactInPeriod(c.lastContact, now: now, days: days);
            })
            .toList();
        final pageCount = filtered.isEmpty
            ? 1
            : (filtered.length / pageSize).ceil();
        if (crmPage >= pageCount) crmPage = pageCount - 1;
        final pageItems = filtered
            .skip(crmPage * pageSize)
            .take(pageSize)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _cardBorderColor),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      controller: search,
                      onChanged: (_) {
                        crmSearchDebounce?.cancel();
                        crmSearchDebounce = Timer(
                          AppConstants.searchDebounce,
                          () {
                            if (mounted) setState(() => crmPage = 0);
                          },
                        );
                      },
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Имя, телефон или автомобиль',
                        labelText: 'Поиск клиентов',
                      ),
                    ),
                  ),
                  filter(
                    label: 'Контакт',
                    value: clientContactPeriod,
                    items: const [
                      DropdownMenuItem(
                        value: currentMonthPeriod,
                        child: Text('Текущий месяц'),
                      ),
                      DropdownMenuItem(
                        value: 'Все контакты',
                        child: Text('Все контакты'),
                      ),
                      DropdownMenuItem(
                        value: 'Последняя неделя',
                        child: Text(
                          'Последние 7 дней',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Последний месяц',
                        child: Text(
                          'Последние 30 дней',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (value) => refresh(() {
                      clientContactPeriod = value ?? currentMonthPeriod;
                      crmPage = 0;
                    }),
                  ),
                  filter(
                    label: 'Источник',
                    value: selectedSource,
                    items: [
                      const DropdownMenuItem(
                        value: 'Все источники',
                        child: Text('Все источники'),
                      ),
                      for (final source in sources.where(
                        (v) => v != 'Все источники',
                      ))
                        DropdownMenuItem(
                          value: source,
                          child: Text(source, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => refresh(() {
                      clientSourceFilter = value ?? 'Все источники';
                      crmPage = 0;
                    }),
                  ),
                  filter(
                    label: 'Статус',
                    value: clientStatusFilter,
                    items: [
                      const DropdownMenuItem(
                        value: 'Все статусы',
                        child: Text('Все статусы'),
                      ),
                      for (final status in _DashboardState.clientStatuses)
                        DropdownMenuItem(
                          value: status,
                          child: Text(status, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => refresh(() {
                      clientStatusFilter = value ?? 'Все статусы';
                      crmPage = 0;
                    }),
                  ),
                  filter(
                    label: 'Ответственный',
                    value: selectedAssignee,
                    items: [
                      const DropdownMenuItem(
                        value: 'Все ответственные',
                        child: Text('Все'),
                      ),
                      for (final person in assignees.where(
                        (v) => v != 'Все ответственные',
                      ))
                        DropdownMenuItem(
                          value: person,
                          child: Text(person, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => refresh(() {
                      clientResponsibleFilter = value ?? 'Все ответственные';
                      crmPage = 0;
                    }),
                  ),
                  FilledButton.icon(
                    onPressed: !_canEdit('clients')
                        ? null
                        : () async {
                            final name = TextEditingController();
                            final phone = TextEditingController();
                            final car = TextEditingController();
                            final responsible = TextEditingController();
                            final telegramChatId = TextEditingController();
                            final vkPeerId = TextEditingController();
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (d) => DashboardAlertDialog(
                                title: const Text('Новый клиент'),
                                content: SizedBox(
                                  width: 520,
                                  child: SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextField(
                                          controller: name,
                                          decoration: const InputDecoration(
                                            labelText: 'Имя',
                                          ),
                                        ),
                                        TextField(
                                          controller: phone,
                                          decoration: const InputDecoration(
                                            labelText: 'Телефон',
                                          ),
                                        ),
                                        TextField(
                                          controller: car,
                                          decoration: const InputDecoration(
                                            labelText: 'Автомобиль',
                                          ),
                                        ),
                                        TextField(
                                          controller: responsible,
                                          decoration: const InputDecoration(
                                            labelText: 'Ответственный',
                                          ),
                                        ),
                                        TextField(
                                          controller: telegramChatId,
                                          decoration: const InputDecoration(
                                            labelText:
                                                'Telegram chat ID (необязательно)',
                                          ),
                                        ),
                                        TextField(
                                          controller: vkPeerId,
                                          decoration: const InputDecoration(
                                            labelText:
                                                'VK peer ID (необязательно)',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(d),
                                    child: const Text('Отмена'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => Navigator.pop(
                                      d,
                                      name.text.trim().isNotEmpty,
                                    ),
                                    child: const Text('Сохранить'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              final duplicate = isDuplicatePhone(
                                phone.text,
                                clients.map((c) => c.phone),
                              );
                              if (duplicate && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Клиент с таким телефоном уже существует',
                                    ),
                                  ),
                                );
                              } else {
                                clients.add(
                                  Client(
                                    id: stableClientId(
                                      phone: phone.text,
                                      name: name.text,
                                    ),
                                    name: name.text.trim(),
                                    phone: phone.text.trim(),
                                    car: car.text.trim(),
                                    responsible: responsible.text.trim(),
                                    telegramChatId: telegramChatId.text.trim(),
                                    vkPeerId: vkPeerId.text.trim(),
                                  ),
                                );
                                _audit('Создан', 'Клиент', name.text.trim());
                                await _saveCrmData();
                                refresh(() {});
                              }
                            }
                            for (var c in [
                              name,
                              phone,
                              car,
                              responsible,
                              telegramChatId,
                              vkPeerId,
                            ]) {
                              c.dispose();
                            }
                          },
                    icon: const Icon(Icons.person_add),
                    label: const Text('Новый клиент'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ClientResultsList(
              clients: pageItems,
              totalCount: filtered.length,
              onResetFilters: clients.isEmpty
                  ? null
                  : () {
                      crmSearchDebounce?.cancel();
                      refresh(() {
                        search.clear();
                        clientSourceFilter = 'Все источники';
                        clientResponsibleFilter = 'Все ответственные';
                        clientStatusFilter = 'Все статусы';
                        clientContactPeriod = 'Все контакты';
                        crmPage = 0;
                      });
                    },
              page: crmPage,
              pageCount: pageCount,
              canEdit: _canEdit('clients'),
              onOpen: (client) => _showClientCard(client, refresh),
              onDelete: (client) => _deleteClient(client, refresh),
              onPageChanged: (page) => refresh(() => crmPage = page),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteClient(Client client, StateSetter refresh) async {
    if (!_canEdit('clients')) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Удалить клиента?'),
        content: Text('«${client.name}» будет удалён из локальной CRM.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    clients.remove(client);
    await _saveCrmData();
    _audit('Удалён', 'Клиент', client.name);
    refresh(() {});
  }

  Future<void> _editClient(Client client, StateSetter refresh) async {
    if (!_canEdit('clients')) return;
    final name = TextEditingController(text: client.name),
        phone = TextEditingController(text: client.phone),
        car = TextEditingController(text: client.car),
        note = TextEditingController(text: client.note),
        responsible = TextEditingController(text: client.responsible),
        telegramChatId = TextEditingController(text: client.telegramChatId),
        vkPeerId = TextEditingController(text: client.vkPeerId),
        phones = TextEditingController(text: client.phones.join(', ')),
        cars = TextEditingController(text: client.cars.join(', '));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => DashboardAlertDialog(
        title: const Text('Карточка клиента'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Имя'),
              ),
              TextField(
                controller: phone,
                decoration: const InputDecoration(labelText: 'Телефон'),
              ),
              TextField(
                controller: car,
                decoration: const InputDecoration(labelText: 'Автомобиль'),
              ),
              TextField(
                controller: phones,
                decoration: const InputDecoration(
                  labelText: 'Все телефоны (через запятую)',
                ),
              ),
              TextField(
                controller: cars,
                decoration: const InputDecoration(
                  labelText: 'Все автомобили (через запятую)',
                ),
              ),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Комментарий'),
              ),
              TextField(
                controller: responsible,
                decoration: const InputDecoration(labelText: 'Ответственный'),
              ),
              TextField(
                controller: telegramChatId,
                decoration: const InputDecoration(
                  labelText: 'Telegram chat ID для напоминаний',
                ),
              ),
              TextField(
                controller: vkPeerId,
                decoration: const InputDecoration(
                  labelText: 'VK peer ID для напоминаний',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, name.text.trim().isNotEmpty),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final oldCar = client.car;
      client.name = name.text.trim();
      client.phone = phone.text.trim();
      client.car = car.text.trim();
      client.note = note.text.trim();
      client.responsible = responsible.text.trim();
      client.telegramChatId = telegramChatId.text.trim();
      client.vkPeerId = vkPeerId.text.trim();
      client.phones
        ..clear()
        ..addAll(_splitClientValues(phones.text, client.phone));
      client.cars
        ..clear()
        ..addAll(_splitClientValues(cars.text, client.car));
      client.syncVehicleIds();
      client.lastContact = DateTime.now().toIso8601String();
      if (client.car != oldCar && client.car.trim().isNotEmpty) {
        client.carHistory.add(
          '${DateTime.now().toIso8601String()}: ${client.car}',
        );
      }
      client.interactionHistory.add(
        '${DateTime.now().toIso8601String()}: Изменена карточка',
      );
      await _saveCrmData();
      _audit('Изменён', 'Клиент', client.name);
      if (mounted) refresh(() {});
    }
    for (final c in [
      name,
      phone,
      car,
      note,
      responsible,
      telegramChatId,
      vkPeerId,
      phones,
      cars,
    ]) {
      c.dispose();
    }
  }

  List<String> _splitClientValues(String raw, String primary) {
    final values = raw
        .split(RegExp(r'[,;\\n]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (primary.trim().isNotEmpty && !values.contains(primary.trim())) {
      values.insert(0, primary.trim());
    }
    return values.toSet().toList();
  }

  Future<void> _showClientCard(Client client, StateSetter refresh) async {
    final relatedDeals = dealRows
        .skip(1)
        .where(
          (row) =>
              row.length > 17 &&
              (row[17] == client.name ||
                  (client.phones.isNotEmpty &&
                      row.length > 2 &&
                      client.phones.contains(row[2]))),
        )
        .toList();
    final relatedAppointments = calendarEvents.where((event) {
      final private =
          ((event['extendedProperties'] as Map?)?['private'] as Map?) ?? {};
      return private['clientId']?.toString() == client.id ||
          private['name']?.toString() == client.name;
    }).toList();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => ClientDetailDialog(
        client: client,
        relatedDeals: relatedDeals,
        relatedAppointments: relatedAppointments,
        statuses: _DashboardState.clientStatuses,
        appointmentTime: _eventTime,
        canEditDeals: _canEdit('deals'),
        canEditCalendar: _canEdit('calendar'),
        canEditClients: _canEdit('clients'),
        canContact: _canEdit('clients') || _canEdit('messages'),
        onStatusChanged: (status) async {
          if (!_canEdit('clients')) return;
          client.status = status;
          await _saveCrmData();
          _audit('Статус изменён', 'Клиент', '${client.name}: $status');
          if (mounted) setState(() {});
        },
        onCall: () => launchUrl(Uri.parse('tel:${client.phone.trim()}')),
        onMessage: () => launchUrl(Uri.parse('sms:${client.phone.trim()}')),
        onCreateDeal: () {
          Navigator.pop(dialogContext);
          _addManualDeal({
            'extendedProperties': {
              'private': {
                'name': client.name,
                'phone': client.phone,
                'car': client.car,
                'vehicleId': client.vehicleIdFor(client.car) ?? '',
                'source': client.source,
              },
            },
          });
        },
        onCreateAppointment: () {
          Navigator.pop(dialogContext);
          _editCalendarEvent({
            'extendedProperties': {
              'private': {
                'clientId': client.id,
                'name': client.name,
                'phone': client.phone,
                'car': client.car,
                'source': client.source,
              },
            },
          });
        },
        onEdit: () {
          Navigator.pop(dialogContext);
          _editClient(client, refresh);
        },
      ),
    );
  }
}
