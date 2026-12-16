// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardCalendar on _DashboardState {
  Future<void> _editCalendarEvent([
    Map<String, dynamic>? event,
    DateTime? initialDay,
  ]) async {
    if (!_canEdit('calendar')) return;
    final private =
        ((event?['extendedProperties'] as Map?)?['private'] as Map?) ?? {};
    final name = TextEditingController(text: private['name']?.toString() ?? '');
    final source = TextEditingController(
      text: private['source']?.toString() ?? '',
    );
    final car = TextEditingController(text: private['car']?.toString() ?? '');
    final performer = event?['id'] == null
        ? ''
        : private['performer']?.toString().trim() ?? '';
    final initialService =
        private['service']?.toString() ?? event?['summary']?.toString() ?? '';

    final duration = TextEditingController(
      text:
          private['duration']?.toString() ??
          _templateDurationText(initialService),
    );
    final phone = TextEditingController(
      text: private['phone']?.toString() ?? '',
    );
    final note = TextEditingController(text: private['note']?.toString() ?? '');
    String status = private['status']?.toString() ?? 'Записан';
    final originalStatus = status;
    final rows = <Map<String, dynamic>>[
      for (final item in bookingLineItems(event))
        {
          'type': item['type'] == 'Товар' ? 'Товар' : 'Услуга',
          'name': TextEditingController(text: item['name']),
          'price': TextEditingController(text: item['price']),
        },
    ];
    void applyServiceDurationTemplates() {
      final hours = calculateServiceTemplateDuration(
        rows
            .where((row) => row['type'] == 'Услуга')
            .map((row) => (row['name'] as TextEditingController).text),
        serviceDurations,
      );
      duration.text = hours > 0 ? formatDealNumber(hours) : '1';
    }

    DateTime when = (initialDay ?? selectedCalendarDay).add(
      const Duration(hours: 10),
    );
    final existingStart =
        ((event?['start'] as Map?)?['dateTime'] ??
                (event?['start'] as Map?)?['date'])
            ?.toString();
    if (existingStart != null && existingStart.isNotEmpty) {
      when = _googleToMoscow(existingStart, when);
    }
    final localId = 'appointment-${DateTime.now().microsecondsSinceEpoch}';
    Future<void> persist(DateTime endsAt, VoidCallback onSaved) async {
      final items = [
        for (final row in rows)
          {
            'type': row['type'] as String,
            'name': (row['name'] as TextEditingController).text.trim(),
            'price': (row['price'] as TextEditingController).text.trim(),
          },
      ];
      final totalCost = items.fold<double>(
        0,
        (total, item) =>
            item['type'] == 'Услуга' ? total + _num(item['price']!) : total,
      );
      final servicesText = items
          .map((item) => "${item['type']}: ${item['name']}")
          .join(' + ');
      final itemsText = items
          .map(
            (item) =>
                "${item['type']}: ${item['name']}"
                "${item['price']!.isEmpty ? '' : ' — ${item['price']} ₽'}",
          )
          .join('\n');
      final costText = formatDealNumber(totalCost);
      final existingClient = _findClientForUpsert(name.text, phone.text);
      void saveClient() => _upsertClient(
        name: name.text,
        phone: phone.text,
        car: car.text,
        source: source.text,
        note: note.text.trim().isEmpty ? existingClient?.note ?? '' : note.text,
      );
      final clientId =
          existingClient?.id ??
          stableClientId(phone: phone.text, name: name.text);
      final newVehicle = car.text.trim();
      final vehicleId = existingClient?.vehicleIdFor(newVehicle);
      final body = <String, dynamic>{
        'summary': servicesText,
        'description': _appointmentDescription(
          name: name.text,
          source: source.text,
          car: car.text,
          service: servicesText,
          cost: costText,
          phone: phone.text,
          note: note.text,
          performer: performer,
        ),
        'extendedProperties': {
          'private': {
            'clientId': clientId,
            'dealId': event?['extendedProperties'] is Map
                ? (((event?['extendedProperties'] as Map)['private']
                          as Map?)?['dealId'] ??
                      '')
                : '',
            'name': name.text.trim(),
            'source': source.text.trim(),
            'car': car.text.trim(),
            'vehicleId':
                vehicleId ??
                (newVehicle.isEmpty
                    ? ''
                    : stableVehicleId(clientId, newVehicle)),
            'createdBy': private['createdBy']?.toString().isNotEmpty == true
                ? private['createdBy'].toString()
                : currentUserId,
            'createdAt': private['createdAt']?.toString().isNotEmpty == true
                ? private['createdAt'].toString()
                : DateTime.now().toIso8601String(),
            'performer': performer,
            'service': servicesText,
            'cost': costText,
            'items': jsonEncode(items),
            'status': status,
            'bookingType': rows.map((r) => r['type']).join(', '),
            'phone': phone.text.trim(),
            'note': note.text.trim(),
            'duration': duration.text.trim().isEmpty
                ? '1'
                : duration.text.trim(),
          },
        },
        'start': {'dateTime': _moscowIso(when), 'timeZone': 'Europe/Moscow'},
        'end': {'dateTime': _moscowIso(endsAt), 'timeZone': 'Europe/Moscow'},
        'reminders': {
          'useDefault': false,
          'overrides': [
            {'method': 'popup', 'minutes': 120},
            {'method': 'email', 'minutes': 1440},
          ],
        },
      };
      final id = event?['id']?.toString();
      if (!_usesGoogleCalendar) {
        final saved = body;
        final savedId = id ?? localId;
        saved['id'] = savedId;
        saved['updated'] = DateTime.now().toIso8601String();
        final next = [...calendarEvents];
        final index = next.indexWhere(
          (item) => item['id']?.toString() == savedId,
        );
        if (index >= 0) {
          next[index] = saved;
        } else {
          next.add(saved);
        }
        if (!await prefs.setString('calendar_events_cache', jsonEncode(next))) {
          throw StateError(
            'Не удалось сохранить запись в CRM. Повторите попытку.',
          );
        }
        if (mounted) {
          setState(() {
            calendarViewDate = DateTime(when.year, when.month);
            selectedCalendarDay = DateTime(when.year, when.month, when.day);
            calendarEvents
              ..clear()
              ..addAll(next);
            calendarStatus = 'Запись сохранена в общей CRM.';
          });
        }
        onSaved();
        saveClient();
        await _recordIncomingAppointments(calendarEvents);
        _audit(id == null ? 'Создана' : 'Изменена', 'Запись', name.text.trim());
        _enqueueCloudSnapshot(
          'Запись',
          '${id == null ? 'Создана' : 'Изменена'} запись ${name.text.trim()}',
        );
        String? vkError;
        if (id == null) {
          final notification = await _notifyVkAboutAppointment(
            when: when,
            name: name.text,
            source: source.text,
            car: car.text,
            service: servicesText,
            cost: costText,
            phone: phone.text,
            note: note.text,
            items: itemsText,
            performer: performer,
          );
          vkError = notification.error;
          if (vkError == null && notification.id != null) {
            await _rememberVkAppointmentMessage(savedId, notification.id!);
          }
        } else if (status != 'Записан' && status != originalStatus) {
          vkError = await _removeVkAppointmentMessage(savedId);
        } else if (status == 'Записан') {
          final deleteError = await _removeVkAppointmentMessage(savedId);
          if (deleteError == null) {
            final notification = await _notifyVkAboutAppointment(
              when: when,
              name: name.text,
              source: source.text,
              car: car.text,
              service: servicesText,
              cost: costText,
              phone: phone.text,
              note: note.text,
              items: itemsText,
              performer: performer,
            );
            vkError = notification.error;
            if (vkError == null && notification.id != null) {
              await _rememberVkAppointmentMessage(savedId, notification.id!);
            }
          } else {
            vkError = deleteError;
          }
        }
        final summaryError = await _sendVkAppointmentsSummary();
        vkError ??= summaryError;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                vkError == null
                    ? 'Запись сохранена и будет синхронизирована'
                    : 'Запись сохранена, но ВК: $vkError',
              ),
            ),
          );
        }
        return;
      }
      final saved = await _writeGoogleCalendarEvent(
        method: id == null ? 'POST' : 'PATCH',
        eventId: id,
        body: body,
      );
      if (mounted) {
        setState(() {
          calendarViewDate = DateTime(when.year, when.month);
          selectedCalendarDay = DateTime(when.year, when.month, when.day);
          final savedId = saved['id']?.toString();
          if (savedId != null) {
            final index = calendarEvents.indexWhere(
              (item) => item['id']?.toString() == savedId,
            );
            if (index >= 0) {
              calendarEvents[index] = saved;
            } else {
              calendarEvents.add(saved);
            }
          }
          calendarStatus =
              'Запись сохранена в «$calendarName». Обновляю календарь…';
        });
      }
      onSaved();
      saveClient();
      _audit(id == null ? 'Создана' : 'Изменена', 'Запись', name.text.trim());
      await _loadCalendarEvents();
      String? vkError;
      if (id == null) {
        final notification = await _notifyVkAboutAppointment(
          when: when,
          name: name.text,
          source: source.text,
          car: car.text,
          service: servicesText,
          cost: costText,
          phone: phone.text,
          note: note.text,
          items: itemsText,
          performer: performer,
        );
        vkError = notification.error;
        final savedId = saved['id']?.toString();
        if (vkError == null && savedId != null && notification.id != null) {
          await _rememberVkAppointmentMessage(savedId, notification.id!);
        }
      } else if (status != 'Записан' && status != originalStatus) {
        vkError = await _removeVkAppointmentMessage(id);
      } else if (status == 'Записан') {
        // Перенос/изменение записи: старое уведомление заменяется новым.
        vkError = await _removeVkAppointmentMessage(id);
        if (vkError == null) {
          final notification = await _notifyVkAboutAppointment(
            when: when,
            name: name.text,
            source: source.text,
            car: car.text,
            service: servicesText,
            cost: costText,
            phone: phone.text,
            note: note.text,
            items: itemsText,
            performer: performer,
          );
          vkError = notification.error;
          if (vkError == null && notification.id != null) {
            await _rememberVkAppointmentMessage(id, notification.id!);
          }
        }
      }
      final summaryError = await _sendVkAppointmentsSummary();
      vkError ??= summaryError;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              vkError == null
                  ? 'Запись сохранена'
                  : 'Запись сохранена, но ВК: $vkError',
            ),
          ),
        );
      }
    }

    final catalog = _servicePickerEntries();
    final formKey = GlobalKey<FormState>();
    final fields = <TextEditingController>[
      name,
      phone,
      car,
      source,
      duration,
      note,
      for (final row in rows) ...[
        row['name'] as TextEditingController,
        row['price'] as TextEditingController,
      ],
    ];
    String timeLabel(DateTime date) =>
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final time = TextEditingController(text: timeLabel(when));
    fields.add(time);
    final timePattern = RegExp(r'^([0-9]{1,2})[:.]([0-9]{2})$');
    TimeOfDay? enteredTime() {
      final match = timePattern.firstMatch(time.text.trim());
      if (match == null) return null;
      final hour = int.parse(match[1]!);
      final minute = int.parse(match[2]!);
      return hour < 24 && minute < 60
          ? TimeOfDay(hour: hour, minute: minute)
          : null;
    }

    final submitKey = GlobalKey();
    var saving = false;
    String? saveError;
    var showDetails =
        note.text.isNotEmpty || source.text.isNotEmpty || status != 'Записан';
    var query = '';
    var searchByPhone = false;
    Client? selectedClient;
    Future<void>? pendingSave;
    Future<void>? routeTransition;

    Widget fieldRow(List<Widget> children, {required bool wide}) {
      if (!wide) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: children,
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [for (final child in children) Expanded(child: child)],
      );
    }

    Future<void> save(BuildContext ctx, StateSetter setDialog) async {
      if (saving) return;
      final invalid = formKey.currentState!.validateGranularly().firstOrNull;
      if (invalid != null) {
        Scrollable.ensureVisible(
          invalid.context,
          duration: const Duration(milliseconds: 180),
          alignment: .35,
        );
        return;
      }
      final pickedTime = enteredTime()!;
      when = DateTime(
        when.year,
        when.month,
        when.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      final durationHours = _num(duration.text);
      final endsAt = when.add(Duration(minutes: (durationHours * 60).round()));
      final conflict = calendarResourceConflict(
        calendarEvents,
        when,
        endsAt,
        ignoreId: event?['id']?.toString(),
        performer: performer,
        vehicleId: _candidateVehicleId(
          name: name.text,
          phone: phone.text,
          car: car.text,
        ),
        vehicle: car.text,
      );
      if (conflict != null) {
        final time = MaterialLocalizations.of(ctx);
        final start = time.formatTimeOfDay(
          TimeOfDay.fromDateTime(conflict.start),
        );
        final end = time.formatTimeOfDay(TimeOfDay.fromDateTime(conflict.end));
        setDialog(
          () => saveError =
              '${_calendarConflictText(conflict.kind)}. Занято: ${_formatCrmDate(conflict.start)} $start–$end.',
        );
        return;
      }

      setDialog(() {
        saving = true;
        saveError = null;
      });
      var committed = false;
      try {
        await persist(endsAt, () {
          committed = true;
          if (ctx.mounted) {
            animateSavedButton(submitKey);
            Navigator.pop(ctx);
          }
        });
      } catch (error) {
        final message = error is StateError
            ? error.message.toString()
            : 'Не удалось сохранить запись. Проверьте соединение и повторите попытку.';
        if (!committed && ctx.mounted) {
          setDialog(() {
            saving = false;
            saveError = message;
          });
        } else if (committed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Запись сохранена. Не удалось завершить синхронизацию или отправить уведомление.',
              ),
            ),
          );
        }
      }
    }

    await showDialog<void>(
      barrierDismissible: false,
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (ctx) {
        routeTransition ??= ModalRoute.of(ctx)?.completed;
        return StatefulBuilder(
          builder: (ctx, setDialog) {
            final theme = Theme.of(ctx);
            final colors = theme.colorScheme;
            final locale = MaterialLocalizations.of(ctx);
            final matchedClients = clients
                .where((client) {
                  if (searchByPhone) {
                    final digits = normalizePhone(query).replaceAll('+', '');
                    return digits.length >= 3 &&
                        [client.phone, ...client.phones].any(
                          (value) => normalizePhone(value).contains(digits),
                        );
                  }
                  return query.length >= 2 &&
                      client.name.toLowerCase().contains(query.toLowerCase());
                })
                .take(4);
            final selectedCars =
                selectedClient?.cars
                    .where((value) => value.trim().isNotEmpty)
                    .toSet() ??
                {};
            final total = rows.fold<double>(0, (total, row) {
              if (row['type'] != 'Услуга') return total;
              final price = _num((row['price'] as TextEditingController).text);
              return price.isFinite && price > 0 ? total + price : total;
            });
            final totalLabel = total == 0
                ? '—'
                : total == total.roundToDouble()
                ? formatRubles(total)
                : '${formatDealNumber(total).replaceFirst('.', ',')} ₽';
            final startTimeLabel = enteredTime() == null
                ? ''
                : ' · ${time.text.trim()}';
            void submit() {
              if (!saving) pendingSave = save(ctx, setDialog);
            }

            final footer = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (saveError != null)
                  MotionError(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        saveError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    Semantics(
                      label: 'Итого',
                      child: BookingValueMotion(
                        value: totalLabel,
                        child: Text.rich(
                          TextSpan(
                            text: 'Итого  ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            children: [
                              TextSpan(
                                text: totalLabel,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx),
                          child: const Text('Отмена'),
                        ),
                        DashboardPressMotion(
                          builder: (states) => FilledButton.icon(
                            key: submitKey,
                            statesController: states,
                            onPressed: saving ? null : submit,
                            icon: saving
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded, size: 18),
                            label: Text(saving ? 'Сохранение…' : 'Сохранить'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            );
            Widget clientSection(bool wide) => _CrmFormSection(
              bookingStyle: true,
              title: 'Клиент',
              icon: Icons.person_outline_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  fieldRow([
                    TextField(
                      controller: name,
                      autofocus: event == null && wide,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Имя клиента',
                      ),
                      onChanged: (value) => setDialog(() {
                        selectedClient = null;
                        query = value.trim();
                        searchByPhone = false;
                      }),
                    ),
                    TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Телефон'),
                      onChanged: (value) => setDialog(() {
                        selectedClient = null;
                        query = value.trim();
                        searchByPhone = true;
                      }),
                    ),
                    TextField(
                      controller: car,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Автомобиль',
                      ),
                      onTap: () => setDialog(() => query = ''),
                      onChanged: (_) => setDialog(() {}),
                    ),
                  ], wide: wide),
                  if (matchedClients.isNotEmpty)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final client in matchedClients)
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.person_outline_rounded,
                                size: 19,
                              ),
                              title: Text(
                                client.name.isEmpty
                                    ? client.phone
                                    : client.name,
                              ),
                              subtitle: Text(
                                [client.phone, client.car]
                                    .where((value) => value.isNotEmpty)
                                    .join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(
                                Icons.north_west_rounded,
                                size: 16,
                              ),
                              onTap: () => setDialog(() {
                                final digits = normalizePhone(
                                  query,
                                ).replaceAll('+', '');
                                final selectedPhone = searchByPhone
                                    ? client.phones
                                          .where(
                                            (value) => normalizePhone(
                                              value,
                                            ).contains(digits),
                                          )
                                          .firstOrNull
                                    : null;
                                selectedClient = client;
                                name.text = client.name;
                                phone.text =
                                    selectedPhone ??
                                    (client.phone.isNotEmpty
                                        ? client.phone
                                        : client.phones.firstOrNull ?? '');
                                car.text = client.car.isNotEmpty
                                    ? client.car
                                    : client.cars.firstOrNull ?? '';
                                if (source.text.trim().isEmpty) {
                                  source.text = client.source;
                                }
                                query = '';
                              }),
                            ),
                        ],
                      ),
                    ),
                  if (selectedCars.length > 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final vehicle in selectedCars)
                          ChoiceChip(
                            label: Text(vehicle),
                            selected: car.text == vehicle,
                            onSelected: (_) =>
                                setDialog(() => car.text = vehicle),
                          ),
                      ],
                    ),
                ],
              ),
            );
            Widget scheduleSection(bool wide, bool medium) {
              final scheduleFields = <Widget>[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: when,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && ctx.mounted) {
                      setDialog(() => when = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(
                    _formatCrmDate(when),
                    semanticsLabel:
                        'Выбрать дату, ${locale.formatFullDate(when)}',
                    maxLines: 1,
                  ),
                ),
                TextFormField(
                  controller: time,
                  keyboardType: TextInputType.datetime,
                  textInputAction: TextInputAction.next,
                  validator: (_) =>
                      enteredTime() == null ? 'Формат ЧЧ:ММ' : null,
                  onChanged: (_) => setDialog(() {}),
                  decoration: InputDecoration(
                    labelText: 'Время',
                    hintText: 'ЧЧ:ММ',
                    suffixIcon: IconButton(
                      tooltip: 'Выбрать время',
                      icon: const Icon(Icons.access_time_rounded, size: 18),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime:
                              enteredTime() ?? TimeOfDay.fromDateTime(when),
                          builder: (context, child) => MediaQuery(
                            data: MediaQuery.of(
                              context,
                            ).copyWith(alwaysUse24HourFormat: true),
                            child: child!,
                          ),
                        );
                        if (picked != null && ctx.mounted) {
                          setDialog(
                            () => time.text =
                                '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
                          );
                        }
                      },
                    ),
                  ),
                ),
              ];
              return _CrmFormSection(
                bookingStyle: true,
                title: 'Дата и время',
                icon: Icons.schedule_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    if (wide)
                      fieldRow(scheduleFields, wide: true)
                    else if (medium) ...[
                      fieldRow(scheduleFields.take(2).toList(), wide: true),
                      fieldRow(scheduleFields.skip(2).toList(), wide: true),
                    ] else
                      fieldRow(scheduleFields, wide: false),
                  ],
                ),
              );
            }

            Widget itemsSection(bool wide) => _CrmFormSection(
              bookingStyle: true,
              title: 'Услуги',
              icon: Icons.receipt_long_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final row in rows)
                    KeyedSubtree(
                      key: ObjectKey(row),
                      child: Builder(
                        builder: (context) {
                          final rowName = row['name'] as TextEditingController;
                          final isService = row['type'] == 'Услуга';
                          final selectedEntry = catalog
                              .where(
                                (item) =>
                                    item.isService == isService &&
                                    item.name == rowName.text,
                              )
                              .firstOrNull;
                          final itemPicker = FormField<BookingCatalogEntry>(
                            initialValue: selectedEntry,
                            validator: (_) =>
                                rowName.text.isNotEmpty &&
                                    (!isService ||
                                        catalog.any(
                                          (item) =>
                                              item.name == rowName.text &&
                                              item.isService ==
                                                  (row['type'] == 'Услуга'),
                                        ))
                                ? null
                                : 'Выберите позицию из справочника',
                            builder: (field) {
                              Future<void> choose() async {
                                final picked =
                                    await showDialog<BookingCatalogEntry>(
                                      context: ctx,
                                      builder: (_) => BookingCatalogDialog(
                                        entries: catalog,
                                        initialService: true,
                                        servicesOnly: true,
                                        selectedName: rowName.text,
                                      ),
                                    );
                                if (picked == null ||
                                    !field.mounted ||
                                    !ctx.mounted) {
                                  return;
                                }
                                field.didChange(picked);
                                setDialog(() {
                                  row['type'] = picked.isService
                                      ? 'Услуга'
                                      : 'Товар';
                                  rowName.text = picked.name;
                                  applyServiceDurationTemplates();
                                });
                                if (field.hasError) field.validate();
                              }

                              final name = rowName.text.isEmpty
                                  ? 'Выбрать услугу'
                                  : rowName.text;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 4,
                                children: [
                                  Semantics(
                                    container: true,
                                    button: true,
                                    label: selectedEntry == null
                                        ? name
                                        : '$name, ${selectedEntry.group}',
                                    onTap: choose,
                                    excludeSemantics: true,
                                    child: OutlinedButton(
                                      onPressed: choose,
                                      style: OutlinedButton.styleFrom(
                                        alignment: Alignment.centerLeft,
                                        minimumSize: const Size(0, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        spacing: 10,
                                        children: [
                                          Icon(
                                            selectedEntry == null
                                                ? Icons.search_rounded
                                                : isService
                                                ? Icons.handyman_outlined
                                                : Icons.inventory_2_outlined,
                                            size: 18,
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                if (selectedEntry != null)
                                                  Text(
                                                    '${row['type']} · ${selectedEntry.group}',
                                                    style: theme
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: colors
                                                              .onSurfaceVariant,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (field.hasError)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 12),
                                      child: Text(
                                        field.errorText!,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: colors.error),
                                      ),
                                    ),
                                ],
                              );
                            },
                          );
                          final price = TextFormField(
                            controller: row['price'] as TextEditingController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Цена, ₽',
                            ),
                            onChanged: (_) => setDialog(() {}),
                            validator: (value) {
                              if (!isService && (value ?? '').trim().isEmpty) {
                                return null;
                              }
                              final amount = _num(value ?? '');
                              return amount.isFinite && amount > 0
                                  ? null
                                  : 'Укажите цену';
                            },
                          );
                          final remove = rows.length > 1
                              ? IconButton(
                                  tooltip: 'Убрать позицию',
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 20,
                                  ),
                                  onPressed: () => setDialog(() {
                                    rows.remove(row);
                                    applyServiceDurationTemplates();
                                  }),
                                )
                              : null;
                          if (!wide) {
                            return Column(
                              spacing: 8,
                              children: [
                                itemPicker,
                                Row(
                                  spacing: 8,
                                  children: [
                                    Expanded(child: price),
                                    ?remove,
                                  ],
                                ),
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 10,
                            children: [
                              Expanded(child: itemPicker),
                              SizedBox(width: 128, child: price),
                              ?remove,
                            ],
                          );
                        },
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Добавить позицию'),
                      onPressed: () => setDialog(() {
                        final item = TextEditingController();
                        final price = TextEditingController();
                        fields.addAll([item, price]);
                        rows.add({
                          'type': 'Услуга',
                          'name': item,
                          'price': price,
                        });
                      }),
                    ),
                  ),
                ],
              ),
            );
            Widget detailsSection(bool wide) => _CrmFormSection(
              bookingStyle: true,
              title: 'Дополнительно',
              icon: Icons.tune_rounded,
              expanded: showDetails,
              onToggle: () => setDialog(() => showDetails = !showDetails),
              child: Column(
                spacing: 10,
                children: [
                  fieldRow([
                    DropdownButtonFormField<String>(
                      initialValue:
                          _DashboardState.clientStatuses.contains(status)
                          ? status
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Статус клиента / заказа',
                      ),
                      items: [
                        for (final value in _DashboardState.clientStatuses)
                          if (value != 'Выполнен' || originalStatus == value)
                            DropdownMenuItem(
                              value: value,
                              child: Text(
                                value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: (value) =>
                          setDialog(() => status = value ?? status),
                    ),
                    TextField(
                      controller: source,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Откуда записан',
                      ),
                    ),
                  ], wide: wide),
                  TextField(
                    controller: note,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Заметка'),
                  ),
                ],
              ),
            );

            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                    submit,
                const SingleActivator(LogicalKeyboardKey.enter, control: true):
                    submit,
              },
              child: PopScope(
                canPop: !saving,
                child: DashboardDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                  constraints: const BoxConstraints(
                    maxWidth: 822,
                    maxHeight: 710,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 620;
                      final inset = wide ? 24.0 : 14.0;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BookingFormHeader(
                            title: event == null
                                ? 'Новая запись'
                                : 'Изменить запись',
                            subtitle:
                                '${locale.formatFullDate(when)}$startTimeLabel',
                            onClose: saving ? null : () => Navigator.pop(ctx),
                          ),
                          const Divider(height: 1),
                          Flexible(
                            child: AbsorbPointer(
                              absorbing: saving,
                              child: Form(
                                key: formKey,
                                child: SingleChildScrollView(
                                  padding: EdgeInsets.fromLTRB(
                                    inset,
                                    16,
                                    inset,
                                    16,
                                  ),
                                  child: BookingFormEntrance(
                                    children: [
                                      clientSection(wide),
                                      scheduleSection(
                                        wide,
                                        constraints.maxWidth >= 345,
                                      ),
                                      itemsSection(wide),
                                      detailsSection(wide),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, 12, inset, 12),
                            child: footer,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    await pendingSave;
    await routeTransition;
    for (final field in fields) {
      field.dispose();
    }
  }

  Future<bool> _deleteCalendarEvent(
    Map<String, dynamic> event, {
    required String archivedStatus,
    String reason = '',
    String? actualPerformers,
  }) async {
    if (!_canEdit('calendar')) return false;
    final id = event['id']?.toString();
    if (id == null) return false;
    final properties = event['extendedProperties'] as Map? ?? {};
    final archived = {
      ...event,
      'archivedStatus': archivedStatus,
      'archivedAt': DateTime.now().toIso8601String(),
      'cancellationReason': reason,
      if (actualPerformers != null)
        'extendedProperties': {
          ...properties,
          'private': {
            ...(properties['private'] as Map? ?? {}),
            'status': archivedStatus,
            'performer': actualPerformers,
          },
        },
    };
    void removeFromCalendar() {
      calendarEvents.removeWhere((item) => item['id']?.toString() == id);
      archivedCalendarEvents.add(archived);
      if (mounted) setState(() {});
    }

    if (!_usesGoogleCalendar) {
      final persisted = await prefs.setString(
        'calendar_events_cache',
        jsonEncode(
          calendarEvents.where((item) => item['id']?.toString() != id).toList(),
        ),
      );
      if (!persisted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Не удалось убрать запись из календаря. Повторите закрытие.',
              ),
            ),
          );
        }
        return false;
      }
      removeFromCalendar();
      _audit(
        archivedStatus == 'Выполнен' ? 'Завершена' : 'Отменена',
        'Запись',
        '${event['summary'] ?? 'Запись'}${reason.isEmpty ? '' : ': $reason'}',
      );
      _enqueueCloudSnapshot(
        'Запись',
        '$archivedStatus: ${event['summary'] ?? 'Запись'}',
      );
      await _removeVkAppointmentMessage(id);
      await _sendVkAppointmentsSummary();
      return true;
    }
    try {
      await _writeGoogleCalendarEvent(method: 'DELETE', eventId: id);
      removeFromCalendar();
      await _removeVkAppointmentMessage(id);
      _audit(
        archivedStatus == 'Выполнен' ? 'Завершена' : 'Отменена',
        'Запись',
        '${event['summary'] ?? 'Запись'}${reason.isEmpty ? '' : ': $reason'}',
      );
      await _loadCalendarEvents();
      await _sendVkAppointmentsSummary();
      return true;
    } catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message.toString()
            : 'Не удалось удалить запись из Google Календаря.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
      return false;
    }
  }

  Future<void> _cancelCalendarEvent(
    Map<String, dynamic> event, {
    String status = 'Отменена',
  }) async {
    if (!_canEdit('calendar')) return;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => DashboardAlertDialog(
          title: Text(
            status == 'Не приехал' ? 'Клиент не приехал' : 'Отменить запись?',
          ),
          content: TextField(
            controller: reason,
            autofocus: true,
            maxLines: 2,
            onChanged: (_) => refresh(() {}),
            decoration: const InputDecoration(labelText: 'Причина отмены'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Назад'),
            ),
            ElevatedButton(
              onPressed: isCancellationReasonValid(reason.text)
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              child: const Text('Подтвердить'),
            ),
          ],
        ),
      ),
    );
    final value = reason.text.trim();
    reason.dispose();
    if (confirmed != true || value.isEmpty) return;
    await _deleteCalendarEvent(event, archivedStatus: status, reason: value);
  }

  Future<void> _showAppointmentActions(Map<String, dynamic> event) async {
    final action = await showDialog<CalendarAppointmentAction>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => CalendarAppointmentDialog(
        event: event,
        timeLabel: _eventTime,
        canEdit: _canEdit('calendar'),
        canComplete: _canEdit('deals'),
        mainTextColor: _mainTextColor,
        mutedTextColor: _mutedTextColor,
      ),
    );
    if (!mounted || action == null) return;
    if (action == CalendarAppointmentAction.move) {
      await _editCalendarEvent(event);
      return;
    }
    if (action == CalendarAppointmentAction.arrived) {
      if (!_canEdit('deals')) return;
      final id = event['id']?.toString();
      if (id == null) return;
      final dealPrefix = 'calendar-deal-${Uri.encodeComponent(id)}/';
      final savedWorks = manualDealRows
          .where((row) => row.length > 21 && row[21].startsWith(dealPrefix))
          .toList();
      var actualPerformers = savedWorks
          .expand((row) => row[4].split(','))
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty)
          .toSet()
          .join(', ');
      final added =
          savedWorks.isNotEmpty ||
          await _createManualDeal(
            event,
            appointmentDealPrefix: dealPrefix,
            onAppointmentCompleted: (value) => actualPerformers = value,
          );
      if (added && mounted) {
        final closed = await _deleteCalendarEvent(
          event,
          archivedStatus: 'Выполнен',
          reason: 'Сделка создана в CRM',
          actualPerformers: actualPerformers,
        );
        if (closed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Запись завершена. Работы сохранены в сделках.'),
            ),
          );
        }
      }
    } else {
      await _cancelCalendarEvent(event, status: 'Не приехал');
    }
  }

  Widget _appointments() {
    return _calendarWorkspace();
  }

  Future<void> _calendarSettings() async {
    if (!_usesGoogleCalendar) {
      final action = await showDialog<String>(
        context: context,
        animationStyle: dashboardDialogMotion(context),
        builder: (context) => DashboardAlertDialog(
          title: const Text('Настройки записей'),
          content: const Text(
            'Общие записи CRM синхронизируются с сервером автоматически. '
            'Google Календарь можно подключить как отдельный источник записей.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Закрыть'),
            ),
            if (canManageIntegrations)
              TextButton.icon(
                onPressed: () => Navigator.pop(context, 'google'),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Подключить Google'),
              ),
            TextButton.icon(
              onPressed: () => Navigator.pop(context, 'refresh'),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Обновить'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (action == 'refresh') {
        await _refreshWorkspaceFromCloud();
        return;
      }
      if (action == 'google') {
        final confirmed = await showDialog<bool>(
          context: context,
          animationStyle: dashboardDialogMotion(context),
          builder: (context) => DashboardAlertDialog(
            title: const Text('Подключить Google Календарь?'),
            content: const Text(
              'После подключения Google станет источником записей. '
              'Существующие записи CRM автоматически в Google не переносятся.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Продолжить'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) await _connectCalendar();
      }
      return;
    }
    final action = await showDialog<CalendarSettingsAction>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => CalendarSettingsDialog(
        calendarName: calendarName,
        status: calendarStatus,
        canConfigure: canManageIntegrations,
        hasClientSecret: calendarClientSecret.isNotEmpty,
      ),
    );
    if (!mounted) return;
    switch (action) {
      case CalendarSettingsAction.choose:
        unawaited(_chooseCalendar());
      case CalendarSettingsAction.refresh:
        unawaited(_loadCalendarEvents());
      case CalendarSettingsAction.reconnect:
        unawaited(_connectCalendar());
      case CalendarSettingsAction.configureSecret:
        unawaited(_configureCalendarClientSecret());
      case null:
        break;
    }
  }

  Widget _calendarEventTile(Map<String, dynamic> event) => CalendarEventTile(
    event: event,
    selectedDay: selectedCalendarDay,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    canEdit: _canEdit('calendar'),
    timeLabel: _eventTime,
    onOpen: _showAppointmentActions,
    onEdit: _editCalendarEvent,
    onCancel: _cancelCalendarEvent,
    onRepeat: _repeatCalendarEvent,
    onMoveToDay: _moveEventToDay,
  );

  Future<void> _repeatCalendarEvent(Map<String, dynamic> event) async {
    if (!_canEdit('calendar')) return;
    final start = _eventStart(event);
    if (start == null) return;
    final end = _eventEnd(event) ?? start.add(const Duration(hours: 1));
    final copy = Map<String, dynamic>.from(event)
      ..remove('id')
      ..remove('etag')
      ..remove('htmlLink');
    final shiftedStart = start.add(const Duration(days: 7));
    final shiftedEnd = end.add(const Duration(days: 7));
    copy['start'] = {
      'dateTime': _moscowIso(shiftedStart),
      'timeZone': 'Europe/Moscow',
    };
    copy['end'] = {
      'dateTime': _moscowIso(shiftedEnd),
      'timeZone': 'Europe/Moscow',
    };
    await _editCalendarEvent(copy);
  }

  Future<void> _moveEventToDay(Map<String, dynamic> event, DateTime day) async {
    final start = _eventStart(event);
    if (start == null || !_canEdit('calendar')) return;
    final shifted = DateTime(
      day.year,
      day.month,
      day.day,
      start.hour,
      start.minute,
    );
    final private =
        ((event['extendedProperties'] as Map?)?['private'] as Map?) ?? {};
    final hours = (_num(
      private['duration']?.toString() ?? '1',
    )).clamp(.25, 24).toDouble();
    final conflict = _calendarConflict(
      shifted,
      shifted.add(Duration(minutes: (hours * 60).round())),
      ignoreId: event['id']?.toString(),
      performer: private['performer']?.toString() ?? '',
      vehicleId: private['vehicleId']?.toString() ?? '',
      vehicle: private['car']?.toString() ?? '',
    );
    if (conflict != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_calendarConflictText(conflict))),
        );
      }
      return;
    }
    final id = event['id']?.toString();
    if (id == null) return;
    try {
      if (!_usesGoogleCalendar) {
        final updated = {
          ...event,
          'start': {
            'dateTime': _moscowIso(shifted),
            'timeZone': 'Europe/Moscow',
          },
          'end': {
            'dateTime': _moscowIso(
              shifted.add(Duration(minutes: (hours * 60).round())),
            ),
            'timeZone': 'Europe/Moscow',
          },
          'updated': DateTime.now().toIso8601String(),
        };
        final next = [
          for (final item in calendarEvents)
            if (item['id']?.toString() == id) updated else item,
        ];
        if (!await prefs.setString('calendar_events_cache', jsonEncode(next))) {
          throw StateError('Не удалось перенести запись.');
        }
        if (mounted) {
          setState(() {
            calendarEvents
              ..clear()
              ..addAll(next);
          });
        }
        _audit('Перенесена', 'Запись', event['summary']?.toString() ?? '');
        _enqueueCloudSnapshot('Запись', 'Запись перенесена');
        return;
      }
      await _writeGoogleCalendarEvent(
        method: 'PATCH',
        eventId: id,
        body: {
          'start': {
            'dateTime': _moscowIso(shifted),
            'timeZone': 'Europe/Moscow',
          },
          'end': {
            'dateTime': _moscowIso(
              shifted.add(Duration(minutes: (hours * 60).round())),
            ),
            'timeZone': 'Europe/Moscow',
          },
        },
      );
      await _loadCalendarEvents();
    } catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message.toString()
            : 'Не удалось перенести запись.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  List<Map<String, dynamic>> get _visibleCalendarEvents {
    return filterCalendarEvents(calendarEvents, calendarSearch);
  }

  List<Map<String, dynamic>> _eventsFor(DateTime day) =>
      calendarEventsForDay(_visibleCalendarEvents, day);
  void _moveCalendar(int amount) {
    setState(() {
      if (calendarViewMode == 'Месяц') {
        calendarViewDate = DateTime(
          calendarViewDate.year,
          calendarViewDate.month + amount,
        );
        selectedCalendarDay = DateTime(
          calendarViewDate.year,
          calendarViewDate.month,
          1,
        );
      } else {
        selectedCalendarDay = selectedCalendarDay.add(
          Duration(days: amount * (calendarViewMode == 'Неделя' ? 7 : 1)),
        );
        calendarViewDate = DateTime(
          selectedCalendarDay.year,
          selectedCalendarDay.month,
        );
      }
    });
  }

  Widget _calendarWorkspace() {
    final selectedEvents = _eventsFor(selectedCalendarDay);
    return CalendarWorkspace(
      calendarName: _usesGoogleCalendar ? calendarName : 'Общие записи CRM',
      viewMode: calendarViewMode,
      viewDate: calendarViewDate,
      selectedDay: selectedCalendarDay,
      selectedDayEventCount: selectedEvents.length,
      canEdit: _canEdit('calendar'),
      surfaceColor: _surfaceColor,
      borderColor: _cardBorderColor,
      mainTextColor: _mainTextColor,
      mutedTextColor: _mutedTextColor,
      calendarBody: switch (calendarViewMode) {
        'Месяц' => _monthCalendar(),
        'Неделя' => _weekCalendar(),
        'День' => Column(
          children: [
            if (isSameCalendarDay(now, selectedCalendarDay)) TimeRail(now: now),
            _dayCalendar(),
          ],
        ),
        _ => _calendarList(),
      },
      selectedDayTiles: selectedEvents.map(_calendarEventTile).toList(),
      onNewAppointment: () => _editCalendarEvent(),
      onNewForDay: () => _editCalendarEvent(null, selectedCalendarDay),
      onOpenSettings: _calendarSettings,
      onMove: _moveCalendar,
      onToday: () => setState(() {
        calendarViewDate = DateTime(now.year, now.month);
        selectedCalendarDay = DateTime(now.year, now.month, now.day);
      }),
      onViewModeChanged: (mode) => setState(() => calendarViewMode = mode),
      onSearchChanged: (value) {
        calendarSearchDebounce?.cancel();
        calendarSearchDebounce = Timer(AppConstants.searchDebounce, () {
          if (mounted) setState(() => calendarSearch = value);
        });
      },
    );
  }

  Widget _monthCalendar() {
    final first = DateTime(calendarViewDate.year, calendarViewDate.month, 1);
    final daysInMonth = DateTime(
      calendarViewDate.year,
      calendarViewDate.month + 1,
      0,
    ).day;
    final weekCount = ((first.weekday - 1 + daysInMonth + 6) ~/ 7);
    final cellCount = weekCount * 7;
    const weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    return Column(
      children: [
        Row(
          children: [
            for (final day in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: TextStyle(
                      color: _mutedTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            // Ограничиваем высоту строки: весь месяц (включая 31 число)
            // должен помещаться в рабочую область без вертикального скролла.
            final cellHeight = ((constraints.maxWidth / 7) / 1.55).clamp(
              54.0,
              76.0,
            );
            final ratio = constraints.maxWidth / 7 / cellHeight;
            return SizedBox(
              height: weekCount * cellHeight + 2,
              child: GridView.count(
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 7,
                childAspectRatio: ratio,
                children: [
                  for (var i = 0; i < cellCount; i++)
                    DashboardReveal(
                      delay: (i ~/ 7) * .045,
                      distance: 5,
                      duration: const Duration(milliseconds: 460),
                      child: _monthDayCell(
                        i < first.weekday - 1 ||
                                i >= first.weekday - 1 + daysInMonth
                            ? null
                            : DateTime(
                                calendarViewDate.year,
                                calendarViewDate.month,
                                i - (first.weekday - 1) + 1,
                              ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _monthDayCell(DateTime? day) {
    if (day == null) return const SizedBox();
    return CalendarDayCell(
      day: day,
      selected: isSameCalendarDay(day, selectedCalendarDay),
      today: isSameCalendarDay(day, DateTime.now()),
      events: _eventsFor(day),
      onSelect: () => setState(() => selectedCalendarDay = day),
      onOpen: _showAppointmentActions,
      onDrop: (event) => _moveEventToDay(event, day),
    );
  }

  Widget _weekCalendar() {
    final monday = selectedCalendarDay.subtract(
      Duration(days: selectedCalendarDay.weekday - 1),
    );
    const names = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    return SizedBox(
      height: 340,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth / 7).clamp(
            112.0,
            double.infinity,
          );
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  SizedBox(
                    width: width,
                    height: 340,
                    child: DashboardReveal(
                      delay: i * .035,
                      distance: 7,
                      duration: const Duration(milliseconds: 460),
                      child: CalendarWeekColumn(
                        day: monday.add(Duration(days: i)),
                        name: names[i],
                        selected: isSameCalendarDay(
                          monday.add(Duration(days: i)),
                          selectedCalendarDay,
                        ),
                        events: _eventsFor(monday.add(Duration(days: i))),
                        onSelect: () => setState(
                          () => selectedCalendarDay = monday.add(
                            Duration(days: i),
                          ),
                        ),
                        onOpen: _showAppointmentActions,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _calendarList() {
    final events = _visibleCalendarEvents;
    return SizedBox(
      height: 320,
      child: events.isEmpty
          ? const Center(
              child: CalendarEmptyState(
                message: 'Записей по вашему запросу нет',
              ),
            )
          : ListView.builder(
              itemCount: events.length,
              itemBuilder: (_, index) => DashboardReveal(
                key: ValueKey(events[index]['id']),
                delay: (index * .035).clamp(0, .3),
                distance: 8,
                duration: const Duration(milliseconds: 420),
                child: _calendarEventTile(events[index]),
              ),
            ),
    );
  }

  Widget _dayCalendar() {
    final events = _eventsFor(selectedCalendarDay);
    return SizedBox(
      height: 320,
      child: events.isEmpty
          ? const Center(
              child: CalendarEmptyState(
                message: 'На выбранный день записей нет',
              ),
            )
          : ListView.separated(
              itemCount: events.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) => DashboardReveal(
                delay: (index * .035).clamp(0, .3),
                distance: 8,
                duration: const Duration(milliseconds: 420),
                child: _calendarEventTile(events[index]),
              ),
            ),
    );
  }
}

class _CrmFormSection extends StatelessWidget {
  const _CrmFormSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.bookingStyle = false,
    this.expanded = true,
    this.onToggle,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final bool bookingStyle;
  final bool expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading = Row(
      spacing: 8,
      children: [
        if (bookingStyle)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(icon, size: 18, color: colors.onSurface),
            ),
          )
        else
          Icon(icon, size: 17, color: colors.onSurfaceVariant),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (onToggle != null)
          Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 19),
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onToggle == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 0),
            child: heading,
          )
        else
          Semantics(
            expanded: expanded,
            button: true,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                child: heading,
              ),
            ),
          ),
        if (bookingStyle && onToggle != null)
          AnimatedSize(
            duration: dashboardReduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 320),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(13, 0, 13, 12),
                    child: child,
                  )
                : const SizedBox.shrink(),
          )
        else if (expanded)
          Padding(
            padding: EdgeInsets.fromLTRB(13, onToggle == null ? 10 : 0, 13, 12),
            child: child,
          ),
      ],
    );
    if (bookingStyle) return BookingSectionSurface(child: body);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.onSurface.withValues(alpha: .035),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .55)),
      ),
      child: body,
    );
  }
}
