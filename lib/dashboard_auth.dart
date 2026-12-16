// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAuth on _DashboardState {
  Future<void> _saveUserProfiles() async {
    await prefs.setString(
      'crm_user_profiles',
      jsonEncode(userProfiles.map((profile) => profile.toJson()).toList()),
    );
    await prefs.setString('crm_current_user', currentUserId);
    await prefs.setString('crm_role', currentRole);
  }

  Uri? get _serverEndpoint {
    final saved = prefs.getString('crm_server_url') ?? '';
    // Владелец может переключить endpoint из интерфейса при миграции. Если
    // сохранённый адрес есть, он имеет приоритет над адресом сборки; это
    // позволяет перейти с Apps Script на VPS без новой установки приложения.
    final configured = AppConfig.serverUrl.trim();
    final savedUri = Uri.tryParse(saved);
    // Ранние Windows-сборки получили в настройках адрес Apps Script. Он не
    // поддерживает защищённый каталог товаров VPS и отвечал Unsupported
    // payload. Для него используем адрес сервера из актуальной сборки.
    final savedLegacyAppsScript =
        savedUri?.host.endsWith('script.google.com') ?? false;
    return Uri.tryParse(
      saved.isNotEmpty && !savedLegacyAppsScript ? saved : configured,
    );
  }

  Future<void> _initializeAuth() async {
    final endpoint = _serverEndpoint;
    if (endpoint == null || endpoint.scheme != 'https') {
      if (mounted) {
        setState(() {
          _authService = null;
          _session = null;
          _authLoading = false;
          _authError =
              'CRM-сервер не задан. Установите сборку с CRM_SERVER_URL.';
        });
      }
      return;
    }
    _authService = CrmAuthService(endpoint: endpoint, client: _apiClient);
    final storedToken = await secretStore.read('crm_session_token');
    if (storedToken != null && storedToken.isNotEmpty) {
      final profile = currentUser;
      if (profile != null) {
        _session = CrmSession(
          token: storedToken,
          user: CrmUser(
            id: profile.id,
            name: profile.name,
            role: profile.role,
            active: profile.active,
            permissions: profile.permissions,
          ),
          configuration: const {},
        );
        syncEndpoint = endpoint.toString();
        syncToken = storedToken;
        if (mounted) setState(() => _authLoading = false);
        unawaited(_validateStoredSession(storedToken));
        return;
      }
    }
    try {
      _serverUsers = await _authService!.listUsers();
      if (mounted) setState(() => _authLoading = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _authLoading = false;
          _authError = _safeAuthError(error);
          _session = null;
        });
      }
    }
  }

  Future<void> _validateStoredSession(String token) async {
    final service = _authService;
    if (service == null) return;
    try {
      final resumed = await service.resume(token);
      _serverUsers = await service.listUsers();
      if (!mounted || _session?.token != token) return;
      setState(() {
        _authError = null;
        _session = resumed;
        _applyServerSession(resumed);
      });
      unawaited(_saveUserProfiles());
    } on CrmAuthException catch (error) {
      if (error.code != 'SESSION_INVALID' &&
          error.code != 'ACCOUNT_REVOKED' &&
          error.code != 'AUTH_REQUIRED') {
        return;
      }
      await secretStore.delete('crm_session_token');
      if (!mounted || _session?.token != token) return;
      try {
        final users = await service.listUsers();
        if (!mounted || _session?.token != token) return;
        setState(() {
          _session = null;
          _serverUsers = users;
          _authLoading = false;
          _authError = users.isEmpty
              ? 'CRM-сервер не вернул доступные профили.'
              : 'Сессия завершена. Войдите по PIN.';
        });
      } catch (retryError) {
        if (!mounted || _session?.token != token) return;
        setState(() {
          _session = null;
          _authLoading = false;
          _authError = _safeAuthError(retryError);
        });
      }
    } catch (_) {
      // Network errors preserve the local session and offline workspace.
    }
  }

  String _safeAuthError(Object error) {
    final message = error.toString();
    return message.length > 180
        ? 'Не удалось связаться с CRM-сервером.'
        : message;
  }

  Future<void> _configureServer() async {
    final controller = TextEditingController(
      text: prefs.getString('crm_server_url') ?? AppConfig.serverUrl,
    );
    String? error;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => DashboardAlertDialog(
          title: const Text('Общий CRM-сервер'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Введите HTTPS-адрес CRM-сервера. Доступ к данным защищён персональным PIN и сессией.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  decoration: const InputDecoration(
                    labelText: 'HTTPS URL CRM-сервера',
                    hintText: 'https://ваш-crm-сервер.ru',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () {
                final endpoint = Uri.tryParse(controller.text.trim());
                if (endpoint == null || endpoint.scheme != 'https') {
                  refresh(() => error = 'Укажите корректный HTTPS URL.');
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      await prefs.setString('crm_server_url', controller.text.trim());
      if (!mounted) return;
      setState(() {
        _authLoading = true;
        _authError = null;
        _session = null;
      });
      await _initializeAuth();
    }
    controller.dispose();
  }

  void _applyServerSession(CrmSession session) {
    currentUserId = session.user.id;
    _loadSidebarPreferences();
    currentRole = session.user.role;
    if (hiddenSidebarPages.contains(selected)) selected = _firstVisiblePage();
    userProfiles = _serverUsers
        .map(
          (user) => UserProfile(
            id: user.id,
            name: user.name,
            role: user.role,
            active: user.active,
            payoutPercent: user.payoutPercent,
            permissions: user.permissions,
          ),
        )
        .toList();
    final configuration = session.configuration;
    _serverConfigurationInitialized =
        configuration.containsKey('dataSources') ||
        configuration.containsKey('messengers') ||
        configuration.containsKey('avitoAccounts');
    final configuredSources = configuration['dataSources'];
    if (configuredSources is Map) {
      final nextSources = Map<String, String>.from(dataSources);
      configuredSources.forEach((key, value) {
        final source = value.toString().trim();
        if (source.isNotEmpty) nextSources[key.toString()] = source;
      });
      dataSources = nextSources;
    }
    if (configuration['serverManagedSecrets'] == true) {
      unawaited(prefs.setBool('crm_server_managed_secrets', true));
    }
    final configuredMessengers = configuration['messengers'];
    if (configuredMessengers is Map) {
      configuredMessengers.forEach((key, value) {
        if (messengerConnected.containsKey(key.toString()) && value == true) {
          messengerConnected[key.toString()] = true;
          messengerStatus[key.toString()] = 'Подключён через CRM-сервер';
        }
      });
    }
    final configuredAccounts = configuration['messengerAccounts'];
    if (configuredAccounts is Map) {
      configuredAccounts.forEach((key, value) {
        final channel = key.toString();
        if (messengerConnected.containsKey(channel) &&
            value.toString().trim().isNotEmpty) {
          unawaited(
            prefs.setString('messenger_${channel}_account', value.toString()),
          );
        }
      });
    }
    final configuredVkPeer = configuration['vkNotificationPeer']
        ?.toString()
        .trim();
    if (configuredVkPeer != null && configuredVkPeer.isNotEmpty) {
      unawaited(prefs.setString('messenger_vk_notify_peer', configuredVkPeer));
    }
    final configuredAvito = configuration['avitoAccounts'];
    if (configuredAvito is List && configuredAvito.isNotEmpty) {
      avitoAccounts = configuredAvito
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    syncEndpoint = _serverEndpoint?.toString() ?? syncEndpoint;
    syncToken = session.token;
    calendarConnected = _usesGoogleCalendar;
    if (_usesGoogleCalendar) unawaited(_loadCalendarEvents());
  }

  String _dataSource(String key, String fallback) =>
      dataSources[key]?.trim().isNotEmpty == true
      ? dataSources[key]!.trim()
      : fallback;

  bool get _usesGoogleCalendar =>
      _dataSource('appointments', 'CRM_Appointments').toLowerCase() ==
          'google_calendar' &&
      (_session != null || calendarAccessToken != null);

  bool get _usesServerCalendarProxy =>
      _usesGoogleCalendar && _authService != null && _session != null;

  Future<void> _login(String userId, String pin) async {
    final service = _authService;
    if (service == null) return;
    try {
      final session = await service.login(userId: userId, pin: pin);
      _serverUsers = await service.listUsers();
      await secretStore.write('crm_session_token', session.token);
      await prefs.setString('crm_current_user', session.user.id);
      if (!mounted) return;
      setState(() {
        _authError = null;
        _session = session;
        _applyServerSession(session);
      });
      await _saveUserProfiles();
      // На первом входе _loadPrefs завершился на экране PIN. После успешной
      // авторизации восстанавливаем кэш, очередь и общее рабочее пространство.
      await _loadPrefs();
      if (!mounted) return;
      setState(() => _applyServerSession(session));
      if (messengerConnected['vk'] == true) {
        unawaited(_loadVkConversations(silent: true));
      }
      localChangeQueue.items.removeWhere((item) => item.entity == 'Сессия');
      _audit('Вход в CRM', 'Сессия', session.user.name);
      unawaited(_refreshWorkspaceFromCloud());
      unawaited(_refreshProductsFromCloud());
      unawaited(_refreshFeedSkus());
      unawaited(_refreshAvitoCatalog());
    } catch (error) {
      if (mounted) setState(() => _authError = _safeAuthError(error));
    }
  }

  Future<void> _switchUser() async {
    final token = _session?.token;
    final service = _authService;
    if (token != null && service != null) {
      unawaited(() async {
        try {
          await service.logout(token);
        } catch (_) {
          // Local sign-out must still complete when the server is unavailable.
        }
      }());
    }
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route.isFirst);
    setState(() {
      _session = null;
      _authError = null;
      _authLoading = true;
    });
    await secretStore.delete('crm_session_token');
    if (!mounted) return;
    if (service == null) {
      setState(() => _authLoading = false);
      await _configureServer();
      return;
    }
    try {
      final users = await service.listUsers();
      if (mounted)
        setState(() {
          _serverUsers = users;
          _authLoading = false;
        });
    } catch (error) {
      if (mounted)
        setState(() {
          _authLoading = false;
          _authError = _safeAuthError(error);
        });
    }
  }

  Future<void> _confirmLogout() async {
    final name =
        _session?.user.name ?? currentUser?.name ?? 'текущего пользователя';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: Text(
          'Сессия пользователя «$name» будет завершена на этом компьютере. '
          'Для следующего входа потребуется личный PIN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.logout_outlined),
            label: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _switchUser();
  }

  Future<void> _setupSyncEndpoint() async {
    if (!canManageIntegrations || _session == null) return;
    final endpoint = TextEditingController(text: syncEndpoint);
    // Сессионный токен не редактируется вручную: он выдаётся после PIN-входа.
    final token = TextEditingController();
    String? validationError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => DashboardAlertDialog(
          title: const Text('Защищённая синхронизация'),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'URL должен вести на ваш HTTPS endpoint. Токен хранится в защищённом хранилище системы и не попадает в резервные копии.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: endpoint,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'HTTPS endpoint',
                    hintText: 'https://script.google.com/macros/s/…/exec',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: token,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Сессия общей CRM',
                    helperText:
                        'Токен выдаётся автоматически после входа по PIN.',
                  ),
                ),
                if (validationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    validationError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () {
                final uri = Uri.tryParse(endpoint.text.trim());
                if (uri == null || uri.scheme != 'https') {
                  refresh(
                    () => validationError = 'Укажите корректный HTTPS URL',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      final endpointValue = endpoint.text.trim();
      if (!mounted) {
        endpoint.dispose();
        token.dispose();
        return;
      }
      setState(() {
        syncEndpoint = endpointValue;
        pendingChangesSyncError = null;
      });
      await prefs.setString('crm_server_url', endpointValue);
      await _migrateLocalConfiguration(clearLocalSecrets: false);
      unawaited(_syncPendingChanges(silent: true));
    }
    endpoint.dispose();
    token.dispose();
  }

  Future<void> _migrateLocalConfiguration({
    required bool clearLocalSecrets,
    bool silent = false,
  }) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return;
    final configuration = <String, dynamic>{
      'dataSources': dataSources,
      'syncToken': syncToken,
      'calendarAccessToken': calendarAccessToken ?? '',
      'calendarRefreshToken': calendarRefreshToken ?? '',
      'calendarClientSecret': calendarClientSecret,
      'calendarClientId': AppConfig.googleClientId,
      'calendarId': calendarId,
      'calendarName': calendarName,
      'aiApiKey': aiApiKey,
      'aiSettings': aiSettings.toJson(),
      'messengerTokens': messengerSecrets,
      'messengers': messengerConnected,
      'messengerAccounts': {
        for (final channel in messengerConnected.keys)
          channel: prefs.getString('messenger_${channel}_account') ?? '',
      },
      'vkNotificationPeer': prefs.getString('messenger_vk_notify_peer') ?? '',
      'avitoAccounts': avitoAccounts,
    };
    try {
      final response = await service.migrateConfiguration(
        session.token,
        configuration,
      );
      final serverConfig = response['configuration'] is Map
          ? Map<String, dynamic>.from(response['configuration'])
          : const <String, dynamic>{};
      if (clearLocalSecrets && serverConfig['serverManagedSecrets'] != true) {
        throw StateError(
          'Сервер не подтвердил перенос ключей. Локальные ключи сохранены.',
        );
      }

      final configuredSources = serverConfig['dataSources'];
      if (configuredSources is Map) {
        dataSources = configuredSources.map(
          (key, value) => MapEntry(key.toString(), value.toString()),
        );
      }
      if (serverConfig['serverManagedSecrets'] == true) {
        await prefs.setBool('crm_server_managed_secrets', true);
      }
      if (clearLocalSecrets) await _clearLocalIntegrationSecrets();
      _serverConfigurationInitialized = true;
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              clearLocalSecrets
                  ? 'Ключи перенесены в общий CRM-сервер и удалены с этого компьютера.'
                  : 'Общая конфигурация CRM сохранена на сервере.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted && !silent) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_safeAuthError(error))));
      }
    }
  }

  Future<void> _clearLocalIntegrationSecrets() async {
    for (final key in [
      'sync_token',
      'calendar_access_token',
      'calendar_refresh_token',
      'calendar_client_secret',
      'ai_api_key',
      'avito_accounts',
      'messenger_telegram_token',
      'messenger_vk_token',
      'messenger_instagram_token',
    ]) {
      await secretStore.delete(key);
    }
    messengerSecrets.clear();
    aiApiKey = '';
    calendarAccessToken = null;
    calendarRefreshToken = null;
    calendarClientSecret = '';
    avitoAccounts = avitoAccounts.map((account) {
      final copy = Map<String, dynamic>.from(account);
      copy.remove('clientSecret');
      return copy;
    }).toList();
    await prefs.remove('avito_client_secret');
    await prefs.setBool('crm_server_managed_secrets', true);
  }
}
