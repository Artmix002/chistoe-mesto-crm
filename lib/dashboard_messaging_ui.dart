// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardMessagingUi on _DashboardState {
  Widget _messages() {
    final sections = <Widget>[
      _unifiedMessagesBlock(),
      const SizedBox(height: 18),
      if (messengerConnected['instagram'] == true) ...[
        KeyedSubtree(
          key: _messagePanelKeys['instagram'],
          child: _instagramInbox(),
        ),
        const SizedBox(height: 18),
      ],
      if (messengerConnected['telegram'] == true) ...[
        KeyedSubtree(
          key: _messagePanelKeys['telegram'],
          child: _telegramInbox(),
        ),
        const SizedBox(height: 18),
      ],
      _avitoCard(),
      const SizedBox(height: 12),
      if (avitoConnected) ...[
        KeyedSubtree(key: _messagePanelKeys['avito'], child: _avitoWorkspace()),
        const SizedBox(height: 18),
      ],
      if (messengerConnected['vk'] == true) ...[
        KeyedSubtree(key: _messagePanelKeys['vk'], child: _vkInbox()),
        const SizedBox(height: 18),
      ],
      if (messengerConnected['vk'] == true) ...[
        Text(
          'Чат сотрудников ВКонтакте',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: _mainTextColor,
          ),
        ),
        const SizedBox(height: 8),
        _vkNotificationChatPanel(),
        const SizedBox(height: 18),
      ],
      _callsBlock(),
    ];
    return MessagesPage(
      sections: sections,
      connectionCards: [
        _messengerCard(
          'telegram',
          'Telegram',
          Icons.send_outlined,
          'Сообщения через бота Telegram',
        ),
        _messengerCard(
          'vk',
          'ВКонтакте',
          Icons.alternate_email,
          'Сообщения сообщества ВК',
        ),
        _messengerCard(
          'instagram',
          'Instagram',
          Icons.camera_alt_outlined,
          'Direct профессионального аккаунта',
        ),
      ],
      pendingCount: pendingMessages.length,
      mainTextColor: _mainTextColor,
      mutedTextColor: _mutedTextColor,
      canRetry: _canEdit('messages'),
      onRetry: () => unawaited(_retryPendingMessages()),
      onDiagnostics: () => unawaited(_showIntegrationDiagnostics()),
      onRefresh: _refreshMessageSources,
    );
  }

  void _openInboxDialog(String channel, FutureOr<void> Function() open) {
    final panel = _messagePanelKeys[channel]?.currentContext;
    if (panel != null) {
      unawaited(
        Scrollable.ensureVisible(
          panel,
          alignment: .12,
          duration: MediaQuery.disableAnimationsOf(panel)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    unawaited(Future.sync(open));
  }

  Widget _unifiedMessagesBlock() {
    final query = messagesSearch.trim().toLowerCase();
    final dialogs = <UnifiedDialog>[
      ...instagramConversations
          .where(
            (c) => _instagramConversationTitle(c).toLowerCase().contains(query),
          )
          .map(
            (c) => UnifiedDialog(
              platform: 'Instagram',
              id: c['id']?.toString() ?? _instagramConversationTitle(c),
              name: _instagramConversationTitle(c),
              preview: 'Direct Instagram',
              unread: false,
              onTap: () => _openInboxDialog(
                'instagram',
                () => _openInstagramConversation(c),
              ),
              onLongPress: _canEdit('messages')
                  ? () => _editMessageMeta('Instagram:${c['id']}')
                  : null,
              assignee: messageAssignees['Instagram:${c['id']}'],
              tags: messageTags['Instagram:${c['id']}'] ?? const [],
            ),
          ),
      ...telegramChats
          .where((c) => _telegramTitle(c).toLowerCase().contains(query))
          .map(
            (c) => UnifiedDialog(
              platform: 'Telegram',
              id: c['id']?.toString() ?? _telegramTitle(c),
              name: _telegramTitle(c),
              preview: _telegramPreview(c),
              unread: false,
              onTap: () =>
                  _openInboxDialog('telegram', () => _openTelegramChat(c)),
              onLongPress: _canEdit('messages')
                  ? () => _editMessageMeta('Telegram:${c['id']}')
                  : null,
              assignee: messageAssignees['Telegram:${c['id']}'],
              tags: messageTags['Telegram:${c['id']}'] ?? const [],
            ),
          ),
      ...avitoChats
          .where((c) => _avitoChatTitle(c).toLowerCase().contains(query))
          .map(
            (c) => UnifiedDialog(
              platform: 'Avito',
              id: c['id']?.toString() ?? _avitoChatTitle(c),
              name: _avitoChatTitle(c),
              preview: _avitoText(
                c['last_message'] is Map
                    ? Map<String, dynamic>.from(c['last_message'])
                    : const {},
              ),
              unread: !readMessageDialogs.contains('Avito:${c['id']}'),
              onTap: () => _openInboxDialog('avito', () => _openAvitoChat(c)),
              onLongPress: _canEdit('messages')
                  ? () => _editMessageMeta('Avito:${c['id']}')
                  : null,
              assignee: messageAssignees['Avito:${c['id']}'],
              tags: messageTags['Avito:${c['id']}'] ?? const [],
            ),
          ),
      ...vkConversations
          .where((c) => _vkConversationTitle(c).toLowerCase().contains(query))
          .map((c) {
            final id =
                c['conversation']?['peer']?['id']?.toString() ??
                _vkConversationTitle(c);
            return UnifiedDialog(
              platform: 'ВКонтакте',
              id: id,
              name: _vkConversationTitle(c),
              preview: _vkText(
                c['last_message'] is Map
                    ? Map<String, dynamic>.from(c['last_message'])
                    : const {},
              ),
              unread: !readMessageDialogs.contains('VK:$id'),
              onTap: () => _openInboxDialog('vk', () => _openVkConversation(c)),
              onLongPress: _canEdit('messages')
                  ? () => _editMessageMeta('VK:$id')
                  : null,
              assignee: messageAssignees['VK:$id'],
              tags: messageTags['VK:$id'] ?? const [],
            );
          }),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Диалоги', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(
                width: 290,
                child: TextField(
                  controller: messagesSearchController,
                  onChanged: (value) {
                    messagesSearchDebounce?.cancel();
                    messagesSearchDebounce = Timer(
                      AppConstants.searchDebounce,
                      () {
                        if (mounted) setState(() => messagesSearch = value);
                      },
                    );
                  },
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Поиск диалогов',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: dialogs.isEmpty
                ? 124
                : (dialogs.length * 64.0).clamp(128.0, 360.0),
            child: UnifiedInboxList(
              dialogs: dialogs,
              mainTextColor: _mainTextColor,
              mutedTextColor: _mutedTextColor,
              cardBorderColor: _cardBorderColor,
              searchActive: query.isNotEmpty,
              onClearSearch: () => setState(() {
                messagesSearchDebounce?.cancel();
                messagesSearchController.clear();
                messagesSearch = '';
              }),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editMessageMeta(String id) async {
    if (!_canEdit('messages')) return;
    final assignee = TextEditingController(text: messageAssignees[id] ?? '');
    final tags = TextEditingController(
      text: (messageTags[id] ?? []).join(', '),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => DashboardAlertDialog(
        title: const Text('Карточка диалога'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: assignee,
              decoration: const InputDecoration(labelText: 'Ответственный'),
            ),
            TextField(
              controller: tags,
              decoration: const InputDecoration(
                labelText: 'Теги через запятую',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok == true) {
      messageAssignees[id] = assignee.text.trim();
      messageTags[id] = tags.text
          .split(',')
          .map((x) => x.trim())
          .where((x) => x.isNotEmpty)
          .toList();
      await _saveMessageMeta();
      if (mounted) setState(() {});
    }
    assignee.dispose();
    tags.dispose();
  }

  Future<void> _showIntegrationDiagnostics() async {
    final labels = {
      'telegram': 'Telegram',
      'vk': 'ВКонтакте',
      'instagram': 'Instagram',
    };
    await showDialog<void>(
      context: context,
      builder: (_) => IntegrationDiagnosticsDialog(
        canConfigure: canManageIntegrations,
        diagnostics: [
          for (final channel in ['telegram', 'vk', 'instagram'])
            IntegrationDiagnostic(
              name: labels[channel] ?? channel,
              connected: messengerConnected[channel] == true,
              status: messengerStatus[channel] ?? 'Статус неизвестен',
              accountConfigured:
                  prefs
                      .getString('messenger_${channel}_account')
                      ?.trim()
                      .isNotEmpty ==
                  true,
              configureTooltip: 'Проверить снова',
              configureIcon: Icons.refresh,
              onConfigure: () => unawaited(_setupMessenger(channel)),
            ),
          IntegrationDiagnostic(
            name: 'Avito',
            connected: avitoConnected,
            status: avitoStatus,
            accountConfigured: avitoAccounts.isNotEmpty,
            configureTooltip: 'Настроить Avito',
            configureIcon: Icons.settings_outlined,
            onConfigure: () => unawaited(_setupAvito()),
          ),
        ],
      ),
    );
  }

  Widget _callsBlock() => AvitoCallsPanel(
    calls: avitoCalls,
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    formatDate: _avitoDate,
  );

  Widget _vkNotificationChatPanel() {
    final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
    return VkNotificationChatPanel(
      peerId: peerId,
      surfaceColor: _surfaceColor,
      borderColor: _cardBorderColor,
      mainTextColor: _mainTextColor,
      mutedTextColor: _mutedTextColor,
      canEdit: _canEdit('messages'),
      onSendSummary: _sendVkAppointmentsSummary,
      onSendTest: () => _sendVkText(
        peerId: peerId,
        text:
            '✅ Проверка связи: CRM «Чистое место» может отправлять уведомления в этот чат.',
      ),
    );
  }

  Widget _avitoCard() => AvitoConnectionCard(
    accounts: avitoAccounts,
    activeAccountKey: activeAvitoAccountKey,
    connected: avitoConnected,
    loading: avitoLoading,
    status: avitoStatus,
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    onRefresh: () => unawaited(_syncAvito()),
    canConfigure: canManageIntegrations,
    onConfigure: () => unawaited(_setupAvito()),
    onSelectAccount: (key) => unawaited(_selectAvitoAccount(key)),
  );

  String _avitoChatTitle(Map<String, dynamic> chat) {
    final users = chat['users'];
    if (users is List) {
      final names = users
          .whereType<Map>()
          .map((u) => u['name']?.toString())
          .whereType<String>()
          .where((v) => v.isNotEmpty)
          .toList();
      if (names.isNotEmpty) return names.join(', ');
    }
    return 'Диалог Avito';
  }

  String _avitoText(Map<String, dynamic> message) {
    final content = message['content'];
    if (content is Map) {
      final text = content['text']?.toString();
      if (text != null && text.isNotEmpty) return text;
      if (content['voice'] != null) return 'Голосовое сообщение';
      if (content['image'] != null) return 'Изображение';
    }
    return message['type'] == 'system' ? 'Системное сообщение' : 'Сообщение';
  }

  String _avitoDate(dynamic value) {
    if (value == null) return '';
    if (value is num) {
      final d = DateTime.fromMillisecondsSinceEpoch(
        value.toInt() * 1000,
      ).toLocal();
      return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    final d = DateTime.tryParse(value.toString())?.toLocal();
    return d == null
        ? value.toString()
        : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _avitoWorkspace() => Container(
    constraints: const BoxConstraints(maxWidth: 980),
    height: 540,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: _surfaceColor,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _cardBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final tabs = [
              _avitoTab('Чаты', Icons.forum_outlined),
              _avitoTab('Звонки', Icons.call_outlined),
            ];
            if (constraints.maxWidth < 620) {
              return Wrap(spacing: 8, runSpacing: 8, children: tabs);
            }
            return Row(
              children: [
                tabs.first,
                const SizedBox(width: 8),
                tabs.last,
                const Spacer(),
                Text(
                  'Данные Avito за последние 30 дней',
                  style: TextStyle(color: _mutedTextColor, fontSize: 12),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Expanded(
          child: avitoSection == 'Чаты' ? _avitoChatsView() : _avitoCallsView(),
        ),
      ],
    ),
  );

  Widget _avitoTab(String title, IconData icon) {
    final active = avitoSection == title;
    return InkWell(
      onTap: () => setState(() => avitoSection = title),
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF28C28) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active ? const Color(0xFFF28C28) : _cardBorderColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? Colors.white : _mutedTextColor,
            ),
            const SizedBox(width: 7),
            Text(
              title,
              style: TextStyle(
                color: active ? Colors.white : _mainTextColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avitoChatsView() => LayoutBuilder(
    builder: (context, constraints) {
      final chatList = avitoChats.isEmpty
          ? Center(
              child: Text(
                'Чатов пока нет',
                style: TextStyle(color: _mutedTextColor),
              ),
            )
          : ListView.separated(
              itemCount: avitoChats.length,
              separatorBuilder: (_, _) =>
                  Divider(color: _cardBorderColor, height: 1),
              itemBuilder: (_, i) {
                final chat = avitoChats[i];
                final selectedChat =
                    selectedAvitoChat?['id']?.toString() ==
                    chat['id']?.toString();
                final last = chat['last_message'] is Map
                    ? Map<String, dynamic>.from(chat['last_message'])
                    : <String, dynamic>{};
                return InkWell(
                  onTap: () => _openAvitoChat(chat),
                  child: Container(
                    color: selectedChat
                        ? const Color(
                            0xFFF28C28,
                          ).withValues(alpha: widget.darkMode ? .18 : .10)
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _avitoChatTitle(chat),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _mainTextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _avitoText(last),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _mutedTextColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
      if (constraints.maxWidth < 680) {
        return Column(
          children: [
            SizedBox(height: 120, child: chatList),
            Divider(height: 20, color: _cardBorderColor),
            Expanded(child: _avitoChatView()),
          ],
        );
      }
      return Row(
        children: [
          SizedBox(width: 310, child: chatList),
          VerticalDivider(color: _cardBorderColor, width: 26),
          Expanded(child: _avitoChatView()),
        ],
      );
    },
  );

  Widget _avitoChatView() {
    if (selectedAvitoChat == null) {
      return Center(
        child: Text(
          'Выберите диалог слева',
          style: TextStyle(color: _mutedTextColor),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _avitoChatTitle(selectedAvitoChat!),
          style: TextStyle(
            color: _mainTextColor,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: avitoChatMessages.length,
            itemBuilder: (_, i) {
              final message = avitoChatMessages[i];
              final outgoing = message['direction'] == 'out';
              return Align(
                alignment: outgoing
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 400),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: outgoing
                        ? const Color(0xFFF28C28)
                        : (widget.darkMode
                              ? const Color(0xFF30343B)
                              : const Color(0xFFF0F2F5)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _avitoText(message),
                        style: TextStyle(
                          color: outgoing ? Colors.white : _mainTextColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _avitoDate(message['created']),
                        style: TextStyle(
                          color: outgoing ? Colors.white70 : _mutedTextColor,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            DashboardGlassMenu<String>(
              tooltip: 'Быстрый ответ',
              icon: const Icon(Icons.flash_on_outlined),
              onSelected: (value) => avitoReplyController.text = value,
              itemBuilder: (_) => quickReplyTemplates
                  .map(
                    (t) => PopupMenuItem(
                      value: t,
                      child: SizedBox(
                        width: 320,
                        child: Text(
                          t,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            Expanded(
              child: TextField(
                controller: avitoReplyController,
                maxLength: 1000,
                onSubmitted: (_) => _sendAvitoMessage(),
                decoration: const InputDecoration(
                  hintText: 'Напишите ответ клиенту Avito…',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _canEdit('messages') ? _sendAvitoMessage : null,
              color: const Color(0xFFF28C28),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }

  Widget _avitoAudioPlayer() {
    if (playingAvitoCallId == null || playingAvitoAudioPath == null) {
      return const SizedBox.shrink();
    }
    final maximum = avitoAudioDuration.inMilliseconds.toDouble();
    final current = avitoAudioPosition.inMilliseconds
        .clamp(0, avitoAudioDuration.inMilliseconds)
        .toDouble();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF242931),
        border: Border.all(color: const Color(0xFFF28C28)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: avitoAudioPlaying ? 'Пауза' : 'Продолжить',
            color: const Color(0xFFF28C28),
            onPressed: () async {
              if (avitoAudioPlaying) {
                await avitoAudioPlayer.pause();
              } else {
                await avitoAudioPlayer.play();
              }
            },
            icon: Icon(
              avitoAudioPlaying ? Icons.pause_circle : Icons.play_circle,
            ),
          ),
          Expanded(
            child: Slider(
              value: maximum == 0 ? 0 : current,
              max: maximum == 0 ? 1 : maximum,
              activeColor: const Color(0xFFF28C28),
              onChanged: maximum == 0
                  ? null
                  : (value) => avitoAudioPlayer.seek(
                      Duration(milliseconds: value.round()),
                    ),
            ),
          ),
          Text(
            '${_avitoAudioTime(avitoAudioPosition)} / ${_avitoAudioTime(avitoAudioDuration)}',
            style: TextStyle(
              color: _mainTextColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.cloud_done_outlined,
            color: Color(0xFFF28C28),
            size: 18,
          ),
        ],
      ),
    );
  }

  Widget _avitoCallsView() => avitoCalls.isEmpty
      ? Center(
          child: Text(
            'Звонков Avito за выбранный период нет',
            style: TextStyle(color: _mutedTextColor),
          ),
        )
      : Column(
          children: [
            _avitoAudioPlayer(),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Кэш: $avitoCachedAudioCount • ${formatAvitoCacheSize(avitoCachedAudioBytes)}',
                    style: TextStyle(color: _mutedTextColor, fontSize: 12),
                  ),
                  TextButton.icon(
                    onPressed: avitoCacheLoading ? null : _cacheAllAvitoCalls,
                    icon: avitoCacheLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_for_offline_outlined),
                    label: Text(
                      avitoCacheLoading
                          ? 'Сохраняю записи…'
                          : 'Скачать все записи',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _clearAvitoAudioCache,
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('Очистить кэш'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: avitoCalls.length,
                separatorBuilder: (_, _) =>
                    Divider(color: _cardBorderColor, height: 1),
                itemBuilder: (_, i) {
                  final call = avitoCalls[i];
                  final seconds =
                      int.tryParse(
                        (call['duration'] ??
                                call['talkDuration'] ??
                                call['durationSeconds'] ??
                                call['duration_seconds'] ??
                                '')
                            .toString(),
                      ) ??
                      0;
                  final duration =
                      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
                  final id = _avitoCallId(call);
                  final loading =
                      id != null && loadingAvitoCallIds.contains(id);
                  final transcribing =
                      id != null && transcribingAvitoCallIds.contains(id);
                  final analyzing =
                      id != null && analyzingAvitoCallIds.contains(id);
                  final transcription = id == null
                      ? null
                      : avitoTranscriptions[id];
                  final analysis = id == null ? null : avitoCallAnalyses[id];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.call, color: Color(0xFFF28C28)),
                    title: Text(
                      call['buyerPhone']?.toString() ?? 'Клиент Avito',
                      style: TextStyle(
                        color: _mainTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${_avitoDate(call['callTime'] ?? call['createTime'] ?? call['startTime'])} • $duration${call['itemId'] != null ? ' • Объявление ${call['itemId']}' : ''}',
                      style: TextStyle(color: _mutedTextColor),
                    ),
                    trailing: Wrap(
                      spacing: 6,
                      children: [
                        Tooltip(
                          message: 'Открыть запись в аудиоплеере',
                          child: OutlinedButton.icon(
                            onPressed: loading
                                ? null
                                : () => _playAvitoCall(call),
                            icon: loading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.play_circle_outline,
                                    size: 18,
                                  ),
                            label: Text(loading ? 'Открываю…' : 'Прослушать'),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: transcribing
                              ? null
                              : () => _transcribeAvitoCall(call),
                          icon: transcribing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  transcription == null
                                      ? Icons.subtitles_outlined
                                      : Icons.article_outlined,
                                  size: 18,
                                ),
                          label: Text(
                            transcribing
                                ? 'Расшифровка…'
                                : transcription == null
                                ? 'В текст'
                                : 'Текст',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed:
                              id == null || transcription == null || analyzing
                              ? null
                              : () => _analyzeAvitoCall(call),
                          icon: analyzing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  analysis == null
                                      ? Icons.analytics_outlined
                                      : Icons.insights_outlined,
                                  size: 18,
                                ),
                          label: Text(analyzing ? 'Анализ…' : 'Анализ'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
  Widget _messengerCard(
    String key,
    String title,
    IconData icon,
    String description,
  ) => MessengerConnectionCard(
    title: title,
    icon: icon,
    description: description,
    status: messengerStatus[key] ?? '',
    connected: messengerConnected[key] ?? false,
    canConfigure: canManageIntegrations,
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    onConfigure: () => _setupMessenger(key),
  );
}
