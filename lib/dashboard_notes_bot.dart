// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardNotesBot on _DashboardState {
  void _openGlobalSearch() {
    final results = <CrmSearchResult>[
      if (_canEdit('calendar'))
        CrmSearchResult(
          'Новая запись',
          'Действие',
          'создать календарь',
          () => unawaited(_editCalendarEvent(null, DateUtils.dateOnly(now))),
        ),
      if (_canEdit('deals'))
        CrmSearchResult(
          'Новая сделка',
          'Действие',
          'создать продажа',
          _addManualDeal,
        ),
      for (var i = 0; i < pages.length; i++)
        if (_canView(_pagePermissionArea(i)) && !hiddenSidebarPages.contains(i))
          CrmSearchResult(
            i == 0 ? 'Дашборд' : pages[i].title,
            'Раздел',
            'открыть',
            () => _selectPage(i),
          ),
      if (_canView('clients'))
        for (final client in clients)
          CrmSearchResult(
            client.name,
            'Клиент · ${client.phone}',
            '${client.phones.join(' ')} ${client.cars.join(' ')}',
            () => unawaited(_showClientCard(client, (_) {})),
          ),
      if (_canView('deals'))
        for (final row in dealRows.skip(1))
          if (row.length > 17)
            CrmSearchResult(
              '${row[3]} · ${row[1]}',
              'Сделка · ${row[0]} · ${row[17]}',
              row.join(' '),
              () {
                if (_canEdit('deals')) {
                  unawaited(_editDealRow(row));
                } else {
                  unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => DashboardAlertDialog(
                        title: const Text('Сделка'),
                        content: Text(
                          '${row[0]} · ${row[1]} · ${row[3]} · ${row[17]}',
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
                }
              },
            ),
    ];
    unawaited(
      showDialog<void>(
        context: context,
        animationStyle: dashboardDialogMotion(context),
        builder: (_) => CrmSearchDialog(results: results),
      ),
    );
  }

  String _templateDurationText(String service) {
    final hours = serviceDurations[service.trim()];
    return hours == null ? '1' : hours.toStringAsFixed(2);
  }

  bool _dashboardDealMatches(Deal deal) {
    final from = _dashboardFrom;
    final to = _dashboardTo;
    return from == null ||
        to == null ||
        isDateWithinPeriod(deal.date, from: from, to: to);
  }

  Future<void> _openDashboardMetric(
    OverviewSeries metric,
    double total,
    List<Deal> deals,
  ) async {
    final from = _dashboardFrom;
    final to = _dashboardTo;
    final rows =
        deals.where((deal) => metric.value(deal).abs() >= .005).toList()..sort((
          a,
          b,
        ) {
          DateTime date(String value) =>
              DateTime.tryParse(value) ?? _parseRuDate(value) ?? DateTime(1970);
          return date(b.date).compareTo(date(a.date));
        });
    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (context) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final accent = metric.color(colors);
        return DashboardDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(metric.icon, color: accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        metric.label,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: accent.withValues(alpha: .24)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        from == null || to == null
                            ? 'За всё время'
                            : '${_formatCrmDate(from)} — ${_formatCrmDate(to)}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatRubles(total),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text('По сделкам', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('За выбранный период данных нет'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final deal = rows[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          title: Text(
                            deal.service.isNotEmpty
                                ? deal.service
                                : deal.clientName,
                          ),
                          subtitle: Text(
                            [
                              deal.date,
                              if (deal.clientName.isNotEmpty) deal.clientName,
                            ].join(' · '),
                          ),
                          trailing: Text(
                            formatRubles(metric.value(deal)),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDashboardPayroll(double total) async {
    final from = _dashboardFrom;
    final to = _dashboardTo;
    final workers = <String, double>{};
    final standardPayouts = <Deal>[];
    double dmitry = 0;
    double artem = 0;
    double ownerProfit = 0;

    for (var index = 0; index < typedDeals.length; index++) {
      final deal = typedDeals[index];
      if (!_dashboardDealMatches(deal)) continue;
      final row = dealRows[index + 1];
      dmitry += row.length > 13 ? parseLocalizedNumber(row[13]) : 0;
      artem += row.length > 14 ? parseLocalizedNumber(row[14]) : 0;
      ownerProfit += deal.ownerProfit;
      standardPayouts.add(deal);
    }

    for (final entry in summarizeDealPerformance(
      standardPayouts,
    ).byPerformer.entries) {
      final name = entry.key.toLowerCase() == 'егор' ? 'Егор' : entry.key;
      workers.update(
        name,
        (amount) => amount + entry.value.workerPayout,
        ifAbsent: () => entry.value.workerPayout,
      );
    }
    workers.removeWhere((_, amount) => amount.abs() < .005);
    final assigned = workers.values.fold<double>(0, (a, b) => a + b);
    final unassigned = total - assigned;
    final workerRows = workers.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (unassigned.abs() >= .005) {
      workerRows.add(MapEntry('Исполнитель не указан', unassigned));
    }
    final ownerRows = [
      if (artem.abs() >= .005) MapEntry('Артём', artem),
      if (dmitry.abs() >= .005) MapEntry('Дмитрий', dmitry),
      if ((ownerProfit - artem - dmitry).abs() >= .005)
        MapEntry('Прибыль без распределения', ownerProfit - artem - dmitry),
    ];

    Widget line(String name, double value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        spacing: 12,
        children: [
          Expanded(child: Text(name)),
          Text(
            formatRubles(value),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontFeatures: [ui.FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );

    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (context) => DashboardAlertDialog(
        title: const Text('Зарплаты и доли владельцев'),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                from == null || to == null
                    ? 'За всё время'
                    : '${_formatCrmDate(from)} — ${_formatCrmDate(to)}',
              ),
              const SizedBox(height: 12),
              line('Зарплаты по сделкам', total),
              if (workerRows.isEmpty)
                const Text('За период зарплат по сделкам нет'),
              for (final entry in workerRows) line(entry.key, entry.value),
              if (ownerRows.isNotEmpty) ...[
                const Divider(height: 24),
                Text(
                  'Доли владельцев',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final entry in ownerRows) line(entry.key, entry.value),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  List<String> get _dashboardPeriods {
    final periods = <String>{'Все время', currentMonthPeriod};
    for (final deal in typedDeals) {
      final date = DateTime.tryParse(deal.date) ?? _parseRuDate(deal.date);
      if (date != null) {
        periods.add('${date.year}-${date.month.toString().padLeft(2, '0')}');
      }
    }
    final sorted =
        periods
            .where((value) => RegExp(r'^\d{4}-\d{2}$').hasMatch(value))
            .toList()
          ..sort((a, b) => b.compareTo(a));
    return ['Все время', currentMonthPeriod, 'Диапазон', ...sorted];
  }

  Future<void> _selectDashboardRange() async {
    final now = DateTime.now();
    final initial = dashboardCustomFrom != null && dashboardCustomTo != null
        ? DateTimeRange(start: dashboardCustomFrom!, end: dashboardCustomTo!)
        : DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: DateTime(now.year, now.month + 1, 0),
          );
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: initial,
    );
    if (selected == null || !mounted) return;
    setState(() {
      dashboardPeriod = 'Диапазон';
      dashboardCustomFrom = selected.start;
      dashboardCustomTo = selected.end;
    });
  }

  double get _dashboardRevenue => typedDeals
      .where(_dashboardDealMatches)
      .fold(0, (total, deal) => total + deal.revenue);

  double _revenueForRange(DateTime from, DateTime to) => typedDeals
      .where((deal) {
        final date = DateTime.tryParse(deal.date) ?? _parseRuDate(deal.date);
        if (date == null) return false;
        return !date.isBefore(DateTime(from.year, from.month, from.day)) &&
            !date.isAfter(DateTime(to.year, to.month, to.day, 23, 59, 59));
      })
      .fold(0, (total, deal) => total + deal.revenue);

  DashboardRevenuePlan? get _activeDashboardPlan {
    final selectionFrom = _dashboardFrom;
    final selectionTo = _dashboardTo;
    if (selectionFrom == null || selectionTo == null) return null;
    final start = DateUtils.dateOnly(selectionFrom);
    final end = DateUtils.dateOnly(selectionTo);
    return revenuePlans
        .where(
          (plan) =>
              !DateUtils.dateOnly(plan.to).isBefore(start) &&
              !DateUtils.dateOnly(plan.from).isAfter(end),
        )
        .lastOrNull;
  }

  Future<void> _editDashboardNote([StickyNote? note]) async {
    if (!_canEdit('dashboard')) return;
    if (note == null && dashboardNotes.length >= 8) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Можно создать не больше 8 заметок')),
        );
      }
      return;
    }
    final controller = TextEditingController(text: note?.text ?? '');
    final saved = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => DashboardAlertDialog(
          title: Row(
            spacing: 10,
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  note == null ? 'Новая заметка' : 'Изменить заметку',
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: TextField(
              controller: controller,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              onChanged: (_) => refresh(() {}),
              decoration: const InputDecoration(
                hintText: 'Напишите заметку…',
                alignLabelWithHint: true,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: controller.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    final text = controller.text.trim();
    controller.dispose();
    if (saved != true || text.isEmpty) return;
    if (note == null) {
      dashboardNotes.add(
        StickyNote(
          id: stableWorkspaceId('note'),
          text: text,
          createdAt: DateTime.now().toIso8601String(),
        ),
      );
    } else {
      note.text = text;
      note.updatedAt = DateTime.now().toIso8601String();
    }
    await _saveWorkspaceData(
      entity: 'Заметки',
      details: note == null ? 'Создана заметка' : 'Изменена заметка',
    );
    if (mounted) setState(() {});
  }

  Future<void> _deleteDashboardNote(StickyNote note) async {
    if (!_canEdit('dashboard')) return;
    dashboardNotes.removeWhere((item) => item.id == note.id);
    await _saveWorkspaceData(entity: 'Заметки', details: 'Удалена заметка');
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Заметка удалена'),
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () async {
              if (dashboardNotes.any((item) => item.id == note.id)) return;
              dashboardNotes.add(note);
              await _saveWorkspaceData(
                entity: 'Заметки',
                details: 'Восстановлена заметка',
              );
              if (mounted) setState(() {});
            },
          ),
        ),
      );
    }
  }

  Future<void> _editRevenuePlan() async {
    if (!_canEdit('finance')) return;
    final existing = _activeDashboardPlan;
    final title = TextEditingController(
      text: existing?.title ?? 'План выручки',
    );
    final target = TextEditingController(
      text: existing?.target.toStringAsFixed(0) ?? '500000',
    );
    DateTime from =
        existing?.from ??
        _dashboardFrom ??
        DateTime(DateTime.now().year, DateTime.now().month, 1);
    DateTime to =
        existing?.to ??
        _dashboardTo ??
        DateTime(DateTime.now().year, DateTime.now().month + 1, 0);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => DashboardAlertDialog(
          title: const Text('План выручки'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(
                    labelText: 'Название плана',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: target,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Цель, ₽'),
                ),
                const SizedBox(height: 12),
                ListTile(
                  title: const Text('Период'),
                  subtitle: Text(
                    '${_formatCrmDate(from)} — ${_formatCrmDate(to)}',
                  ),
                  trailing: const Icon(Icons.date_range),
                  onTap: () async {
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      initialDateRange: DateTimeRange(start: from, end: to),
                    );
                    if (range != null) {
                      refresh(() {
                        from = range.start;
                        to = range.end;
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    final amount = _num(target.text);
    final label = title.text.trim();
    title.dispose();
    target.dispose();
    if (saved != true || amount <= 0 || label.isEmpty) return;
    final next = DashboardRevenuePlan(
      id: existing?.id ?? stableWorkspaceId('revenue-plan'),
      title: label,
      target: amount,
      from: from,
      to: to,
      createdAt: existing?.createdAt ?? DateTime.now().toIso8601String(),
    );
    if (existing == null) {
      revenuePlans.add(next);
    } else {
      revenuePlans[revenuePlans.indexOf(existing)] = next;
    }
    await _saveWorkspaceData(
      entity: 'План выручки',
      details: existing == null
          ? 'Создан план выручки'
          : 'Изменён план выручки',
    );
    if (mounted) setState(() {});
  }

  BotConversation? get _selectedBotConversation =>
      botConversations.cast<BotConversation?>().firstWhere(
        (item) => item?.id == selectedBotConversationId,
        orElse: () => null,
      );

  void _createBotConversation() {
    final conversation = BotConversation(
      id: stableWorkspaceId('bot-conversation'),
      title: 'Новый тестовый диалог',
      createdAt: DateTime.now().toIso8601String(),
    );
    botConversations.add(conversation);
    selectedBotConversationId = conversation.id;
    unawaited(_saveBotConversations());
    if (mounted) setState(() {});
  }

  Future<void> _renameBotConversation(BotConversation conversation) async {
    final controller = TextEditingController(text: conversation.title);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('Название тестового диалога'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (saved == true && controller.text.trim().isNotEmpty) {
      conversation.title = controller.text.trim();
      await _saveBotConversations();
      if (mounted) setState(() {});
    }
    controller.dispose();
  }

  Future<void> _deleteBotConversation(BotConversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('Удалить тестовый диалог?'),
        content: Text(
          'Диалог «${conversation.title}» будет удалён только из тестовой CRM.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    botConversations.removeWhere((item) => item.id == conversation.id);
    if (selectedBotConversationId == conversation.id) {
      selectedBotConversationId = botConversations.isEmpty
          ? null
          : botConversations.last.id;
    }
    await _saveBotConversations();
    if (mounted) setState(() {});
  }

  Future<void> _clearBotConversation(BotConversation conversation) async {
    conversation.messages.clear();
    await _saveBotConversations();
    if (mounted) setState(() {});
  }

  AiProvider get _aiProvider => aiSettings.enabled && aiApiKey.isNotEmpty
      ? OpenAiCompatibleProvider(apiKey: aiApiKey, client: _apiClient)
      : const KnowledgeBaseMockProvider();

  Future<void> _sendBotTestMessage(
    String text, {
    bool addUserMessage = true,
  }) async {
    final conversation = _selectedBotConversation;
    if (conversation == null || botRequestInProgress) return;
    if (addUserMessage) {
      conversation.messages.add(
        BotMessage(
          id: stableWorkspaceId('bot-message'),
          role: 'user',
          text: text,
          createdAt: DateTime.now().toIso8601String(),
        ),
      );
    }
    setState(() => botRequestInProgress = true);
    try {
      final reply = await _aiProvider.reply(
        question: text,
        knowledgeBase: knowledgeBase,
        history: conversation.messages,
        settings: aiSettings,
        cancellation: _lifecycleCancellation,
      );
      if (!mounted) return;
      final needsHuman = reply.needsHuman;
      final message = BotMessage(
        id: stableWorkspaceId('bot-message'),
        role: 'assistant',
        text: needsHuman
            ? 'Я не знаю, как на это ответить по подтверждённой базе знаний. Передаю вопрос сотруднику.'
            : reply.text,
        createdAt: DateTime.now().toIso8601String(),
        needsHuman: needsHuman,
        usedKnowledgeSections: reply.usedKnowledgeSections,
      );
      conversation.messages.add(message);
      if (needsHuman) {
        _pushNotification(
          CrmNotificationLevel.warning,
          'Бот не знает ответа',
          'Тестовый вопрос: $text',
        );
      }
    } catch (error) {
      if (!mounted) return;
      conversation.messages.add(
        BotMessage(
          id: stableWorkspaceId('bot-message'),
          role: 'assistant',
          text:
              'Не удалось получить ответ: ${CrmLogger.redact(error.toString())}',
          createdAt: DateTime.now().toIso8601String(),
          needsHuman: true,
        ),
      );
    } finally {
      if (mounted) setState(() => botRequestInProgress = false);
      await _saveBotConversations();
    }
  }

  Future<void> _retryBotReply(BotMessage message) async {
    final conversation = _selectedBotConversation;
    if (conversation == null || botRequestInProgress) return;
    final index = conversation.messages.indexWhere(
      (item) => item.id == message.id,
    );
    if (index < 1) return;
    BotMessage? question;
    for (var cursor = index - 1; cursor >= 0; cursor--) {
      if (conversation.messages[cursor].role == 'user') {
        question = conversation.messages[cursor];
        break;
      }
    }
    if (question == null) return;
    conversation.messages.removeAt(index);
    await _sendBotTestMessage(question.text, addUserMessage: false);
  }

  void _markBotReplyGood(BotMessage message) {
    _pushNotification(
      CrmNotificationLevel.success,
      'Ответ отмечен',
      'Хороший ответ сохранён в журнале теста.',
    );
  }

  Future<void> _markBotReplyBad(BotMessage message) async {
    final issue = TextEditingController();
    final expected = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('Почему ответ плохой?'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: issue,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Что было неверно?',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: expected,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Как нужно отвечать?',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Создать черновик правила'),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        issue.text.trim().isNotEmpty &&
        expected.text.trim().isNotEmpty) {
      final question =
          _selectedBotConversation?.messages.reversed
              .firstWhere(
                (item) => item.role == 'user',
                orElse: () => BotMessage(
                  id: '',
                  role: 'user',
                  text: 'Вопрос клиента',
                  createdAt: '',
                ),
              )
              .text ??
          'Вопрос клиента';
      final proposal =
          '''\n\n## Правило из обратной связи\n- Вопрос: $question\n- Не отвечать так: ${message.text}\n- Почему неверно: ${issue.text.trim()}\n- Правильный ответ: ${expected.text.trim()}\n''';
      if (!mounted) {
        issue.dispose();
        expected.dispose();
        return;
      }
      final accept = await showDialog<bool>(
        context: context,
        builder: (context) => DashboardAlertDialog(
          title: const Text('Добавить правило в базу знаний?'),
          content: SingleChildScrollView(child: Text(proposal)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Подтвердить'),
            ),
          ],
        ),
      );
      if (accept == true) {
        knowledgeBase += proposal;
        await _saveKnowledgeBase(
          source: 'обратная связь тест-бота',
          comment: issue.text.trim(),
        );
        if (mounted) {
          _pushNotification(
            CrmNotificationLevel.success,
            'Правило добавлено',
            'Черновик подтверждён и добавлен в базу знаний.',
          );
        }
      }
    }
    issue.dispose();
    expected.dispose();
  }

  Future<void> _editKnowledgeBase() async {
    final controller = TextEditingController(text: knowledgeBase);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('База знаний бота'),
        content: SizedBox(
          width: 760,
          height: 560,
          child: TextField(
            controller: controller,
            expands: true,
            maxLines: null,
            minLines: null,
            decoration: const InputDecoration(
              alignLabelWithHint: true,
              labelText: 'Markdown / текст базы знаний',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => unawaited(_showKnowledgeBaseVersions()),
            child: Text('История (${knowledgeVersions.length})'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Сохранить новую версию'),
          ),
        ],
      ),
    );
    if (saved == true && controller.text.trim().isNotEmpty) {
      knowledgeBase = controller.text.trim();
      await _saveKnowledgeBase(source: 'ручная правка');
      if (mounted) setState(() {});
    }
    controller.dispose();
  }

  Future<void> _analyzeAvitoForKnowledge() async {
    if (avitoAccounts.length > 1) {
      final selectedAccount = await showDialog<String>(
        context: context,
        builder: (dialogContext) => DashboardAlertDialog(
          title: const Text('Аккаунт Avito'),
          content: DropdownButtonFormField<String>(
            initialValue:
                activeAvitoAccountKey ?? avitoAccounts.first['key']?.toString(),
            items: avitoAccounts
                .map(
                  (account) => DropdownMenuItem(
                    value: account['key']?.toString(),
                    child: Text(account['name']?.toString() ?? 'Аккаунт Avito'),
                  ),
                )
                .toList(),
            onChanged: (value) => Navigator.pop(dialogContext, value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
          ],
        ),
      );
      if (selectedAccount == null) return;
      if (selectedAccount != activeAvitoAccountKey) {
        await _selectAvitoAccount(selectedAccount);
        if (!mounted) return;
      }
    }
    if (!mounted) return;
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: DateTime(now.year, now.month, 1),
        end: now,
      ),
      helpText: 'Период сообщений Avito для анализа',
    );
    if (range == null || !mounted) return;
    final proposed = <KnowledgeSuggestion>[];
    final questionPattern = RegExp(r'\?');
    final analysisMessages = <Map<String, dynamic>>[...avitoChatMessages];
    // Avito returns messages per chat. Load the currently connected account's
    // chats explicitly by button, rather than silently analyzing one open
    // conversation only. Failures are counted as skipped below.
    var skippedChats = 0;
    if (avitoUserId != null) {
      for (final chat in avitoChats.take(50)) {
        final chatId = chat['id']?.toString();
        if (chatId == null) continue;
        try {
          final response = await _avitoGet(
            Uri.https(
              'api.avito.ru',
              '/messenger/v3/accounts/$avitoUserId/chats/$chatId/messages/',
              {'limit': '100', 'offset': '0'},
            ),
            headers: _avitoHeaders(),
          );
          if (response.statusCode == 200) {
            analysisMessages.addAll(
              _avitoList(jsonDecode(response.body), ['messages']),
            );
          } else {
            skippedChats++;
          }
        } catch (_) {
          skippedChats++;
        }
      }
    }
    final uniqueMessages = <String, Map<String, dynamic>>{};
    for (final message in analysisMessages) {
      final key = message['id']?.toString() ?? jsonEncode(message);
      uniqueMessages[key] = message;
    }
    final messages = uniqueMessages.values.where((message) {
      final created = message['created'] ?? message['created_at'];
      final date = created is num
          ? DateTime.fromMillisecondsSinceEpoch(created.toInt() * 1000)
          : DateTime.tryParse(created?.toString() ?? '');
      return date == null ||
          (!date.isBefore(range.start) &&
              !date.isAfter(range.end.add(const Duration(days: 1))));
    }).toList();
    for (var index = 0; index < messages.length; index++) {
      final message = messages[index];
      if (message['direction'] == 'out') continue;
      final text = _avitoText(message);
      if (!questionPattern.hasMatch(text)) continue;
      final sanitized = text.replaceAll(
        RegExp(r'\+?\d[\d\s()\-]{7,}'),
        '[телефон]',
      );
      if (sanitized.trim().isEmpty) continue;
      String answer = '';
      for (
        var responseIndex = index + 1;
        responseIndex < messages.length;
        responseIndex++
      ) {
        final candidate = messages[responseIndex];
        if (candidate['direction'] != 'out') continue;
        answer = _avitoText(
          candidate,
        ).replaceAll(RegExp(r'\+?\d[\d\s()\-]{7,}'), '[телефон]');
        break;
      }
      proposed.add(
        KnowledgeSuggestion(
          id: stableWorkspaceId('avito-suggestion'),
          question: sanitized,
          answer: answer,
          reason: answer.isEmpty
              ? 'Нет следующего ответа сотрудника — не будет добавлено в базу'
              : 'Пара вопрос–ответ из текущего загруженного чата Avito',
        ),
      );
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: Text(
          'Предпросмотр Avito • ${activeAvitoAccountKey ?? 'текущий аккаунт'}',
        ),
        content: SizedBox(
          width: 600,
          child: proposed.isEmpty
              ? const Text(
                  'В загруженном чате за выбранный период не найдено вопросов. Откройте нужный диалог в «Сообщениях» и повторите анализ.',
                )
              : Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Обработано сообщений: ${messages.length} • вопросов: ${proposed.length} • с ответом: ${proposed.where((item) => item.answer.isNotEmpty).length} • пропущено чатов: $skippedChats',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: proposed
                            .take(20)
                            .map(
                              (item) => ListTile(
                                title: Text(item.question),
                                subtitle: Text(
                                  item.answer.isEmpty
                                      ? item.reason
                                      : 'Ответ сотрудника: ${item.answer}',
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Закрыть'),
          ),
          ElevatedButton(
            onPressed: proposed.any((item) => item.answer.isNotEmpty)
                ? () => Navigator.pop(context, true)
                : null,
            child: const Text('Добавить подтверждённые предложения'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final known = knowledgeBase.toLowerCase();
    final confirmedItems = proposed
        .where((item) => item.answer.isNotEmpty)
        .where(
          (item) =>
              !known.contains(item.question.toLowerCase()) ||
              !known.contains(item.answer.toLowerCase()),
        )
        .toList();
    if (confirmedItems.isEmpty) {
      if (mounted) {
        _pushNotification(
          CrmNotificationLevel.info,
          'Новых знаний нет',
          'Все подтверждённые пары из выбранного чата уже есть в базе знаний.',
        );
      }
      return;
    }
    knowledgeBase +=
        '\n\n## Подтверждённые ответы из Avito\n${confirmedItems.map((item) => '- Вопрос: ${item.question}\n  Ответ: ${item.answer}').join('\n')}\n';
    await _saveKnowledgeBase(
      source: 'анализ Avito',
      comment:
          'Добавлено ${confirmedItems.length} подтверждённых пар вопрос–ответ',
    );
    if (mounted) {
      setState(() {});
      _pushNotification(
        CrmNotificationLevel.success,
        'База знаний обновлена',
        'Добавлено ${confirmedItems.length} подтверждённых ответов из Avito.',
      );
    }
  }
}
