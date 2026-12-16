// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardMessengerSetup on _DashboardState {
  Future<void> _setupMessenger(String channel) async {
    if (!canManageIntegrations) return;
    final names = {
      'telegram': 'Telegram',
      'vk': 'ВКонтакте',
      'instagram': 'Instagram',
    };
    final token = TextEditingController(text: _messengerToken(channel));
    final usesServerToken =
        _session != null &&
        messengerConnected[channel] == true &&
        _messengerToken(channel).isEmpty;
    final account = TextEditingController(
      text: prefs.getString('messenger_${channel}_account') ?? '',
    );
    final vkNotifyPeer = TextEditingController(
      text: prefs.getString('messenger_vk_notify_peer') ?? '',
    );
    void disposeControllers() {
      token.dispose();
      account.dispose();
      vkNotifyPeer.dispose();
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => DashboardAlertDialog(
        title: Text('Подключить ${names[channel]}'),
        content: SizedBox(
          width: 470,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                channel == 'telegram'
                    ? 'Создайте бота через @BotFather и вставьте его токен.'
                    : channel == 'vk'
                    ? 'Нужен именно ключ доступа сообщества и его числовой ID. В сообществе должны быть включены «Сообщения» и Long Poll API.'
                    : 'Нужны токен доступа и ID профессионального Instagram-аккаунта. Для входящих сообщений дополнительно потребуется сервер с webhook.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: token,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: channel == 'telegram'
                      ? 'Токен бота'
                      : 'Токен доступа',
                  prefixIcon: const Icon(Icons.key_outlined),
                  helperText: usesServerToken
                      ? 'Токен хранится на CRM-сервере. Введите новый только для замены.'
                      : null,
                ),
              ),
              if (channel != 'telegram')
                TextField(
                  controller: account,
                  decoration: InputDecoration(
                    labelText: channel == 'vk'
                        ? 'ID сообщества (только цифры, без club)'
                        : 'Instagram User ID',
                    prefixIcon: const Icon(Icons.tag_outlined),
                  ),
                ),
              if (channel == 'vk')
                TextField(
                  controller: vkNotifyPeer,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'ID беседы для уведомлений',
                    hintText: 'Можно выбрать чат ниже после подключения',
                    prefixIcon: Icon(Icons.notifications_active_outlined),
                  ),
                ),
              if (channel == 'instagram')
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: TextButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(
                        'https://developers.facebook.com/docs/instagram-platform/instagram-api-with-instagram-login/',
                      ),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Открыть инструкцию Meta'),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Проверить и подключить'),
          ),
        ],
      ),
    );
    if (accepted != true || (token.text.trim().isEmpty && !usesServerToken)) {
      disposeControllers();
      return;
    }
    if (mounted) {
      setState(() => messengerStatus[channel] = 'Проверяю подключение…');
    }
    bool success = false;
    String status = 'Не удалось проверить доступ. Проверьте токен.';
    try {
      late http.Response res;
      if (usesServerToken) {
        success = true;
        status = 'Подключён через CRM-сервер';
      } else if (channel == 'telegram') {
        res = await _apiClient.get(
          Uri.parse('https://api.telegram.org/bot${token.text.trim()}/getMe'),
        );
      } else if (channel == 'vk') {
        var groupId = account.text.trim();
        groupId = groupId.replaceFirst(
          RegExp(r'^(club|public)', caseSensitive: false),
          '',
        );
        if (groupId.isEmpty || !RegExp(r'^\d+$').hasMatch(groupId)) {
          throw Exception(
            'Укажите числовой ID сообщества, например 123456789.',
          );
        }
        res = await _apiClient.get(
          Uri.https('api.vk.com', '/method/groups.getById', {
            'access_token': token.text.trim(),
            'group_id': groupId,
            'v': '5.199',
          }),
        );
        final groupData = jsonDecode(res.body) as Map<String, dynamic>;
        if (groupData['error'] != null) {
          final error = groupData['error'] as Map;
          throw Exception(
            'VK ${error['error_code'] ?? ''}: ${error['error_msg'] ?? 'доступ запрещён'}',
          );
        }
        final responseGroup = groupData['response'];
        Map? group;
        if (responseGroup is List && responseGroup.isNotEmpty) {
          group = responseGroup.first as Map?;
        } else if (responseGroup is Map && responseGroup['groups'] is List) {
          final groups = responseGroup['groups'] as List;
          group = groups.isNotEmpty ? groups.first as Map? : null;
        } else if (responseGroup is Map) {
          group = responseGroup;
        }
        final longPoll = await _apiClient.get(
          Uri.https('api.vk.com', '/method/groups.getLongPollServer', {
            'access_token': token.text.trim(),
            'group_id': groupId,
            'v': '5.199',
          }),
        );
        final longPollData = jsonDecode(longPoll.body) as Map<String, dynamic>;
        if (longPollData['error'] != null) {
          final error = longPollData['error'] as Map;
          throw Exception(
            'Токен сообщества верный, но Long Poll API недоступен: ${error['error_msg'] ?? 'включите Long Poll API и права «Сообщения сообщества»'}',
          );
        }
        success = longPollData['response']?['server'] != null;
        status = success
            ? 'Подключён: ${group?['name'] ?? 'сообщество VK'}'
            : 'Long Poll API не вернул сервер.';
        if (success && vkNotifyPeer.text.trim().isNotEmpty) {
          status =
              'Подключён: ${group?['name'] ?? 'сообщество VK'}. Чат уведомлений выбран.';
        }
      } else {
        res = await _apiClient.get(
          Uri.https('graph.instagram.com', '/me', {
            'fields': 'id,username',
            'access_token': token.text.trim(),
          }),
        );
      }
      if (!usesServerToken && channel != 'vk') {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        success =
            res.statusCode == 200 &&
            (channel == 'telegram'
                ? data['ok'] == true
                : !data.containsKey('error'));
        status = success
            ? 'Подключён'
            : (data['error']?['message']?.toString() ??
                  'Не удалось проверить доступ. Проверьте токен.');
      }
    } catch (e) {
      status = e.toString().replaceFirst('Exception: ', '');
    }
    try {
      if (token.text.trim().isNotEmpty) {
        messengerSecrets[channel] = token.text.trim();
        await secretStore.write(
          'messenger_${channel}_token',
          token.text.trim(),
        );
      }
      await prefs.remove('messenger_${channel}_token');
      await prefs.setString(
        'messenger_${channel}_account',
        account.text.trim(),
      );
      if (channel == 'vk') {
        await prefs.setString(
          'messenger_vk_notify_peer',
          vkNotifyPeer.text.trim(),
        );
      }
      await prefs.setBool('messenger_$channel', success);
      await _migrateLocalConfiguration(clearLocalSecrets: false, silent: true);
      _audit(
        success ? 'Подключена интеграция' : 'Ошибка подключения интеграции',
        'Интеграция',
        '${names[channel] ?? channel}: $status',
      );
      if (mounted) {
        setState(() {
          messengerConnected[channel] = success;
          messengerStatus[channel] = status;
        });
      }
      if (channel == 'vk' && success) _loadVkConversations();
      if (channel == 'telegram' && success) _loadTelegramUpdates();
      if (channel == 'instagram' && success) _loadInstagramConversations();
    } finally {
      disposeControllers();
    }
  }
}
