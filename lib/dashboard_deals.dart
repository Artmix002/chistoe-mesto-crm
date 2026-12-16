// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardDeals on _DashboardState {
  Future<bool?> _confirmDealPayoutWarning(
    BuildContext context,
    String warning,
  ) => showDialog<bool>(
    context: context,
    builder: (dialogContext) => DashboardAlertDialog(
      title: const Text('Проверьте выплаты'),
      content: Text(warning),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Вернуться'),
        ),
        if (warning.startsWith('Выплаты превышают'))
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить всё равно'),
          ),
      ],
    ),
  );

  void _startSheetLoad({bool clearError = false}) {
    _activeSheetLoads++;
    if (mounted) {
      setState(() {
        loading = true;
        if (clearError) sheetError = null;
      });
    }
  }

  void _finishSheetLoad() {
    _activeSheetLoads = (_activeSheetLoads - 1).clamp(0, 1 << 20);
    if (mounted) setState(() => loading = _activeSheetLoads > 0);
  }

  List<String> _archiveDealWithId(List<String> source, int index) {
    final row = List<String>.from(source);
    if (row.length < 22) row.addAll(List.filled(22 - row.length, ''));
    if (row[21].trim().isEmpty) row[21] = 'archive-financial-history-$index';
    return row;
  }

  Future<void> _loadDeals() async {
    final requestId = ++_dealsRequestId;
    final cancellation = _beginDealsRequest();
    _startSheetLoad();
    try {
      final history = await _serverRepository.readFinancialHistory(
        area: 'deals',
        cancellation: cancellation,
      );
      final rowsFromSheet = history['deals'];
      if (rowsFromSheet == null) throw StateError('Архив сделок отсутствует.');
      if (requestId != _dealsRequestId) return;
      // Рабочий лист «Август» может содержать несколько блоков с датами,
      // строками «Авто»/«ИТОГО» и параллельными финансовыми колонками. Нельзя
      // валидировать только первую строку как единую таблицу: это удаляло бы
      // все корректные сделки из legacy-листа ещё до импорта.
      final imported = importLegacyDealRows(rowsFromSheet);
      dealImportErrors = imported.errors;
      dealImportErrorSheet = 'Архив сделок';
      if (imported.rows.isEmpty && imported.errors.isNotEmpty) {
        dealsOffline = true;
        return;
      }
      syncedDealRows = [
        for (final (index, source) in imported.rows.indexed)
          _archiveDealWithId(source, index),
      ];
      dealsOffline = false;
      final syncedAt = DateTime.now();
      lastDealsSync = lastSheetsSync = syncedAt;
      lastDealsSheet = 'Архив сделок';
      _rebuildDealRows();
      await prefs.setString('cached_deals', jsonEncode(syncedDealRows));
      await prefs.setString('deals_last_sheet', 'Архив сделок');
      await prefs.setString('deals_last_sync', syncedAt.toIso8601String());
      await prefs.setString('sheets_last_sync', syncedAt.toIso8601String());
    } catch (e) {
      if (e is RequestCancelledException || requestId != _dealsRequestId) {
        return;
      }
      dealsOffline = true;
      try {
        final cached = prefs.getString('cached_deals');
        if (cached != null) {
          final cachedRows = (jsonDecode(cached) as List)
              .whereType<List>()
              .map((r) => r.map((x) => x.toString()).toList())
              .toList();
          syncedDealRows = [
            for (final (index, row) in cachedRows.indexed)
              _archiveDealWithId(row, index),
          ];
          _rebuildDealRows();
        }
      } catch (_) {}
      sheetError = syncedDealRows.isEmpty
          ? 'Не удалось загрузить историю сделок с CRM-сервера.'
          : 'CRM-сервер недоступен. Показаны сохранённые сделки.';
    } finally {
      _finishSheetLoad();
    }
  }

  String _weekday(String d) {
    final p = d.split('.');
    if (p.length != 3) return '';
    final dt = DateTime.tryParse('${p[2]}-${p[1]}-${p[0]}');
    if (dt == null) return '';
    return [
      'Понедельник',
      'Вторник',
      'Среда',
      'Четверг',
      'Пятница',
      'Суббота',
      'Воскресенье',
    ][dt.weekday - 1];
  }

  bool _inPeriod(String date) => matchesDealPeriod(
    date,
    filter: periodFilter,
    now: now,
    from: customFrom,
    to: customTo,
  );

  Future<void> _selectCustomDealPeriod() async {
    final today = DateTime(now.year, now.month, now.day);
    final selectedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year + 10),
      initialDateRange: customFrom != null && customTo != null
          ? DateTimeRange(start: customFrom!, end: customTo!)
          : DateTimeRange(
              start: DateTime(today.year, today.month, 1),
              end: calendarMonth(today).end,
            ),
    );
    if (selectedRange == null || !mounted) return;
    setState(() {
      periodFilter = 'Диапазон';
      customFrom = selectedRange.start;
      customTo = selectedRange.end;
      dealsPage = 0;
    });
  }

  Future<bool> _addManualDeal([Map<String, dynamic>? appointment]) =>
      _createManualDeal(appointment);

  Future<bool> _createManualDeal(
    Map<String, dynamic>? appointment, {
    String? appointmentDealPrefix,
    ValueChanged<String>? onAppointmentCompleted,
  }) async {
    if (!_canEdit('deals')) return false;
    final private =
        ((appointment?['extendedProperties'] as Map?)?['private'] as Map?) ??
        {};
    String preset(String key) => private[key]?.toString() ?? '';
    String two(int value) => value.toString().padLeft(2, '0');
    final today = DateTime.now();
    final date = TextEditingController(
      text: '${two(today.day)}.${two(today.month)}.${today.year}',
    );
    final client = TextEditingController(text: preset('name'));
    final phone = TextEditingController(text: preset('phone'));
    final car = TextEditingController(text: preset('car'));
    final closingAppointment = onAppointmentCompleted != null;
    final performers = userProfiles
        .where((profile) => profile.active && profile.name.trim().isNotEmpty)
        .toList();
    final selectedPerformers =
        <Map<String, TextEditingController>, Set<String>>{};
    final profileRateRows = <Map<String, TextEditingController>>{};
    String performerLabel(UserProfile profile) =>
        performers
                .where(
                  (p) =>
                      p.name.trim().toLowerCase() ==
                      profile.name.trim().toLowerCase(),
                )
                .length >
            1
        ? '${profile.name.trim()} · ${profile.id}'
        : profile.name.trim();
    final productRows = <Map<String, TextEditingController>>{};
    final bookedRows = <Map<String, TextEditingController>, String>{};
    final workControllers = <TextEditingController>[];
    Map<String, TextEditingController> workRow({
      String name = '',
      String price = '',
    }) {
      final row = {
        'name': TextEditingController(text: name),
        'price': TextEditingController(text: price),
        'executor': TextEditingController(),
        'expense': TextEditingController(),
        'workerPay': TextEditingController(),
        'businessPay': TextEditingController(),
        'dimaPay': TextEditingController(),
        'artemPay': TextEditingController(),
      };
      workControllers.addAll(row.values);
      selectedPerformers[row] = {
        if (closingAppointment)
          for (final profile in performers)
            if (preset('performer')
                    .split(',')
                    .map((n) => n.trim())
                    .contains(profile.name.trim()) &&
                performers
                        .where((p) => p.name.trim() == profile.name.trim())
                        .length ==
                    1)
              profile.id,
      };
      return row;
    }

    final serviceRows = <Map<String, TextEditingController>>[];
    if (closingAppointment) {
      for (final item in bookingLineItems(appointment)) {
        if (item['type'] == 'Товар') continue;
        final row = workRow(name: item['name']!, price: item['price']!);
        row['executor']!.text = preset('performer');
        serviceRows.add(row);
        if (item['name']!.isNotEmpty) bookedRows[row] = item['name']!;
      }
      if (serviceRows.isEmpty) {
        final row = workRow();
        row['executor']!.text = preset('performer');
        serviceRows.add(row);
      }
    } else {
      serviceRows.add(workRow(name: preset('service'), price: preset('cost')));
    }
    final executor = TextEditingController();
    final revenue = TextEditingController(text: preset('cost'));
    final expenses = TextEditingController(text: '0');
    final manualWorkerPay = TextEditingController();
    final manualBusiness = TextEditingController();
    final manualDima = TextEditingController();
    final manualArtem = TextEditingController();
    final source = TextEditingController(text: preset('source'));
    final note = TextEditingController(text: preset('note'));
    String status = 'Выполнен';
    final controllers = [
      date,
      client,
      phone,
      car,
      executor,
      revenue,
      expenses,
      manualWorkerPay,
      manualBusiness,
      manualDima,
      manualArtem,
      source,
      note,
    ];

    final workPhotos = <String>[];
    var pickingPhotos = false;
    final submitKey = GlobalKey();
    var saving = false;
    String? saveError;
    Future<void>? routeTransition;
    final catalog = _servicePickerEntries();
    final expandedRows = <Map<String, TextEditingController>>{};
    final photosSection = GlobalKey();
    var showDetails = note.text.isNotEmpty;
    Client? selectedClient;
    var clientQuery = '';
    var phoneSearch = false;

    List<String> contactValues(String primary, List<String> values) => {
      primary.trim(),
      ...values.map((value) => value.trim()),
    }.where((value) => value.isNotEmpty).toList();
    String money(double value) =>
        !value.isFinite || value == value.roundToDouble()
        ? formatRubles(value)
        : '${formatDealNumber(value).replaceFirst('.', ',')} ₽';

    final added = await showDialog<bool>(
      barrierDismissible: !closingAppointment,
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (dialogContext) {
        routeTransition ??= ModalRoute.of(dialogContext)?.completed;
        return StatefulBuilder(
          builder: (dialogContext, setDialog) {
            final theme = Theme.of(dialogContext);
            final colors = theme.colorScheme;
            final income = serviceRows.fold<double>(
              0,
              (sum, row) => sum + _num(row['price']!.text),
            );
            // Расходы теперь вводятся в каждой строке услуги и суммируются
            // автоматически для общей сделки.
            final rowExpenses = serviceRows.fold<double>(
              0,
              (sum, row) => sum + _num(row['expense']?.text ?? '0'),
            );
            expenses.text = rowExpenses.toStringAsFixed(0);
            if (income > 0) revenue.text = income.toStringAsFixed(0);
            final hasManualDima = manualDima.text.trim().isNotEmpty;
            final hasManualArtem = manualArtem.text.trim().isNotEmpty;
            Widget field(
              String label,
              TextEditingController controller, {
              bool number = false,
              int minLines = 1,
              bool autofocus = false,
              TextInputType? keyboard,
              Widget? suffix,
              ValueChanged<String>? onChanged,
            }) => TextField(
              controller: controller,
              autofocus: autofocus,
              minLines: minLines,
              maxLines: minLines > 1 ? 3 : 1,
              textInputAction: minLines > 1
                  ? TextInputAction.newline
                  : TextInputAction.next,
              keyboardType: number
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : keyboard,
              onChanged: onChanged ?? (_) => setDialog(() {}),
              decoration: InputDecoration(labelText: label, suffixIcon: suffix),
            );

            Widget fieldRow(List<Widget> children, {required bool wide}) => wide
                ? Row(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final child in children) Expanded(child: child),
                    ],
                  )
                : Column(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  );
            Widget performerPicker(Map<String, TextEditingController> row) {
              final assigned = row['executor']!;
              if (performers.isEmpty) {
                return const Text(
                  'Нет активных профилей. Добавьте сотрудника в настройках.',
                );
              }
              final selected = selectedPerformers[row] ??= <String>{};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    'Исполнители',
                    style: Theme.of(dialogContext).textTheme.labelLarge,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final profile in performers)
                        FilterChip(
                          label: Text(performerLabel(profile)),
                          selected: selected.contains(profile.id),
                          onSelected: (checked) => setDialog(() {
                            profileRateRows.remove(row);
                            if (checked) {
                              selected.add(profile.id);
                            } else {
                              selected.remove(profile.id);
                            }
                            assigned.text = performers
                                .where((p) => selected.contains(p.id))
                                .map((p) => p.name.trim())
                                .join(', ');
                          }),
                        ),
                    ],
                  ),
                ],
              );
            }

            Future<void> pickPhotos() async {
              setDialog(() => pickingPhotos = true);
              try {
                final photos = await _selectContentPhotos(
                  10 - workPhotos.length,
                );
                if (dialogContext.mounted) {
                  setDialog(() => workPhotos.addAll(photos));
                }
              } on ContentPublishException catch (error) {
                if (dialogContext.mounted) {
                  setDialog(() => saveError = error.message);
                }
              } catch (_) {
                if (dialogContext.mounted) {
                  setDialog(
                    () => saveError = 'Не удалось добавить фото работы.',
                  );
                }
              } finally {
                if (dialogContext.mounted) {
                  setDialog(() => pickingPhotos = false);
                }
              }
            }

            final needsWorkPhotos =
                status == 'Выполнен' &&
                serviceRows.any((row) => !productRows.contains(row));
            Future<void> submit() async {
              if (saving || pickingPhotos) return;
              final chosenDate = _parseRuDate(date.text);
              final enteredDate = date.text.trim().split('.');
              if (chosenDate == null ||
                  chosenDate.year < 1900 ||
                  chosenDate.year > 2300 ||
                  enteredDate.length != 3 ||
                  int.tryParse(enteredDate[0]) != chosenDate.day ||
                  int.tryParse(enteredDate[1]) != chosenDate.month ||
                  int.tryParse(enteredDate[2]) != chosenDate.year) {
                setDialog(
                  () => saveError = 'Укажите дату в формате ДД.ММ.ГГГГ',
                );
                return;
              }
              if (_isDateLocked(_formatCrmDate(chosenDate))) {
                setDialog(
                  () => saveError = 'Нельзя добавить сделку в закрытый период',
                );
                return;
              }
              final total = income <= 0 ? 1 : income;
              final invalidService = serviceRows.any((item) {
                final name = item['name']!.text;
                return !productRows.contains(item) &&
                    bookedRows[item] != name &&
                    _serviceByName(name)?.archived != false;
              });
              final missingPerformers = serviceRows.any(
                (item) =>
                    !productRows.contains(item) &&
                    (selectedPerformers[item]?.isEmpty ?? true),
              );
              final invalidPrice = serviceRows.any((item) {
                final price = _num(item['price']!.text);
                return !price.isFinite ||
                    price < 0 ||
                    (price == 0 && !productRows.contains(item));
              });
              final validation = !income.isFinite || income <= 0
                  ? 'Укажите стоимость хотя бы одной позиции'
                  : invalidService
                  ? 'Выберите услугу для каждой работы'
                  : missingPerformers
                  ? 'Укажите исполнителей для каждой работы'
                  : invalidPrice
                  ? 'Укажите цену каждой работы и проверьте цены товаров'
                  : needsWorkPhotos && workPhotos.isEmpty
                  ? 'Добавьте хотя бы одно фото выполненной работы'
                  : null;
              if (validation != null) {
                setDialog(() => saveError = validation);
                if (needsWorkPhotos &&
                    workPhotos.isEmpty &&
                    !invalidService &&
                    !missingPerformers &&
                    !invalidPrice &&
                    income > 0) {
                  final photoContext = photosSection.currentContext;
                  if (photoContext != null) {
                    unawaited(
                      Scrollable.ensureVisible(
                        photoContext,
                        duration: const Duration(milliseconds: 180),
                        alignment: .85,
                      ),
                    );
                  }
                }
                return;
              }
              for (final item in serviceRows) {
                final warning = dealPayoutWarning(
                  revenue: _num(item['price']!.text),
                  expenses: _num(item['expense']!.text),
                  worker: _num(item['workerPay']!.text),
                  business: _num(item['businessPay']!.text),
                  owners:
                      _num(item['dimaPay']!.text) +
                      _num(item['artemPay']!.text),
                );
                if (warning != null) {
                  final proceed = await _confirmDealPayoutWarning(
                    dialogContext,
                    warning,
                  );
                  if (proceed != true || !dialogContext.mounted) return;
                  break;
                }
              }
              setDialog(() {
                saving = true;
                saveError = null;
              });
              final newRows = <List<String>>[];
              final batchId = DateTime.now().microsecondsSinceEpoch;
              for (final (index, item) in serviceRows.indexed) {
                final itemName = item['name']!.text.trim();
                final itemIncome = _num(item['price']!.text);
                if (itemName.isEmpty ||
                    (itemIncome <= 0 && !productRows.contains(item))) {
                  continue;
                }
                final itemExpense = _num(item['expense']!.text);
                final itemNet = itemIncome - itemExpense;
                final itemWorker = _num(item['workerPay']!.text);
                final itemBusiness = _num(item['businessPay']!.text);
                final itemOwners = (itemNet - itemWorker - itemBusiness)
                    .clamp(0, double.infinity)
                    .toDouble();
                final itemDima = item['dimaPay']!.text.trim().isNotEmpty
                    ? _num(item['dimaPay']!.text)
                    : (hasManualDima
                          ? _num(manualDima.text) * (itemIncome / total)
                          : itemOwners / 2);
                final itemArtem = item['artemPay']!.text.trim().isNotEmpty
                    ? _num(item['artemPay']!.text)
                    : (hasManualArtem
                          ? _num(manualArtem.text) * (itemIncome / total)
                          : itemOwners / 2);
                final itemExecutor = item['executor']!.text.trim().isEmpty
                    ? executor.text.trim()
                    : item['executor']!.text.trim();
                final isManual = [
                  'workerPay',
                  'businessPay',
                  'dimaPay',
                  'artemPay',
                ].any((key) => item[key]!.text.trim().isNotEmpty);
                newRows.add([
                  _formatCrmDate(chosenDate),
                  car.text.trim(),
                  phone.text.trim(),
                  itemName,
                  itemExecutor,
                  formatDealNumber(itemIncome),
                  formatDealNumber(itemExpense),
                  formatDealNumber(itemNet),
                  '0',
                  formatDealNumber(itemWorker),
                  '0',
                  formatDealNumber(itemBusiness),
                  formatDealNumber(itemOwners),
                  formatDealNumber(itemDima),
                  formatDealNumber(itemArtem),
                  formatDealNumber(0),
                  status,
                  client.text.trim(),
                  source.text.trim(),
                  note.text.trim(),
                  isManual ? 'Да' : 'Нет',
                  appointmentDealPrefix == null
                      ? 'deal-$batchId-$index'
                      : '$appointmentDealPrefix$index',
                ]);
                writePerformerShares(
                  newRows.last,
                  splitPerformerShares(
                    [
                      for (final profile in performers)
                        if (selectedPerformers[item]?.contains(profile.id) ??
                            false)
                          (id: profile.id, name: profile.name.trim()),
                    ],
                    itemWorker,
                    weights: profileRateRows.contains(item)
                        ? [
                            for (final profile in performers)
                              if (selectedPerformers[item]?.contains(
                                    profile.id,
                                  ) ??
                                  false)
                                profile.payoutPercent ?? 0,
                          ]
                        : null,
                  ),
                );
              }
              final workDraftId = appointmentDealPrefix ?? 'deal-$batchId';
              final hadWorkDraft = contentDrafts.any(
                (draft) => draft.id == workDraftId,
              );
              if (needsWorkPhotos) {
                try {
                  await _createWorkContent(
                    workDraftId,
                    newRows.map((row) => row[3]).join(', '),
                    car.text.trim(),
                    workPhotos,
                  );
                } catch (_) {
                  if (dialogContext.mounted) {
                    setDialog(() {
                      saving = false;
                      saveError =
                          'Не удалось сохранить фото и черновик. Повторите попытку.';
                    });
                  }
                  return;
                }
              }
              manualDealRows.addAll(newRows);
              bool persisted;
              try {
                persisted = await prefs.setString(
                  'manual_deal_rows',
                  jsonEncode(manualDealRows),
                );
              } catch (_) {
                persisted = false;
              }
              if (!persisted) {
                if (needsWorkPhotos && !hadWorkDraft) {
                  await _removeNewWorkDraft(workDraftId);
                }
                manualDealRows.removeWhere(newRows.contains);
                if (mounted) setState(_rebuildDealRows);
                if (dialogContext.mounted) {
                  setDialog(() {
                    saving = false;
                    saveError =
                        'Не удалось сохранить сделку. Повторите попытку.';
                  });
                }
                return;
              }
              if (mounted) setState(_rebuildDealRows);
              _audit(
                'Создана',
                'Сделка',
                '${client.text.trim()}: ${serviceRows.length} усл.',
              );
              if (dialogContext.mounted) {
                onAppointmentCompleted?.call(
                  serviceRows
                      .expand((row) => row['executor']!.text.split(','))
                      .map((name) => name.trim())
                      .where((name) => name.isNotEmpty)
                      .toSet()
                      .join(', '),
                );
                animateSavedButton(submitKey);
                Navigator.pop(dialogContext, true);
              }
            }

            Widget clientSection(bool wide) {
              final query = phoneSearch
                  ? normalizePhone(clientQuery).replaceAll('+', '')
                  : clientQuery.toLowerCase();
              final matches =
                  !_canView('clients') || query.length < (phoneSearch ? 3 : 2)
                  ? const <Client>[]
                  : clients
                        .where(
                          (item) => phoneSearch
                              ? [item.phone, ...item.phones].any(
                                  (value) =>
                                      normalizePhone(value).contains(query),
                                )
                              : item.name.toLowerCase().contains(query),
                        )
                        .take(4);
              final cars = selectedClient == null
                  ? const <String>[]
                  : contactValues(selectedClient!.car, selectedClient!.cars);
              return _CrmFormSection(
                title: 'Клиент и автомобиль',
                icon: Icons.directions_car_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    fieldRow([
                      field(
                        'Клиент',
                        client,
                        autofocus:
                            wide && client.text.isEmpty && !closingAppointment,
                        onChanged: (value) => setDialog(() {
                          clientQuery = value.trim();
                          phoneSearch = false;
                          selectedClient = null;
                        }),
                      ),
                      field(
                        'Телефон',
                        phone,
                        keyboard: TextInputType.phone,
                        onChanged: (value) => setDialog(() {
                          clientQuery = value.trim();
                          phoneSearch = true;
                          selectedClient = null;
                        }),
                      ),
                      field(
                        'Автомобиль',
                        car,
                        onChanged: (_) => setDialog(() => clientQuery = ''),
                      ),
                    ], wide: wide),
                    if (matches.isNotEmpty)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            for (final match in matches)
                              ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.person_outline,
                                  size: 18,
                                ),
                                title: Text(
                                  match.name.isEmpty ? match.phone : match.name,
                                ),
                                subtitle: Text(
                                  [match.phone, match.car]
                                      .where((value) => value.isNotEmpty)
                                      .join(' · '),
                                ),
                                trailing: const Icon(
                                  Icons.north_west_rounded,
                                  size: 16,
                                ),
                                onTap: () => setDialog(() {
                                  selectedClient = match;
                                  client.text = match.name;
                                  final phones = contactValues(
                                    match.phone,
                                    match.phones,
                                  );
                                  phone.text = phones.firstWhere(
                                    (value) =>
                                        phoneSearch &&
                                        normalizePhone(value).contains(query),
                                    orElse: () => phones.firstOrNull ?? '',
                                  );
                                  car.text =
                                      contactValues(
                                        match.car,
                                        match.cars,
                                      ).firstOrNull ??
                                      '';
                                  if (source.text.isEmpty) {
                                    source.text = match.source;
                                  }
                                  clientQuery = '';
                                }),
                              ),
                          ],
                        ),
                      ),
                    if (cars.length > 1)
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final vehicle in cars)
                            ChoiceChip(
                              label: Text(vehicle),
                              selected: car.text == vehicle,
                              onSelected: (_) =>
                                  setDialog(() => car.text = vehicle),
                            ),
                        ],
                      ),
                    if (!closingAppointment)
                      fieldRow([
                        field(
                          'Дата',
                          date,
                          keyboard: TextInputType.datetime,
                          suffix: IconButton(
                            tooltip: 'Выбрать дату сделки',
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                            ),
                            onPressed: () async {
                              final entered = _parseRuDate(date.text);
                              final picked = await showDatePicker(
                                context: dialogContext,
                                initialDate:
                                    entered == null ||
                                        entered.year < 1900 ||
                                        entered.year > 2300
                                    ? today
                                    : entered,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2300, 12, 31),
                              );
                              if (picked != null && dialogContext.mounted) {
                                setDialog(
                                  () => date.text = _formatCrmDate(picked),
                                );
                              }
                            },
                          ),
                        ),
                        GlassSelectField<String>(
                          label: 'Статус сделки',
                          value: status,
                          options: [
                            for (final option in _DashboardState.clientStatuses)
                              GlassPopupOption(option, option),
                          ],
                          onChanged: (value) => setDialog(() => status = value),
                        ),
                      ], wide: wide),
                  ],
                ),
              );
            }

            Widget workItem(Map<String, TextEditingController> row, bool wide) {
              final isProduct = productRows.contains(row);
              final name = row['name']!;
              final entry = catalog
                  .where((item) => item.name == name.text)
                  .firstOrNull;
              final label = name.text.isEmpty ? 'Выбрать услугу' : name.text;
              final expanded = expandedRows.contains(row);
              Future<void> chooseService() async {
                final selected = await showDialog<BookingCatalogEntry>(
                  context: dialogContext,
                  builder: (_) => BookingCatalogDialog(
                    entries: catalog,
                    initialService: true,
                    selectedName: name.text,
                    servicesOnly: true,
                  ),
                );
                if (selected != null && dialogContext.mounted) {
                  setDialog(() => name.text = selected.name);
                }
              }

              final selector = isProduct
                  ? InputDecorator(
                      decoration: const InputDecoration(labelText: 'Товар'),
                      child: Text(label),
                    )
                  : OutlinedButton(
                      onPressed: chooseService,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Row(
                        spacing: 8,
                        children: [
                          Icon(
                            entry == null
                                ? Icons.search_rounded
                                : Icons.handyman_outlined,
                            size: 18,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (entry != null)
                                  Text(
                                    entry.group,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    );
              final price = field('Цена, ₽', row['price']!, number: true);
              final expense = field('Расход, ₽', row['expense']!, number: true);
              final remove = serviceRows.length > 1
                  ? IconButton(
                      tooltip: 'Убрать работу',
                      onPressed: () => setDialog(() {
                        serviceRows.remove(row);
                        expandedRows.remove(row);
                      }),
                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                    )
                  : null;
              return Column(
                key: ObjectKey(row),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Expanded(child: selector),
                        SizedBox(width: 124, child: price),
                        SizedBox(width: 124, child: expense),
                        ?remove,
                      ],
                    )
                  else ...[
                    selector,
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: price),
                        Expanded(child: expense),
                        ?remove,
                      ],
                    ),
                  ],
                  if (!isProduct) performerPicker(row),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setDialog(
                        () => expanded
                            ? expandedRows.remove(row)
                            : expandedRows.add(row),
                      ),
                      icon: Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                      ),
                      label: Text('Выплаты'),
                    ),
                  ),
                  if (expanded) ...[
                    fieldRow([
                      field(
                        'Работнику, ₽',
                        row['workerPay']!,
                        number: true,
                        onChanged: (_) =>
                            setDialog(() => profileRateRows.remove(row)),
                      ),
                      field(
                        'Бизнес-счёт, ₽',
                        row['businessPay']!,
                        number: true,
                      ),
                    ], wide: wide),
                    if (!isProduct &&
                        (selectedPerformers[row]?.isNotEmpty ?? false) &&
                        performers
                            .where(
                              (p) => selectedPerformers[row]!.contains(p.id),
                            )
                            .every((p) => p.payoutPercent != null))
                      TextButton(
                        onPressed: () => setDialog(() {
                          final rate = performers
                              .where(
                                (p) => selectedPerformers[row]!.contains(p.id),
                              )
                              .fold<double>(
                                0,
                                (sum, p) => sum + p.payoutPercent!,
                              );
                          final net =
                              (_num(row['price']!.text) -
                                      _num(row['expense']!.text))
                                  .clamp(0, double.infinity);
                          row['workerPay']!.text = formatDealNumber(
                            net * rate / 100,
                          );
                          profileRateRows.add(row);
                        }),
                        child: const Text('Рассчитать по процентам профилей'),
                      ),
                    fieldRow([
                      field('Дима, ₽', row['dimaPay']!, number: true),
                      field('Артём, ₽', row['artemPay']!, number: true),
                    ], wide: wide),
                  ],
                ],
              );
            }

            Widget footer() => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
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
                    Wrap(
                      spacing: 18,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Итого  ${money(income)}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Расходы  ${money(rowExpenses)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        TextButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(dialogContext),
                          child: const Text('Отмена'),
                        ),
                        FilledButton.icon(
                          key: submitKey,
                          onPressed: saving || pickingPhotos ? null : submit,
                          icon: saving
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 18),
                          label: Text(
                            saving
                                ? 'Сохранение…'
                                : closingAppointment
                                ? 'Завершить запись'
                                : 'Добавить сделку',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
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
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, 18, inset, 14),
                            child: Row(
                              spacing: 12,
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  color: colors.primary,
                                  size: 24,
                                ),
                                Expanded(
                                  child: Text(
                                    closingAppointment
                                        ? 'Закрыть запись'
                                        : 'Новая сделка',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Flexible(
                            child: AbsorbPointer(
                              absorbing: saving,
                              child: SingleChildScrollView(
                                padding: EdgeInsets.fromLTRB(
                                  inset,
                                  16,
                                  inset,
                                  16,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 12,
                                  children: [
                                    DashboardReveal(
                                      distance: 8,
                                      child: clientSection(wide),
                                    ),
                                    DashboardReveal(
                                      delay: .08,
                                      distance: 8,
                                      child: _CrmFormSection(
                                        title: closingAppointment
                                            ? 'Позиции из записи'
                                            : 'Работы и услуги',
                                        icon: Icons.handyman_outlined,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          spacing: 8,
                                          children: [
                                            for (final row in serviceRows) ...[
                                              if (row != serviceRows.first)
                                                const Divider(height: 12),
                                              workItem(row, wide),
                                            ],
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: TextButton.icon(
                                                onPressed: () => setDialog(
                                                  () => serviceRows.add(
                                                    workRow(),
                                                  ),
                                                ),
                                                icon: const Icon(
                                                  Icons.add,
                                                  size: 18,
                                                ),
                                                label: const Text(
                                                  'Добавить работу',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (needsWorkPhotos)
                                      _CrmFormSection(
                                        key: photosSection,
                                        title: 'Фото для закрытия',
                                        icon: Icons.photo_camera_outlined,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          spacing: 8,
                                          children: [
                                            Text(
                                              'Добавьте хотя бы одно фото. Оно попадёт в черновик в разделе «Контент».',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                            WorkPhotos(
                                              photos: workPhotos,
                                              showTitle: false,
                                              onAdd: pickingPhotos
                                                  ? null
                                                  : pickPhotos,
                                              onRemove: (path) => setDialog(
                                                () => workPhotos.remove(path),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (!closingAppointment)
                                      _CrmFormSection(
                                        title: 'Источник и комментарий',
                                        icon: Icons.notes_outlined,
                                        expanded: showDetails,
                                        onToggle: () => setDialog(
                                          () => showDetails = !showDetails,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          spacing: 8,
                                          children: [
                                            field('Источник', source),
                                            field(
                                              'Комментарий',
                                              note,
                                              minLines: 2,
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, 12, inset, 12),
                            child: footer(),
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
    await routeTransition;
    for (final controller in [...controllers, ...workControllers]) {
      controller.dispose();
    }
    return added == true;
  }

  Widget _deals() {
    final headers = dealRows.isNotEmpty ? dealRows.first : <String>[];
    final groups = <String, List<List<String>>>{};
    for (final row in dealRows.skip(1)) {
      if (!_inPeriod(row.isNotEmpty ? row[0] : '')) continue;
      if (dealStatusFilter != null &&
          (row.length <= 16 || row[16] != dealStatusFilter)) {
        continue;
      }
      if (row.any((x) => x.isNotEmpty)) {
        final key = row.isNotEmpty && row[0].isNotEmpty ? row[0] : 'Без даты';
        groups.putIfAbsent(key, () => <List<String>>[]).add(row);
      }
    }
    final sortedEntries = groups.entries.toList()
      ..sort((a, b) {
        DateTime parse(String value) {
          final p = value.split('.');
          return p.length == 3
              ? (DateTime.tryParse('${p[2]}-${p[1]}-${p[0]}') ?? DateTime(2100))
              : DateTime(2100);
        }

        final cmp = parse(a.key).compareTo(parse(b.key));
        return dealsOldestFirst ? cmp : -cmp;
      });
    final scheme = Theme.of(context).colorScheme;
    Widget filter<T>({
      required double width,
      required String label,
      required T? value,
      required List<DropdownMenuItem<T>> items,
      required ValueChanged<T?> onChanged,
    }) => DealsFilter<T>(
      label: label,
      value: value,
      items: items,
      onChanged: onChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (dealsOffline && lastDealsSync != null)
          OfflineStatusBanner(lastSynced: lastDealsSync),
        DashboardReveal(
          distance: 8,
          child: DealsOverview(
            count: groups.values.fold(0, (sum, rows) => sum + rows.length),
            revenue: formatRubles(
              groups.values
                  .expand((rows) => rows)
                  .fold<double>(
                    0,
                    (sum, row) => sum + (row.length > 5 ? _num(row[5]) : 0),
                  ),
            ),
            completed: groups.values
                .expand((rows) => rows)
                .where((row) => row.length > 16 && row[16] == 'Выполнен')
                .length,
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              filter<String>(
                width: 184,
                label: 'Период',
                value: periodFilter,
                items: const [
                  DropdownMenuItem(
                    value: currentMonthPeriod,
                    child: Text(currentMonthPeriod),
                  ),
                  DropdownMenuItem(
                    value: 'Неделя',
                    child: Text('Последняя неделя'),
                  ),
                  DropdownMenuItem(
                    value: 'Месяц',
                    child: Text('Последние 30 дней'),
                  ),
                  DropdownMenuItem(
                    value: 'Диапазон',
                    child: Text('Другой период'),
                  ),
                  DropdownMenuItem(value: 'Все', child: Text('Все данные')),
                ],
                onChanged: (value) {
                  if (value == 'Диапазон') {
                    unawaited(_selectCustomDealPeriod());
                  } else if (value != null) {
                    setState(() {
                      periodFilter = value;
                      dealsPage = 0;
                    });
                  }
                },
              ),
              filter<String>(
                width: 155,
                label: 'Статус',
                value: dealStatusFilter ?? '',

                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Все статусы'),
                  ),
                  for (final status in _DashboardState.clientStatuses)
                    DropdownMenuItem<String>(
                      value: status,
                      child: Text(status),
                    ),
                ],
                onChanged: (value) => setState(() {
                  dealStatusFilter = value == '' ? null : value;
                  dealsPage = 0;
                }),
              ),
              DealsViewSwitch(
                kanban: dealsKanban,
                onChanged: (value) => setState(() => dealsKanban = value),
              ),
              DealsControl(
                selected: true,
                onPressed: _canEdit('deals') ? _addManualDeal : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 20, color: scheme.primary),
                    const SizedBox(width: 7),
                    const Text('Новая сделка'),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Синхронизировать сделки',
                onPressed: loading ? null : _loadDeals,
                icon: loading
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
              ),
              GlassPopupButton<String>(
                tooltip: 'Дополнительные действия',
                options: [
                  GlassPopupOption(
                    'sort',
                    'Сначала старые',
                    icon: Icons.sort_rounded,
                    checked: dealsOldestFirst,
                  ),
                  GlassPopupOption(
                    'wrap',
                    'Перенос текста',
                    icon: Icons.wrap_text_rounded,
                    checked: wrapDealText,
                  ),
                  GlassPopupOption(
                    'columns',
                    'Поля таблицы',
                    icon: Icons.view_column_outlined,
                    enabled: dealRows.isNotEmpty,
                  ),
                  GlassPopupOption(
                    'widths',
                    'Ширина столбцов',
                    icon: Icons.width_normal_rounded,
                    enabled: dealRows.isNotEmpty,
                  ),
                  const GlassPopupOption(
                    'csv',
                    'Экспорт CSV',
                    icon: Icons.download_rounded,
                    dividerBefore: true,
                  ),
                  const GlassPopupOption(
                    'xlsx',
                    'Экспорт Excel',
                    icon: Icons.file_download_outlined,
                  ),
                  GlassPopupOption(
                    'restore',
                    'Восстановить локальные',
                    icon: Icons.restore_rounded,
                    enabled: !loading,
                  ),
                ],
                onSelected: (action) async {
                  switch (action) {
                    case 'sort':
                      setState(() => dealsOldestFirst = !dealsOldestFirst);
                    case 'wrap':
                      setState(() => wrapDealText = !wrapDealText);
                      await _savePrefs();
                    case 'columns':
                      await _chooseColumns();
                    case 'widths':
                      await _columnWidths();
                    case 'csv':
                      await _exportDealsCsv();
                    case 'xlsx':
                      await _exportDealsXlsx();
                    case 'restore':
                      final count = await _restoreManualDealsFromExport();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            count == 0
                                ? 'Резервный CSV с локальными сделками не найден'
                                : 'Восстановлено локальных сделок: $count',
                          ),
                        ),
                      );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (dealImportErrors.isNotEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.warning_amber_outlined),
              title: Text('Ошибки импорта (${dealImportErrors.length})'),
              subtitle: Text('Лист «$dealImportErrorSheet»'),
              trailing: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  animationStyle: dashboardDialogMotion(context),
                  builder: (context) => DashboardAlertDialog(
                    title: Text('Ошибки импорта • «$dealImportErrorSheet»'),
                    content: SizedBox(
                      width: 520,
                      height: 360,
                      child: SelectionArea(
                        child: ListView.builder(
                          itemCount: dealImportErrors.length,
                          itemBuilder: (_, index) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(dealImportErrors[index]),
                          ),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Закрыть'),
                      ),
                    ],
                  ),
                ),
                child: const Text('Все ошибки'),
              ),
            ),
          ),
        if (dealsKanban)
          DashboardReveal(distance: 10, child: _dealsKanban())
        else if (sortedEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 18),
            child: Column(
              children: [
                Icon(
                  Icons.assignment_outlined,
                  color: scheme.primary,
                  size: 30,
                ),
                const SizedBox(height: 12),
                Text(
                  dealsOffline
                      ? 'Нет доступных сделок'
                      : 'Нет сделок по выбранным фильтрам',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _mainTextColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (dealsOffline)
                  const Text(
                    'Проверьте источник и повторите синхронизацию.',
                    textAlign: TextAlign.center,
                  ),
                if (periodFilter != 'Все' || dealStatusFilter != null)
                  TextButton(
                    onPressed: () => setState(() {
                      periodFilter = 'Все';
                      dealStatusFilter = null;
                      dealsPage = 0;
                    }),
                    child: const Text('Сбросить фильтры'),
                  ),
              ],
            ),
          )
        else
          DashboardReveal(
            distance: 10,
            child: DealsGroupedTable(
              headers: headers,
              entries: sortedEntries,
              page: dealsPage,
              pageSize: _DashboardState.dealGroupsPageSize,
              visibleColumns: visibleDealCols,
              columnWidths: dealColWidths,
              defaultColumnWidth: dealColWidth,
              wrapText: wrapDealText,
              canEdit: _canEdit('deals'),
              weekdayForDate: _weekday,
              onPageChanged: (page) => setState(() => dealsPage = page),
              onOpenDeal: _editDealRow,
            ),
          ),
      ],
    );
  }

  Widget _dealsKanban() => DealsKanbanBoard(
    showToolbar: false,
    rows: dealRows
        .skip(1)
        .where(
          (row) =>
              _inPeriod(row.isNotEmpty ? row[0] : '') &&
              (dealStatusFilter == null ||
                  (row.length > 16 && row[16] == dealStatusFilter)),
        ),
    canEdit: _canEdit('deals'),
    onShowTable: () => setState(() => dealsKanban = false),
    onAddDeal: () => unawaited(_addManualDeal()),
    onOpenDeal: _editDealRow,
    onOpenFrom: (row, origin) => _editDealRow(row, origin: origin),
    onStage: (row, status, origin) =>
        _editDealRow(row, origin: origin, proposedStatus: status),
  );

  Future<void> _editDealRow(
    List<String> row, {
    Rect? origin,
    String? proposedStatus,
  }) async {
    if (row.isNotEmpty && _isDateLocked(row.first)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Сделка относится к закрытому периоду и недоступна для изменения',
            ),
          ),
        );
      }
      return;
    }
    if (row.length < _DashboardState.dealHeaders.length) {
      row.addAll(
        List.filled(_DashboardState.dealHeaders.length - row.length, ''),
      );
    }
    String displayValue(int index) {
      final value = row[index].trim();
      if (value.isEmpty || index < 5 || index > 15) return value;
      return formatDealNumber(_num(value));
    }

    final fields = List.generate(
      _DashboardState.dealHeaders.length,
      (i) => TextEditingController(text: displayValue(i)),
    );
    if (proposedStatus != null) fields[16].text = proposedStatus;
    final oldShares = readPerformerShares(row);
    final performerOptions = <String, String>{
      for (final profile in userProfiles)
        if (profile.active || oldShares.any((share) => share.id == profile.id))
          profile.id: profile.name.trim(),
      for (final share in oldShares)
        if (!userProfiles.any((p) => p.id == share.id)) share.id: share.name,
    };
    final selectedIds = <String>{};
    if (oldShares.isNotEmpty) {
      selectedIds.addAll(oldShares.map((share) => share.id));
    } else {
      for (final name
          in fields[4].text
              .split(',')
              .map((n) => n.trim())
              .where((n) => n.isNotEmpty)) {
        final matches = performerOptions.entries.where((e) => e.value == name);
        final id = matches.length == 1 ? matches.first.key : 'legacy:$name';
        performerOptions[id] = name;
        selectedIds.add(id);
      }
    }
    final originalSelectedIds = Set<String>.from(selectedIds);
    String optionLabel(String id) {
      final name = performerOptions[id] ?? id;
      return performerOptions.values
                  .where((n) => n.toLowerCase() == name.toLowerCase())
                  .length >
              1
          ? '$name · $id'
          : name;
    }

    final workPhotos = <String>[];
    String? saveError;
    var busy = false;
    final dealId = row[21].isNotEmpty
        ? row[21]
        : 'deal-${DateTime.now().microsecondsSinceEpoch}';
    final draftId = dealId.startsWith('calendar-deal-') && dealId.contains('/')
        ? '${dealId.split('/').first}/'
        : dealId;
    final hadDraft = contentDrafts.any((draft) => draft.id == draftId);
    bool needsPhotos() =>
        row[16] != 'Выполнен' &&
        fields[16].text == 'Выполнен' &&
        !contentDrafts.any((draft) => draft.id == draftId);
    final saved = await showDealWindow<bool>(
      context: context,
      origin: origin,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => PopScope(
          canPop: !busy,
          child: DashboardAlertDialog(
            width: 680,
            title: Text(
              proposedStatus == null
                  ? 'Редактировать сделку'
                  : 'Перенести в «$proposedStatus»',
            ),
            content: SizedBox(
              width: 620,
              height: 520,
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < _DashboardState.dealHeaders.length; i++)
                      if (!_DashboardState._hiddenDealColumns.contains(i))
                        SizedBox(
                          width: 285,
                          child: i == 21
                              ? TextField(
                                  controller: fields[i],
                                  enabled: false,
                                  decoration: InputDecoration(
                                    labelText: _DashboardState.dealHeaders[i],
                                  ),
                                )
                              : i == 4
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_DashboardState.dealHeaders[i]),
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        for (final id in performerOptions.keys)
                                          FilterChip(
                                            label: Text(optionLabel(id)),
                                            selected: selectedIds.contains(id),
                                            onSelected: (selected) => refresh(
                                              () {
                                                if (selected) {
                                                  selectedIds.add(id);
                                                } else {
                                                  selectedIds.remove(id);
                                                }
                                                fields[4].text = selectedIds
                                                    .map(
                                                      (key) =>
                                                          performerOptions[key]!,
                                                    )
                                                    .join(', ');
                                              },
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                )
                              : i == 16
                              ? GlassSelectField<String>(
                                  label: _DashboardState.dealHeaders[i],
                                  value: fields[i].text,
                                  options: [
                                    for (final status
                                        in _DashboardState.clientStatuses)
                                      GlassPopupOption(status, status),
                                  ],
                                  onChanged: (value) =>
                                      refresh(() => fields[i].text = value),
                                )
                              : i == 3
                              ? GlassSelectField<String>(
                                  label: '${_DashboardState.dealHeaders[i]} *',
                                  value: _serviceByName(fields[i].text)?.name,
                                  hint: 'Выберите услугу',
                                  helper:
                                      fields[i].text.isNotEmpty &&
                                          _serviceByName(fields[i].text) == null
                                      ? 'Историческая услуга отсутствует в справочнике: выберите актуальную'
                                      : null,
                                  options: [
                                    for (final service in _activeServiceCatalog)
                                      GlassPopupOption(
                                        service.name,
                                        service.name,
                                        icon: Icons.handyman_outlined,
                                      ),
                                  ],
                                  onChanged: (value) =>
                                      refresh(() => fields[i].text = value),
                                )
                              : TextField(
                                  controller: fields[i],
                                  decoration: InputDecoration(
                                    labelText: _DashboardState.dealHeaders[i],
                                  ),
                                ),
                        ),
                    if (needsPhotos())
                      WorkPhotos(
                        photos: workPhotos,
                        onRemove: busy
                            ? null
                            : (path) => refresh(() => workPhotos.remove(path)),
                        onAdd: busy
                            ? null
                            : () async {
                                refresh(() => busy = true);
                                try {
                                  final selected = await _selectContentPhotos(
                                    10 - workPhotos.length,
                                  );
                                  if (ctx.mounted) {
                                    refresh(() => workPhotos.addAll(selected));
                                  }
                                } on ContentPublishException catch (error) {
                                  if (ctx.mounted) {
                                    refresh(() => saveError = error.message);
                                  }
                                } catch (_) {
                                  if (ctx.mounted) {
                                    refresh(
                                      () => saveError =
                                          'Не удалось добавить фото работы.',
                                    );
                                  }
                                } finally {
                                  if (ctx.mounted) refresh(() => busy = false);
                                }
                              },
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              if (saveError case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              ElevatedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final warning = dealPayoutWarning(
                          revenue: _num(fields[5].text),
                          expenses: _num(fields[6].text),
                          worker: _num(fields[9].text),
                          business: _num(fields[11].text),
                          owners:
                              _num(fields[13].text) +
                              _num(fields[14].text) +
                              _num(fields[15].text),
                        );
                        if (warning != null &&
                            await _confirmDealPayoutWarning(ctx, warning) !=
                                true)
                          return;
                        if (!ctx.mounted) return;
                        if (_isDateLocked(fields[0].text.trim())) {
                          refresh(
                            () => saveError =
                                'Нельзя перенести сделку в закрытый период.',
                          );
                          return;
                        }
                        if (needsPhotos() && workPhotos.isEmpty) {
                          refresh(
                            () => saveError =
                                'Добавьте хотя бы одно фото выполненной работы',
                          );
                          return;
                        }
                        if (needsPhotos()) {
                          refresh(() => busy = true);
                          try {
                            await _createWorkContent(
                              draftId,
                              fields[3].text.trim(),
                              fields[1].text.trim(),
                              workPhotos,
                            );
                          } catch (_) {
                            if (ctx.mounted) {
                              refresh(() {
                                busy = false;
                                saveError = 'Не удалось сохранить черновик.';
                              });
                            }
                            return;
                          }
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) {
      final entered = fields.map((f) => f.text.trim()).toList();
      final updated = recalculateDealRow(entered);
      if (updated.length < _DashboardState.dealHeaders.length) {
        updated.addAll(
          List.filled(_DashboardState.dealHeaders.length - updated.length, ''),
        );
      }
      if (selectedIds.length != originalSelectedIds.length ||
          !selectedIds.containsAll(originalSelectedIds) ||
          (oldShares.isNotEmpty && _num(updated[9]) != _num(row[9]))) {
        writePerformerShares(
          updated,
          splitPerformerShares([
            for (final id in selectedIds)
              (id: id, name: performerOptions[id] ?? id),
          ], _num(updated[9])),
        );
      } else if (oldShares.isNotEmpty) {
        writePerformerShares(updated, oldShares);
      }
      if (updated[21].isEmpty) {
        updated[21] = dealId;
      }
      final index = manualDealRows.indexWhere(
        (candidate) => candidate.length > 21 && candidate[21] == dealId,
      );
      final calculationChanged = dealCalculationChanged(row, updated);
      final oldStatus = row.length > 16 ? row[16] : '';
      final previousManualRows = List<List<String>>.from(manualDealRows);
      if (index >= 0 && jsonEncode(manualDealRows[index]) != jsonEncode(row)) {
        if (!hadDraft) await _removeNewWorkDraft(draftId);
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Сделка изменилась на сервере. Откройте её заново.',
              ),
            ),
          );
        for (final f in fields) {
          f.dispose();
        }
        return;
      }
      if (index >= 0) {
        manualDealRows[index] = updated;
      } else {
        final archiveIndex = syncedDealRows.indexWhere(
          (candidate) => candidate.length > 21 && candidate[21] == dealId,
        );
        if (archiveIndex < 0 ||
            jsonEncode(syncedDealRows[archiveIndex]) != jsonEncode(row)) {
          if (!hadDraft) await _removeNewWorkDraft(draftId);
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Сделка изменилась. Откройте её заново.'),
              ),
            );
          for (final f in fields) {
            f.dispose();
          }
          return;
        }
        // Keep the immutable archive and store the correction under the same ID.
        manualDealRows.add(updated);
      }
      _rebuildDealRows();
      try {
        await _saveManualDeals();
      } catch (_) {
        manualDealRows
          ..clear()
          ..addAll(previousManualRows);
        _rebuildDealRows();
        if (!hadDraft) await _removeNewWorkDraft(draftId);
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить сделку.')),
          );
        }
        for (final field in fields) {
          field.dispose();
        }
        return;
      }
      if (mounted)
        showSavedFeedback(
          context,
          updated[16] == 'Выполнен' ? 'Сделка закрыта' : 'Сделка сохранена',
        );
      if (oldStatus != updated[16]) {
        _audit(
          'Статус изменён',
          'Сделка',
          '${updated[17]}: $oldStatus → ${updated[16]}',
        );
      } else if (calculationChanged) {
        _audit(
          'Перерасчёт',
          'Сделка',
          '${updated[17]}: выручка ${_money(_num(updated[5]))}, прибыль владельцев ${_money(_num(updated[12]))}',
        );
      } else {
        _audit('Изменена', 'Сделка', updated[17]);
      }
      if (mounted) setState(() {});
    }
    for (final f in fields) {
      f.dispose();
    }
  }

  Future<void> _exportDealsCsv() async {
    final visible = filterDeals(
      dealRows.skip(1),
      matchesPeriod: _inPeriod,
      status: dealStatusFilter,
    );
    final csv = dealsToCsv([
      ..._DashboardState.dealHeaders,
      'Доли исполнителей JSON',
    ], visible);
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/crm-deals-${DateTime.now().millisecondsSinceEpoch}.csv',
    );
    await file.writeAsString(csv, flush: true);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Экспортировано: ${file.path}')));
    }
  }

  Future<void> _exportDealsXlsx() async {
    final visible = filterDeals(
      dealRows.skip(1),
      matchesPeriod: _inPeriod,
      status: dealStatusFilter,
    );
    final bytes = buildXlsx(
      sheetName: 'Сделки',
      rows: [
        _DashboardState.dealHeaders,
        ...visible.map(
          (r) => List.generate(
            _DashboardState.dealHeaders.length,
            (i) => i < r.length ? r[i] : '',
          ),
        ),
      ],
    );
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/crm-deals-${DateTime.now().millisecondsSinceEpoch}.xlsx',
    );
    await file.writeAsBytes(bytes, flush: true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Файл Excel сохранён: ${file.path}')),
      );
    }
  }

  Future<void> _columnWidths() async {
    final vals = Map<int, double>.from(dealColWidths);
    await showDialog(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (c) => DashboardAlertDialog(
        width: 500,
        title: const Text('Ширина столбцов'),
        content: SizedBox(
          width: 460,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (var i = 0; i < dealRows.first.length; i++)
                if (visibleDealCols.contains(i))
                  Row(
                    children: [
                      SizedBox(width: 150, child: Text(dealRows.first[i])),
                      Expanded(
                        child: Slider(
                          value: vals[i] ?? dealColWidth,
                          min: 80,
                          max: 280,
                          divisions: 20,
                          onChanged: (v) {
                            vals[i] = v;
                            (c as Element).markNeedsBuild();
                          },
                        ),
                      ),
                    ],
                  ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              setState(() => dealColWidths = vals);
              await prefs.setString(
                "widths",
                jsonEncode(vals.map((k, v) => MapEntry(k.toString(), v))),
              );
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseColumns() async {
    final chosen = Set<int>.from(visibleDealCols);
    await showDialog(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (c) => DashboardAlertDialog(
        title: const Text('Поля сделок'),
        content: SizedBox(
          width: 420,
          child: StatefulBuilder(
            builder: (c, setD) => ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < dealRows.first.length; i++)
                  if (!_DashboardState._hiddenDealColumns.contains(i))
                    CheckboxListTile(
                      value: chosen.contains(i),
                      title: Text(dealRows.first[i]),
                      onChanged: (v) => setD(
                        () => v == true ? chosen.add(i) : chosen.remove(i),
                      ),
                    ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() => visibleDealCols = chosen);
              unawaited(_savePrefs());
              Navigator.pop(c);
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
  }
}
