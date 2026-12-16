// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardSocialMessaging on _DashboardState {
  String _telegramTitle(Map<String, dynamic> chat) =>
      chat['title']?.toString().trim().isNotEmpty == true
      ? chat['title'].toString()
      : (chat['username']?.toString().isNotEmpty == true
            ? '@${chat['username']}'
            : 'Telegram • ${chat['id']}');

  String _telegramPreview(Map<String, dynamic> chat) {
    final messages = (chat['messages'] as List? ?? const []);
    if (messages.isEmpty) return 'Сообщение';
    final last = messages.last;
    return last is Map && last['text']?.toString().isNotEmpty == true
        ? last['text'].toString()
        : 'Вложение';
  }

  Future<void> _loadTelegramUpdates({bool silent = false}) async {
    final token = _messengerToken('telegram');
    if (token.isEmpty && _session == null) return;
    if (mounted) setState(() => telegramLoading = true);
    try {
      final offset = prefs.getInt('telegram_update_offset');
      final query = <String, String>{'timeout': '1', 'limit': '100'};
      if (offset != null) query['offset'] = offset.toString();
      final data = token.isEmpty
          ? await _proxyIntegration('message.telegram', {
              'method': 'getUpdates',
              'body': query,
            })
          : jsonDecode(
                  (await _apiClient.get(
                    Uri.https(
                      'api.telegram.org',
                      '/bot$token/getUpdates',
                      query,
                    ),
                  )).body,
                )
                as Map<String, dynamic>;
      if (data['ok'] != true) throw Exception('Telegram не вернул обновления');
      final updates = (data['result'] as List? ?? const []).whereType<Map>();
      for (final raw in updates) {
        final update = Map<String, dynamic>.from(raw);
        final updateId = (update['update_id'] as num?)?.toInt();
        if (updateId != null) {
          await prefs.setInt('telegram_update_offset', updateId + 1);
        }
        final message = update['message'];
        if (message is! Map) continue;
        final chat = message['chat'];
        if (chat is! Map) continue;
        final id = chat['id']?.toString();
        if (id == null) continue;
        final existing = telegramChats.cast<Map<String, dynamic>?>().firstWhere(
          (item) => item?['id']?.toString() == id,
          orElse: () => null,
        );
        final target =
            existing ??
            <String, dynamic>{'id': id, 'messages': <Map<String, dynamic>>[]};
        target['title'] =
            chat['title'] ??
            [
              chat['first_name'],
              chat['last_name'],
            ].whereType<String>().join(' ');
        target['username'] = chat['username'];
        final messages =
            (target['messages'] as List?) ?? <Map<String, dynamic>>[];
        messages.add(Map<String, dynamic>.from(message));
        target['messages'] = messages.take(100).toList();
        if (existing == null) telegramChats.add(target);
      }
      messengerStatus['telegram'] =
          'Обновлено: ${telegramChats.length} диалогов';
      if (mounted && !silent) setState(() {});
    } catch (e) {
      messengerStatus['telegram'] = _integrationErrorText(e);
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => telegramLoading = false);
    }
  }

  void _openTelegramChat(Map<String, dynamic> chat) {
    setState(() => selectedTelegramChat = chat);
  }

  Future<void> _sendTelegramMessage() async {
    if (!_canEdit('messages')) return;
    final text = telegramReplyController.text.trim();
    final chatId = selectedTelegramChat?['id']?.toString();
    if (text.isEmpty || chatId == null) return;
    try {
      final error = await _sendTelegramText(chatId: chatId, text: text);
      if (error != null) throw Exception(error);
      final messages = (selectedTelegramChat?['messages'] as List?) ?? [];
      messages.add({
        'text': text,
        'date': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'out': true,
      });
      selectedTelegramChat?['messages'] = messages;
      telegramReplyController.clear();
      if (mounted) setState(() {});
    } catch (e) {
      await _enqueuePendingMessage({
        'channel': 'telegram',
        'chat': chatId,
        'text': text,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<String?> _sendTelegramText({
    required String chatId,
    required String text,
  }) async {
    final token = _messengerToken('telegram');
    if (token.isEmpty) return 'Не найден токен Telegram.';
    try {
      final response = await _apiClient.post(
        Uri.https('api.telegram.org', '/bot$token/sendMessage'),
        body: {'chat_id': chatId, 'text': text},
      );
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['ok'] != true) {
        return data['description']?.toString() ??
            'Telegram не принял сообщение';
      }
      return null;
    } catch (_) {
      return 'Не удалось отправить сообщение Telegram';
    }
  }

  Widget _telegramInbox() => TelegramInbox(
    chats: telegramChats,
    selectedChat: selectedTelegramChat,
    loading: telegramLoading,
    replyController: telegramReplyController,
    canEdit: _canEdit('messages'),
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    titleOf: _telegramTitle,
    onOpenChat: _openTelegramChat,
    onSend: _sendTelegramMessage,
  );

  String _instagramConversationTitle(Map<String, dynamic> item) {
    final participants = item['participants']?['data'];
    if (participants is List && participants.isNotEmpty) {
      final names = participants
          .whereType<Map>()
          .map((p) => p['username']?.toString() ?? p['name']?.toString() ?? '')
          .where((name) => name.isNotEmpty)
          .toList();
      if (names.isNotEmpty) return names.join(', ');
    }
    return 'Instagram • ${item['id'] ?? 'диалог'}';
  }

  Future<void> _loadInstagramConversations({bool silent = false}) async {
    final token = _messengerToken('instagram');
    final account = prefs.getString('messenger_instagram_account') ?? '';
    if (token.isEmpty || account.isEmpty) return;
    final requestId = ++_instagramRequestId;
    if (mounted) setState(() => instagramLoading = true);
    try {
      final response = await _apiClient.get(
        Uri.https('graph.facebook.com', '/v20.0/$account/conversations', {
          'platform': 'instagram',
          'fields':
              'id,participants,updated_time,messages.limit(1){message,from,created_time}',
          'access_token': token,
        }),
      );
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (requestId != _instagramRequestId) return;
      if (data['error'] != null) {
        final error = data['error'] as Map;
        throw Exception(
          error['message']?.toString() ?? 'Instagram API недоступен',
        );
      }
      instagramConversations = (data['data'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      messengerStatus['instagram'] =
          'Обновлено: ${instagramConversations.length} диалогов';
      if (mounted && !silent) setState(() {});
    } catch (e) {
      messengerStatus['instagram'] = _integrationErrorText(e);
      if (mounted && requestId == _instagramRequestId && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted && requestId == _instagramRequestId) {
        setState(() => instagramLoading = false);
      }
    }
  }

  Future<void> _openInstagramConversation(
    Map<String, dynamic> conversation,
  ) async {
    final id = conversation['id']?.toString();
    final token = _messengerToken('instagram');
    if (id == null || token.isEmpty) return;
    final requestId = ++_instagramRequestId;
    selectedInstagramConversation = conversation;
    instagramMessages = [];
    if (mounted) setState(() => instagramLoading = true);
    try {
      final response = await _apiClient.get(
        Uri.https('graph.facebook.com', '/v20.0/$id/messages', {
          'fields': 'message,from,created_time',
          'access_token': token,
        }),
      );
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (requestId != _instagramRequestId) return;
      if (data['error'] != null) {
        throw Exception(
          (data['error'] as Map)['message']?.toString() ??
              'Не удалось загрузить Instagram Direct',
        );
      }
      instagramMessages = (data['data'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (e) {
      if (mounted && requestId == _instagramRequestId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted && requestId == _instagramRequestId) {
        setState(() => instagramLoading = false);
      }
    }
  }

  Future<void> _sendInstagramMessage() async {
    if (!_canEdit('messages')) return;
    final id = selectedInstagramConversation?['id']?.toString();
    final account = prefs.getString('messenger_instagram_account') ?? '';
    final token = _messengerToken('instagram');
    final text = instagramReplyController.text.trim();
    if (id == null || account.isEmpty || token.isEmpty || text.isEmpty) return;
    try {
      final response = await _apiClient.post(
        Uri.https('graph.facebook.com', '/v20.0/$account/messages', {
          'access_token': token,
        }),
        body: jsonEncode({
          'recipient': {'id': id},
          'message': {'text': text},
        }),
        headers: {'Content-Type': 'application/json'},
      );
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['error'] != null) {
        throw Exception(
          (data['error'] as Map)['message']?.toString() ??
              'Instagram не принял сообщение',
        );
      }
      instagramReplyController.clear();
      await _openInstagramConversation(selectedInstagramConversation!);
    } catch (e) {
      await _enqueuePendingMessage({
        'channel': 'instagram',
        'chat': id,
        'text': text,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Widget _instagramInbox() => InstagramInbox(
    conversations: instagramConversations,
    selectedConversation: selectedInstagramConversation,
    messages: instagramMessages,
    loading: instagramLoading,
    replyController: instagramReplyController,
    canEdit: _canEdit('messages'),
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    titleOf: _instagramConversationTitle,
    onOpenConversation: _openInstagramConversation,
    onSend: _sendInstagramMessage,
  );

  Map<String, String> _vkParams(Map<String, String> values) => {
    ...values,
    'access_token': _messengerToken('vk'),
    'v': '5.199',
  };

  Future<Map<String, dynamic>> _vkRequest(
    String method,
    Map<String, String> body,
  ) async {
    if (_messengerToken('vk').isEmpty) {
      return _proxyIntegration('message.vk', {'method': method, 'body': body});
    }
    final response = await _apiClient.post(
      Uri.parse('https://api.vk.com/method/$method'),
      body: _vkParams(body),
    );
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> _setVkNotificationPeer(String peerId) async {
    await prefs.setString('messenger_vk_notify_peer', peerId);
    if (canManageIntegrations) {
      await _migrateLocalConfiguration(clearLocalSecrets: false, silent: true);
    }
  }

  Future<void> _loadVkConversations({bool silent = false}) async {
    final token = _messengerToken('vk');
    if (token.isEmpty && _session == null) return;
    if (mounted) setState(() => vkLoading = true);
    try {
      final data = await _vkRequest('messages.getConversations', {
        'count': '100',
        'extended': '1',
      });
      if (data['error'] != null) {
        final error = data['error'] as Map;
        throw Exception(
          'VK ${error['error_code'] ?? ''}: ${error['error_msg'] ?? 'нет доступа к чатам'}',
        );
      }
      final items = data['response']?['items'];
      vkConversations = items is List
          ? items
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : [];
      messengerStatus['vk'] = 'Обновлено: ${vkConversations.length} диалогов';
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ВК: загружено диалогов ${vkConversations.length}'),
          ),
        );
      }
    } catch (e) {
      messengerStatus['vk'] = _integrationErrorText(e);
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => vkLoading = false);
    }
  }

  String _integrationErrorText(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    if (message.isEmpty) return 'Не удалось обновить данные';
    return message.length > 90 ? '${message.substring(0, 90)}…' : message;
  }

  Future<void> _openVkConversation(Map<String, dynamic> conversation) async {
    final peerId = conversation['conversation']?['peer']?['id']?.toString();
    if (peerId == null) return;
    readMessageDialogs.add('VK:$peerId');
    await _saveMessageMeta();
    if (!mounted) return;
    setState(() {
      selectedVkConversation = conversation;
      vkMessages = [];
      vkLoading = true;
    });
    try {
      final data = await _vkRequest('messages.getHistory', {
        'peer_id': peerId,
        'count': '100',
        'rev': '1',
      });
      if (data['error'] != null) {
        final error = data['error'] as Map;
        throw Exception(
          error['error_msg']?.toString() ?? 'Не удалось загрузить историю',
        );
      }
      final items = data['response']?['items'];
      vkMessages = items is List
          ? items
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : [];
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => vkLoading = false);
    }
  }

  Future<void> _sendVkMessage() async {
    if (!_canEdit('messages')) return;
    final text = vkReplyController.text.trim();
    final peerId = selectedVkConversation?['conversation']?['peer']?['id']
        ?.toString();
    if (text.isEmpty || peerId == null) return;
    try {
      final data = await _vkRequest('messages.send', {
        'peer_id': peerId,
        'random_id': DateTime.now().microsecondsSinceEpoch.toString(),
        'message': text,
      });
      if (data['error'] != null) {
        final error = data['error'] as Map;
        throw Exception(
          error['error_msg']?.toString() ?? 'VK не принял сообщение',
        );
      }
      vkReplyController.clear();
      await _openVkConversation(selectedVkConversation!);
    } catch (e) {
      await _enqueuePendingMessage({
        'channel': 'vk',
        'peer': peerId,
        'text': text,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  String _vkConversationTitle(Map<String, dynamic> item) {
    final peer = item['conversation']?['peer'];
    final last = item['last_message'];
    final title = item['conversation']?['chat_settings']?['title']?.toString();
    if (title != null && title.isNotEmpty) return title;
    final id = peer?['id']?.toString() ?? last?['from_id']?.toString() ?? '';
    return id.isEmpty ? 'Диалог ВКонтакте' : 'Клиент VK • $id';
  }

  String _vkText(Map<String, dynamic> item) {
    final text = item['text']?.toString() ?? '';
    if (text.isNotEmpty) return text;
    if (item['attachments'] is List &&
        (item['attachments'] as List).isNotEmpty) {
      return 'Вложение';
    }
    return 'Сообщение';
  }

  Widget _vkInbox() => VkInbox(
    conversations: vkConversations,
    selectedConversation: selectedVkConversation,
    messages: vkMessages,
    loading: vkLoading,
    darkMode: widget.darkMode,
    canEdit: _canEdit('messages'),
    canConfigure: canManageIntegrations,
    replyController: vkReplyController,
    quickReplyTemplates: quickReplyTemplates,
    surfaceColor: _surfaceColor,
    borderColor: _cardBorderColor,
    mainTextColor: _mainTextColor,
    mutedTextColor: _mutedTextColor,
    titleOf: _vkConversationTitle,
    textOf: _vkText,
    onRefresh: () => unawaited(_loadVkConversations()),
    onOpenConversation: (conversation) =>
        unawaited(_openVkConversation(conversation)),
    isNotificationChat:
        selectedVkConversation?['conversation']?['peer']?['id']?.toString() !=
            null &&
        prefs.getString('messenger_vk_notify_peer') ==
            selectedVkConversation?['conversation']?['peer']?['id']?.toString(),
    onSelectNotificationChat: (peerId) async {
      await _setVkNotificationPeer(peerId);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Новые записи будут отправляться в этот чат ВКонтакте'),
        ),
      );
    },
    onSendTest: () => _sendVkText(
      peerId:
          selectedVkConversation?['conversation']?['peer']?['id']?.toString() ??
          '',
      text:
          '✅ Проверка связи: CRM «Чистое место» может отправлять уведомления в этот чат.',
    ),
    onSend: _sendVkMessage,
  );

  /* Legacy VK UI retained temporarily for migration reference; active UI lives
   * in widgets/vk_inbox.dart. */
  /* Widget _legacyVkInbox() => Container(
    width: 980,
    height: 520,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: _surfaceColor,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _cardBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.alternate_email, color: Color(0xFFF28C28)),
            const SizedBox(width: 8),
            Text(
              'Диалоги ВКонтакте',
              style: TextStyle(
                color: _mainTextColor,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: vkLoading ? null : () => _loadVkConversations(),
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('Обновить'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: 310,
                child: vkConversations.isEmpty
                    ? Center(
                        child: Text(
                          vkLoading ? 'Загружаем…' : 'Диалогов пока нет',
                          style: TextStyle(color: _mutedTextColor),
                        ),
                      )
                    : ListView.separated(
                        itemCount: vkConversations.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: _cardBorderColor),
                        itemBuilder: (_, i) {
                          final item = vkConversations[i];
                          final last = item['last_message'] is Map
                              ? Map<String, dynamic>.from(item['last_message'])
                              : <String, dynamic>{};
                          final selectedItem =
                              selectedVkConversation?['conversation']?['peer']?['id'] ==
                              item['conversation']?['peer']?['id'];
                          return InkWell(
                            onTap: () => _openVkConversation(item),
                            child: Container(
                              color: selectedItem
                                  ? const Color(0xFFF28C28).withValues(
                                      alpha: widget.darkMode ? .18 : .1,
                                    )
                                  : Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _vkConversationTitle(item),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _mainTextColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _vkText(last),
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
                      ),
              ),
              VerticalDivider(width: 26, color: _cardBorderColor),
              Expanded(child: _vkConversationView()),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _vkConversationView() {
    if (selectedVkConversation == null) {
      return Center(
        child: Text(
          'Выберите диалог слева',
          style: TextStyle(color: _mutedTextColor),
        ),
      );
    }
    final peerId = selectedVkConversation?['conversation']?['peer']?['id']
        ?.toString();
    final isNotificationChat =
        peerId != null && prefs.getString('messenger_vk_notify_peer') == peerId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _vkConversationTitle(selectedVkConversation!),
                style: TextStyle(
                  color: _mainTextColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: peerId == null || !canManageIntegrations
                  ? null
                  : () async {
                      await prefs.setString('messenger_vk_notify_peer', peerId);
                      if (mounted) {
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Новые записи будут отправляться в этот чат ВКонтакте',
                            ),
                          ),
                        );
                      }
                    },
              icon: Icon(
                isNotificationChat
                    ? Icons.notifications_active
                    : Icons.notifications_none,
              ),
              label: Text(
                isNotificationChat
                    ? 'Уведомления включены'
                    : 'Отправлять новые записи сюда',
              ),
            ),
            if (isNotificationChat)
              IconButton(
                tooltip: 'Отправить тест уведомлений',
                icon: const Icon(Icons.send_outlined),
                onPressed: !_canEdit('messages')
                    ? null
                    : () async {
                        final error = await _sendVkText(
                          peerId: peerId,
                          text:
                              '✅ Проверка связи: CRM «Чистое место» может отправлять уведомления в этот чат.',
                        );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              error ?? 'Тестовое уведомление отправлено в чат.',
                            ),
                          ),
                        );
                      },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.builder(
            itemCount: vkMessages.length,
            itemBuilder: (_, i) {
              final message = vkMessages[i];
              final outgoing = message['out'] == 1 || message['out'] == true;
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
                  child: Text(
                    _vkText(message),
                    style: TextStyle(
                      color: outgoing ? Colors.white : _mainTextColor,
                    ),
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
              onSelected: (value) => vkReplyController.text = value,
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
                controller: vkReplyController,
                onSubmitted: (_) => _sendVkMessage(),
                decoration: const InputDecoration(
                  hintText: 'Ответить клиенту ВКонтакте…',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _canEdit('messages') ? _sendVkMessage : null,
              color: const Color(0xFFF28C28),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }

  */

  /* Legacy messages page layout retained for reference; active layout lives
   * in widgets/messages_page.dart. */
  /* Widget _legacyMessages() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(
            'Сообщения',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: _mainTextColor,
            ),
          ),
          const Spacer(),
          OutlinedButton.icon(
            onPressed: _showIntegrationDiagnostics,
            icon: const Icon(Icons.health_and_safety_outlined),
            label: const Text('Диагностика интеграций'),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Все обращения клиентов в одном окне.',
        style: TextStyle(color: _mutedTextColor),
      ),
      const SizedBox(height: 10),
      if (pendingMessages.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.schedule_send, color: Colors.orange),
              const SizedBox(width: 8),
              Text(
                'В очереди на отправку: ${pendingMessages.length}',
                style: TextStyle(color: _mainTextColor),
              ),
              const Spacer(),
              TextButton(
                onPressed: _retryPendingMessages,
                child: const Text('Повторить сейчас'),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      _unifiedMessagesBlock(),
      const SizedBox(height: 18),
      if (messengerConnected['instagram'] == true) ...[
        _instagramInbox(),
        const SizedBox(height: 18),
      ],
      if (messengerConnected['telegram'] == true) ...[
        _telegramInbox(),
        const SizedBox(height: 18),
      ],
      _avitoCard(),
      const SizedBox(height: 12),
      if (avitoConnected) ...[_avitoWorkspace(), const SizedBox(height: 18)],
      if (messengerConnected['vk'] == true) ...[
        _vkInbox(),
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
      const SizedBox(height: 18),
      Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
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
      ),
    ],
  );

  */

}
