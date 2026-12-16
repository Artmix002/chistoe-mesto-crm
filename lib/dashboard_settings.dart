// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardSettings on _DashboardState {
  Future<void> _changeOwnPin() async {
    final session = _session;
    final service = _authService;
    if (session == null || service == null) return;
    final changed = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => PinChangeDialog(
        onSave: (current, next) => service.changeOwnPin(
          session.token,
          currentPin: current,
          newPin: next,
        ),
      ),
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('PIN изменён')));
    }
  }

  Future<void> _manageUserProfiles() async {
    if (currentRole != 'Владелец' || _session == null || _authService == null) {
      return;
    }
    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => DashboardAlertDialog(
          width: 520,
          title: const Text('Профили пользователей'),
          content: SizedBox(
            width: 520,
            height: 360,
            child: ListView.separated(
              itemCount: userProfiles.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) {
                final profile = userProfiles[index];
                final onlyOwner =
                    profile.role == 'Владелец' &&
                    userProfiles
                            .where(
                              (item) => item.role == 'Владелец' && item.active,
                            )
                            .length ==
                        1;
                final canDelete = !onlyOwner && profile.id != currentUserId;
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      profile.name.isEmpty
                          ? '?'
                          : profile.name[0].toUpperCase(),
                    ),
                  ),
                  title: Text(profile.name),
                  subtitle: Text(profile.active ? 'Активен' : 'Отключён'),
                  onTap: () async {
                    final updated = await _editServerUser(profile);
                    if (updated != null) refresh(() {});
                  },
                  trailing: IconButton(
                    tooltip: canDelete
                        ? 'Отключить пользователя'
                        : 'Нельзя отключить текущего или единственного владельца',
                    onPressed: canDelete
                        ? () async {
                            try {
                              final users = await _authService!.deactivateUser(
                                _session!.token,
                                profile.id,
                              );
                              _serverUsers = users;
                              userProfiles = users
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
                              refresh(() {});
                            } catch (error) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(_safeAuthError(error)),
                                  ),
                                );
                              }
                            }
                          }
                        : null,
                    icon: const Icon(Icons.person_off_outlined),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                final profile = await _editServerUser(null);
                if (profile == null) return;
                refresh(() {});
              },
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Добавить'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    );
  }

  Future<CrmUser?> _editServerUser(UserProfile? existing) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final pin = TextEditingController();
    final percent = TextEditingController(
      text: existing?.payoutPercent?.toString(),
    );
    var role = existing?.role ?? 'Мастер';
    var active = existing?.active ?? true;
    final permissions = Map<String, String>.from(
      existing?.permissions ?? defaultPermissionsForRole(role),
    );
    CrmUser? result;
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => DashboardAlertDialog(
          width: 560,
          title: Row(
            children: [
              Icon(
                Icons.person_add_alt_1_outlined,
                color: Theme.of(dialogContext).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  existing == null ? 'Новый профиль' : 'Права профиля',
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                autofocus: existing == null,
                controller: name,
                onChanged: (_) {
                  if (formError != null) refresh(() => formError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Имя сотрудника',
                  errorText: formError == 'Укажите имя.' ? formError : null,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pin,
                onChanged: (_) {
                  if (formError != null) refresh(() => formError = null);
                },
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: existing == null
                      ? 'PIN из 4 цифр'
                      : 'Новый PIN (оставьте пустым, чтобы не менять)',
                  counterText: '',
                  errorText: formError == 'PIN должен состоять из 4 цифр.'
                      ? formError
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                borderRadius: BorderRadius.circular(16),
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Роль'),
                items: const [
                  DropdownMenuItem(value: 'Владелец', child: Text('Владелец')),
                  DropdownMenuItem(
                    value: 'Администратор',
                    child: Text('Администратор'),
                  ),
                  DropdownMenuItem(value: 'Мастер', child: Text('Мастер')),
                  DropdownMenuItem(
                    value: 'Бухгалтер',
                    child: Text('Бухгалтер'),
                  ),
                  DropdownMenuItem(
                    value: 'Сотрудник',
                    child: Text('Сотрудник'),
                  ),
                ],
                onChanged: (value) => refresh(() {
                  role = value ?? role;
                  if (existing == null) {
                    permissions
                      ..clear()
                      ..addAll(defaultPermissionsForRole(role));
                  }
                }),
              ),
              SwitchListTile(
                value: active,
                onChanged: (value) => refresh(() => active = value),
                title: const Text('Активный пользователь'),
              ),
              TextField(
                controller: percent,
                onChanged: (_) {
                  if (formError != null) refresh(() => formError = null);
                },
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Процент выплаты',
                  suffixText: '%',
                  helperText: 'Необязательно, от 0 до 100',
                  errorText: formError == 'Процент должен быть от 0 до 100.'
                      ? formError
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Индивидуальные права'),
              ),
              const SizedBox(height: 6),
              ...crmPermissionAreas.map(
                (area) => DropdownButtonFormField<String>(
                  key: ValueKey('$role-$area'),
                  borderRadius: BorderRadius.circular(16),
                  initialValue: permissions[area] ?? 'hidden',
                  decoration: InputDecoration(
                    labelText: crmPermissionLabels[area],
                  ),
                  items: PermissionLevel.values
                      .map(
                        (level) => DropdownMenuItem(
                          value: level.value,
                          child: Text(level.label),
                        ),
                      )
                      .toList(),
                  onChanged: role == 'Владелец'
                      ? null
                      : (value) => refresh(
                          () => permissions[area] = value ?? 'hidden',
                        ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final value = double.tryParse(
                  percent.text.trim().replaceAll(',', '.'),
                );
                final error =
                    percent.text.trim().isNotEmpty &&
                        (value == null ||
                            !value.isFinite ||
                            value < 0 ||
                            value > 100)
                    ? 'Процент должен быть от 0 до 100.'
                    : name.text.trim().isEmpty
                    ? 'Укажите имя.'
                    : (existing == null || pin.text.trim().isNotEmpty) &&
                          !isValidPin(pin.text.trim())
                    ? 'PIN должен состоять из 4 цифр.'
                    : null;
                if (error != null) {
                  refresh(() => formError = error);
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
    if (saved == true && _session != null && _authService != null) {
      final value = name.text.trim();
      if (value.isEmpty || (existing == null && !isValidPin(pin.text))) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Укажите имя и PIN из 4 цифр.')),
          );
        }
      } else {
        try {
          final candidate = CrmUser(
            id: existing?.id ?? '',
            name: value,
            role: role,
            active: active,
            payoutPercent: double.tryParse(
              percent.text.trim().replaceAll(',', '.'),
            ),
            permissions: role == 'Владелец'
                ? defaultPermissionsForRole(role)
                : permissions,
          );
          final previousIds = _serverUsers.map((user) => user.id).toSet();
          final users = await _authService!.saveUser(
            _session!.token,
            candidate,
            pin: pin.text.trim().isEmpty ? null : pin.text.trim(),
          );
          _serverUsers = users;
          userProfiles = users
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
          result = users.cast<CrmUser?>().firstWhere(
            (user) => existing != null
                ? user?.id == existing.id
                : user != null && !previousIds.contains(user.id),
            orElse: () => null,
          );
        } catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(_safeAuthError(error))));
          }
        }
      }
    }
    name.dispose();
    pin.dispose();
    percent.dispose();
    return result;
  }

  CrmSyncStatus get _syncStatus => CrmSyncStatus(
    serverConnected: _session != null && syncEndpoint.isNotEmpty,
    sheetsOffline: sheetsOfflineMode,
    syncing: pendingChangesSyncing || loading,
    pendingChanges: localChangeQueue.items.length,
    lastSuccessfulSync: lastPendingChangesSync ?? lastSheetsSync,
    error: pendingChangesSyncError ?? sheetError,
  );

  List<IntegrationHealth> get _integrationHealth => [
    IntegrationHealth(
      name: 'CRM-сервер',
      state: _session != null && syncEndpoint.isNotEmpty
          ? CrmHealthState.connected
          : CrmHealthState.notConfigured,
      detail: _session == null ? 'Требуется вход по PIN' : 'Сессия активна',
    ),
    IntegrationHealth(
      name: 'Google Календарь',
      state: calendarLoading
          ? CrmHealthState.pending
          : calendarConnected
          ? CrmHealthState.connected
          : CrmHealthState.notConfigured,
      detail: calendarStatus ?? 'Не подключён',
    ),
    IntegrationHealth(
      name: 'Авито',
      state: avitoLoading
          ? CrmHealthState.pending
          : avitoConnected
          ? CrmHealthState.connected
          : avitoAccounts.isEmpty || avitoStatus.startsWith('Подключаю')
          ? CrmHealthState.notConfigured
          : CrmHealthState.error,
      detail: avitoLoading
          ? (avitoConnected ? 'Обновление данных' : 'Подключение…')
          : avitoStatus.startsWith('Подключаю')
          ? 'Ожидает подключения'
          : avitoStatus,
    ),
    for (final channel in const ['telegram', 'vk', 'instagram'])
      IntegrationHealth(
        name: switch (channel) {
          'telegram' => 'Telegram',
          'vk' => 'VK',
          _ => 'Instagram',
        },
        state: messengerConnected[channel] == true
            ? CrmHealthState.connected
            : CrmHealthState.notConfigured,
        detail: messengerStatus[channel] ?? 'Не подключён',
      ),
    IntegrationHealth(
      name: 'AI',
      state: aiSettings.enabled
          ? CrmHealthState.connected
          : CrmHealthState.notConfigured,
      detail: aiSettings.enabled ? 'Настроен владельцем' : 'Не подключён',
    ),
  ];

  Future<void> _refreshEverything() async {
    if (_session == null) return;
    await Future.wait([_loadDeals(), _loadAccounting()]);
    await _refreshWorkspaceFromCloud();
    if (calendarConnected) await _loadCalendarEvents();
    if (avitoAccounts.isNotEmpty) await _connectAvito(silent: true);
    if (messengerConnected['vk'] == true) {
      await _loadVkConversations(silent: true);
    }
    if (messengerConnected['telegram'] == true) {
      await _loadTelegramUpdates(silent: true);
    }
    if (messengerConnected['instagram'] == true) {
      await _loadInstagramConversations(silent: true);
    }
    await _syncPendingChanges();
  }

  void _loadSidebarPreferences() {
    hiddenSidebarPages =
        (prefs.getStringList('crm_sidebar_hidden_$currentUserId') ?? const [])
            .map(int.tryParse)
            .whereType<int>()
            .where(
              (index) => index >= 0 && index < crmPages.length && index != 7,
            )
            .toSet();
  }

  void _setSidebarPageVisible(int index, bool visible) {
    if (index == 7 || index < 0 || index >= crmPages.length) return;
    setState(() {
      hiddenSidebarPages = {...hiddenSidebarPages};
      if (visible) {
        hiddenSidebarPages.remove(index);
      } else {
        hiddenSidebarPages.add(index);
      }
    });
    unawaited(
      prefs.setStringList(
        'crm_sidebar_hidden_$currentUserId',
        hiddenSidebarPages.map((index) => index.toString()).toList()..sort(),
      ),
    );
  }

  Widget _settings() => SettingsPage(
    hiddenSidebarPages: hiddenSidebarPages,
    canViewSidebarPage: (index) => _canView(_pagePermissionArea(index)),
    onSidebarPageVisibleChanged: _setSidebarPageVisible,
    dashboardBackground: dashboardBackground,
    onMotionChanged: (level) {
      CrmMotion.current.value = level;
      unawaited(prefs.setString(CrmMotion.key, level.name));
    },
    onDashboardBackgroundChanged: (background) {
      setState(() => dashboardBackground = background);
      unawaited(
        prefs.setString(DashboardBackground.preferenceKey, background.name),
      );
    },
    currentUserId: currentUserId,
    userProfiles: userProfiles,
    onSelectUser: (_) => unawaited(_switchUser()),
    canManageIntegrations: canManageIntegrations,
    canBackup: _canEdit('admin'),
    canRestore: _canEdit('admin'),
    canEditMessages: _canEdit('messages'),
    isOwner: currentRole == 'Владелец',
    onManageServices: _manageServices,
    onBackup: _backupLocalData,
    onRestore: _restoreLocalData,
    onManageQuickReplies: _manageQuickReplies,
    onSetupSync: _setupSyncEndpoint,
    onSetupAi: _setupAi,
    aiConfigured: aiSettings.enabled && aiApiKey.isNotEmpty,
    onManageUsers: _manageUserProfiles,
    onMigrateConfiguration: () async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => DashboardAlertDialog(
          title: const Text('Перенести ключи в общий CRM-сервер?'),
          content: const Text(
            'Ключи таблиц, календаря, мессенджеров, Avito и AI будут сохранены в Script Properties и удалены с этого компьютера после подтверждённого переноса. Сотрудники их не увидят.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Перенести'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await _migrateLocalConfiguration(clearLocalSecrets: true);
        await prefs.setBool('crm_server_managed_secrets', true);
      }
    },
    onFullSync: _syncAllCrmData,
    onSwitchUser: _switchUser,
    onLogout: _confirmLogout,
    onChangePin: _changeOwnPin,
    hasSyncCredentials: syncEndpoint.isNotEmpty && syncToken.isNotEmpty,
    pendingChangesCount: localChangeQueue.items.length,
    pendingChangesSyncing: pendingChangesSyncing,
    pendingChangesSyncError: pendingChangesSyncError,
    lastPendingChangesSync: lastPendingChangesSync,
    syncStatus: _syncStatus,
    integrationHealth: _integrationHealth,
    onRefreshEverything: _refreshEverything,
    onUpdateApplication: () async {
      try {
        await _updateApplication();
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Обновление не выполнено: $error')),
          );
        }
      }
    },
    updateStatus: _updateStatusText,
    onCheckUpdate: _checkAppUpdate,
    onSyncPendingChanges: _syncPendingChanges,
    onExportPendingChanges: _exportPendingChanges,
    onRetryConflicts: _retryConflictChanges,
    onSyncHistory: _browseSyncHistory,
    conflictsCount: localChangeQueue.reviewCount,
    auditEntries: auditEntries,
  );

  String get _updateStatusText {
    if (!(Platform.isWindows || Platform.isMacOS))
      return 'Обновление доступно на Windows и macOS';
    if (_checkingUpdate) return 'Проверяем обновления…';
    if (_updateProgress != null)
      return 'Загрузка: ${(_updateProgress! * 100).toStringAsFixed(0)}%';
    if (_updateError != null)
      return 'Не удалось проверить обновления. Повторите проверку позже.';
    if (_availableUpdate == null)
      return 'Сведения об обновлениях пока не получены';
    final installed = currentVersion.isEmpty ? 'неизвестна' : currentVersion;
    if (currentBuild == 0)
      return 'Текущая версия: $installed · доступна ${_availableUpdate!.version}';
    if (_availableUpdate!.build > currentBuild)
      return 'Доступна новая версия ${_availableUpdate!.version} · установлена $installed';
    return 'Установлена актуальная версия $installed';
  }

  Future<void> _startUpdateFromNotice() async {
    try {
      await _updateApplication();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Обновление не выполнено: $error')),
        );
      }
    }
  }

  Future<void> _notifyAboutRelease(ReleaseInfo release) async {
    if (!mounted || currentBuild <= 0 || release.build <= currentBuild) return;
    final key = 'update-notified-${release.build}';
    if (prefs.getBool(key) == true) return;
    final id = 'crm-release-${release.build}';
    if (!notifications.any((item) => item.id == id)) {
      notifications.insert(
        0,
        CrmNotification(
          id: id,
          title: 'Новая версия CRM',
          message:
              'Доступна версия ${release.version}. Обновить можно в настройках или на панели обновления.',
          level: CrmNotificationLevel.info,
          createdAt: DateTime.now().toIso8601String(),
        ),
      );
      if (notifications.length > 100)
        notifications.removeRange(100, notifications.length);
      await prefs.setString(
        'crm_notifications',
        jsonEncode(notifications.map((item) => item.toJson()).toList()),
      );
      if (mounted) setState(() {});
    }
    await prefs.setBool(key, true);
    try {
      await localNotifier.setup(
        appName: 'Чистое место CRM',
        shortcutPolicy: ShortcutPolicy.requireCreate,
      );
      await LocalNotification(
        identifier: id,
        title: 'Новая версия CRM',
        body:
            'Доступна версия ${release.version}. Откройте CRM для обновления.',
      ).show();
    } catch (error) {
      CrmLogger.debug(
        'Системное уведомление недоступно: $error',
        name: 'crm.update',
      );
    }
  }

  Future<void> _checkAppUpdate() async {
    if (!(Platform.isWindows || Platform.isMacOS) || _checkingUpdate) return;
    if (mounted)
      setState(() {
        _checkingUpdate = true;
        _updateError = null;
      });
    try {
      final release = await _updateService.check(_serverEndpoint);
      if (mounted) {
        setState(() => _availableUpdate = release);
        await _notifyAboutRelease(release);
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _updateError = '$e';
          // Keep the last known release visible if a later check fails.
        });
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _updateApplication() async {
    if (_updateProgress != null) return;
    await _checkAppUpdate();
    final release = _availableUpdate;
    if (release == null) throw StateError(_updateError ?? 'Версия недоступна');
    if (currentBuild > 0 && release.build <= currentBuild) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Установлена актуальная версия CRM.')),
        );
      return;
    }
    if (!mounted) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: Text('Обновить CRM до ${release.version}?'),
        content: Text(
          'CRM сохранит данные, закроется и запустится снова. Перед заменой будет создана копия приложения.\n\n${release.notes}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Обновить'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final platform = Platform.isWindows ? 'windows' : 'macos';
    final package = release.packages[platform];
    if (package == null) throw StateError('Нет сборки для этой системы');
    setState(() => _updateProgress = 0);
    try {
      void progress(int done, int? total) {
        if (mounted) {
          setState(
            () => _updateProgress = total != null && total > 0
                ? (done / total).clamp(0, 1)
                : 0,
          );
        }
      }

      File archive;
      try {
        archive = await _updateService.download(package, progress);
      } catch (_) {
        final official = await _updateService.check(null);
        final fallback = official.packages[platform];
        if (official.build != release.build ||
            fallback == null ||
            fallback.sha256 != package.sha256 ||
            fallback.url == package.url)
          rethrow;
        archive = await _updateService.download(fallback, progress);
      }
      final work = await Directory.systemTemp.createTemp('crm-updater-');
      final scriptName = Platform.isWindows
          ? 'install-windows.ps1'
          : 'install-macos.sh';
      final script = File('${work.path}${Platform.pathSeparator}$scriptName');
      final content = await rootBundle.loadString('tools/updater/$scriptName');
      await script.writeAsBytes(
        Platform.isWindows
            ? [0xef, 0xbb, 0xbf, ...utf8.encode(content)]
            : utf8.encode(content),
        flush: true,
      );
      await _saveCrmData();
      Process installer;
      if (Platform.isWindows) {
        final appDir = File(Platform.resolvedExecutable).parent.path;
        installer = await Process.start(
          'powershell.exe',
          [
            '-NoProfile',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            script.path,
            '-AppPid',
            '$pid',
            '-Archive',
            archive.path,
            '-InstallDir',
            appDir,
            '-WorkDir',
            work.path,
          ],
          workingDirectory: work.path,
          mode: ProcessStartMode.normal,
        );
      } else {
        final app = File(Platform.resolvedExecutable).parent.parent.parent.path;
        if (!app.endsWith('.app'))
          throw StateError('CRM запущена вне пакета приложения');
        installer = await Process.start(
          '/bin/bash',
          [script.path, '$pid', archive.path, app, work.path],
          workingDirectory: work.path,
          mode: ProcessStartMode.normal,
        );
      }
      var installerExited = false;
      installer.exitCode.then((_) => installerExited = true);
      final ready = File('${work.path}${Platform.pathSeparator}ready');
      for (
        var i = 0;
        i < 600 && !await ready.exists() && !installerExited;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (!await ready.exists()) {
        installer.kill();
        throw StateError(
          'Не удалось подготовить обновление. Журнал: ${work.path}${Platform.pathSeparator}update.log',
        );
      }
      exit(0);
    } catch (_) {
      if (mounted) setState(() => _updateProgress = null);
      rethrow;
    }
  }

  Future<void> _syncAllCrmData() async {
    if (currentRole != 'Владелец' ||
        syncEndpoint.isEmpty ||
        syncToken.isEmpty) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Выгрузить все данные CRM?'),
        content: const Text(
          'Текущие клиенты, сделки, склад, финансы, записи, услуги, заметки, база знаний и общие настройки сообщений будут сохранены на общем CRM-сервере. Строки таблиц «Август», «Основное» и «Расходы» также сохраняются на сервере, после чего CRM читает их с VPS. Выполняйте это с компьютера владельца с актуальными данными.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Выгрузить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final snapshots = <(String, String)>[
      ('Клиент', 'Полная выгрузка клиентов'),
      ('Товар', 'Полная выгрузка склада'),
      ('Поставка', 'Полная выгрузка поставок'),
      ('Товар на продажу', 'Полная выгрузка товаров'),
      ('Сделка', 'Полная выгрузка сделок'),
      ('Бухгалтерия', 'Полная выгрузка бухгалтерии'),
      ('Запись', 'Полная выгрузка записей'),
      ('Справочник услуг', 'Полная выгрузка услуг'),
      ('Рабочее пространство', 'Полная выгрузка заметок и планов'),
      ('База знаний', 'Полная выгрузка базы знаний'),
      ('Сообщения', 'Полная выгрузка общих сообщений'),
      ('Журнал CRM', 'Полная выгрузка журнала'),
    ];
    // Заказы хранит только VPS: Apps Script не принимает scope orders.
    if (_session != null) {
      snapshots.add(('Заказ', 'Полная выгрузка заказов'));
    }
    for (final snapshot in snapshots) {
      localChangeQueue.enqueue(
        entity: snapshot.$1,
        details: snapshot.$2,
        payload: _syncPayload(snapshot.$1),
      );
    }
    await _saveCrmData();
    await _syncPendingChanges();
    await _showMigrationCheck();
  }

  /// Сверка локальных данных с VPS после полной выгрузки. Сравниваются
  /// количества записей и строк таблиц, чтобы заметить неполный перенос.
  Future<void> _showMigrationCheck() async {
    WorkspaceSnapshot? snapshot;
    try {
      snapshot = await _serverRepository.readWorkspace(
        cancellation: _lifecycleCancellation,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось сверить перенос: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    if (snapshot == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сервер не вернул данные для сверки')),
      );
      return;
    }
    final workspace = snapshot.workspace;
    int count(String key) =>
        workspace[key] is List ? (workspace[key] as List).length : 0;
    final cloudKnowledge = workspace['knowledge'];
    final serverKnowledge =
        cloudKnowledge is List &&
            cloudKnowledge.any(
              (item) =>
                  item is Map &&
                  (item['content']?.toString().trim().isNotEmpty ?? false),
            )
        ? 1
        : 0;
    final server = <String, int>{
      'clients': count('clients'),
      'stockItems': count('stockItems'),
      'products': count('products'),
      'deliveries': count('deliveries'),
      if (workspace.containsKey('orders')) 'orders': count('orders'),
      'manualDeals': count('manualDeals'),
      'transactions': count('transactions'),
      'closedPeriods': count('closedPeriods'),
      'appointments': count('appointments'),
      'serviceCatalog': count('serviceCatalog'),
      'notes': count('notes'),
      'revenuePlans': count('revenuePlans'),
      'knowledge': serverKnowledge,
    };
    final local = <String, int>{
      'clients': clients.length,
      'stockItems': stockItems.length,
      'products': products.length,
      'deliveries': deliveries.length,
      if (workspace.containsKey('orders')) 'orders': orders.length,
      'manualDeals': manualDealRows.length,
      'transactions': businessTransactions.length,
      'closedPeriods': closedAccountingPeriods.length,
      'appointments': calendarEvents.length,
      'serviceCatalog': serviceCatalog.length,
      'notes': dashboardNotes.length,
      'revenuePlans': revenuePlans.length,
      'knowledge': knowledgeBase.trim().isEmpty ? 0 : 1,
    };
    for (final area in ['deals', 'finance']) {
      final keys = area == 'deals'
          ? {'deals': 'dealsSheet'}
          : {'accounting': 'accountingSheet', 'expenses': 'expensesSheet'};
      try {
        final history = await _serverRepository.readFinancialHistory(
          area: area,
        );
        for (final entry in keys.entries) {
          final rows = history[entry.key] ?? const <List<String>>[];
          local[entry.value] = switch (entry.key) {
            'deals' => syncedDealRows.length,
            'accounting' => accountingRows.length,
            _ => expenseSheetRows.length,
          };
          server[entry.value] = rows.length;
        }
      } catch (_) {
        for (final key in keys.values) {
          server[key] = -1;
        }
      }
    }
    if (!mounted) return;
    final report = buildMigrationReport(local: local, server: server);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: Text(
          report.isComplete ? 'Перенос проверен' : 'Есть расхождения',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                children: [
                  Expanded(child: Text('Раздел')),
                  SizedBox(
                    width: 90,
                    child: Text('Локально', textAlign: TextAlign.end),
                  ),
                  SizedBox(
                    width: 70,
                    child: Text('VPS', textAlign: TextAlign.end),
                  ),
                ],
              ),
              const Divider(),
              for (final section in report.sections)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(section.title)),
                      SizedBox(
                        width: 90,
                        child: Text(
                          '${section.local}',
                          textAlign: TextAlign.end,
                        ),
                      ),
                      SizedBox(
                        width: 70,
                        child: Text(
                          section.server < 0 ? '—' : '${section.server}',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: section.matches
                                ? Theme.of(dialogContext).colorScheme.primary
                                : Theme.of(dialogContext).colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Future<void> _setupAi() async {
    if (!canManageIntegrations) return;
    final endpoint = TextEditingController(text: aiSettings.baseUrl);
    final model = TextEditingController(text: aiSettings.model);
    final maxTokens = TextEditingController(
      text: aiSettings.maxTokens.toString(),
    );
    final temperature = TextEditingController(
      text: aiSettings.temperature.toString(),
    );
    final instruction = TextEditingController(
      text: aiSettings.systemInstruction,
    );
    final key = TextEditingController(text: aiApiKey);
    var enabled = aiSettings.enabled;
    var storeHistory = aiSettings.storeConversationText;
    var checkingConnection = false;
    String? connectionResult;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => DashboardAlertDialog(
          title: const Text('AI для тест-бота'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    value: enabled,
                    onChanged: (value) => refresh(() => enabled = value),
                    title: const Text('Использовать внешний AI'),
                  ),
                  TextField(
                    controller: endpoint,
                    decoration: const InputDecoration(
                      labelText: 'Base URL',
                      helperText: 'Codex Sale: https://codex.sale/v1',
                    ),
                    enabled: enabled,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: key,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'API-ключ (хранится в защищённом хранилище)',
                    ),
                    enabled: enabled,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: model,
                    decoration: const InputDecoration(
                      labelText: 'Модель',
                      hintText: 'gpt-5.4',
                    ),
                    enabled: enabled,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: !enabled || checkingConnection
                          ? null
                          : () async {
                              final parsedEndpoint = Uri.tryParse(
                                endpoint.text.trim(),
                              );
                              final enteredKey = key.text.trim();
                              if (parsedEndpoint == null ||
                                  parsedEndpoint.scheme != 'https' ||
                                  enteredKey.isEmpty) {
                                refresh(
                                  () => connectionResult =
                                      'Укажите HTTPS Base URL и API-ключ.',
                                );
                                return;
                              }
                              refresh(() {
                                checkingConnection = true;
                                connectionResult = null;
                              });
                              try {
                                final check =
                                    await OpenAiCompatibleProvider(
                                      apiKey: enteredKey,
                                      client: _apiClient,
                                    ).verifyConnection(
                                      settings: AiSettings(
                                        baseUrl: endpoint.text
                                            .trim()
                                            .replaceAll(RegExp(r'/+$'), ''),
                                        model: model.text.trim().isEmpty
                                            ? AiSettings.defaultModel
                                            : model.text.trim(),
                                      ),
                                    );
                                if (!context.mounted) return;
                                refresh(() {
                                  checkingConnection = false;
                                  connectionResult =
                                      check.availableModels.isEmpty
                                      ? 'Подключение успешно. Модель ${check.model} отвечает.'
                                      : 'Подключение успешно. Доступно моделей: ${check.availableModels.length}.';
                                });
                              } catch (error) {
                                if (!context.mounted) return;
                                refresh(() {
                                  checkingConnection = false;
                                  connectionResult =
                                      'Ошибка подключения: $error';
                                });
                              }
                            },
                      icon: checkingConnection
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.wifi_tethering, size: 18),
                      label: const Text('Проверить подключение'),
                    ),
                  ),
                  if (connectionResult != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        connectionResult!,
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              connectionResult!.startsWith(
                                'Подключение успешно',
                              )
                              ? Colors.greenAccent
                              : Colors.orangeAccent,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxTokens,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Лимит токенов',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: temperature,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Температура (0–1)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: instruction,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Системная инструкция',
                    ),
                  ),
                  SwitchListTile(
                    value: storeHistory,
                    onChanged: (value) => refresh(() => storeHistory = value),
                    title: const Text(
                      'Хранить текст тестовых диалогов локально',
                    ),
                  ),
                  const Text(
                    'Ключ не отправляется в CSV, резервную копию или журналы.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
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
    if (saved == true) {
      final parsedEndpoint = Uri.tryParse(endpoint.text.trim());
      if (enabled &&
          (parsedEndpoint == null ||
              parsedEndpoint.scheme != 'https' ||
              key.text.trim().isEmpty)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Для внешнего AI укажите HTTPS endpoint и API-ключ',
              ),
            ),
          );
        }
      } else {
        aiSettings = AiSettings(
          enabled: enabled,
          baseUrl: endpoint.text.trim().replaceAll(RegExp(r'/+$'), ''),
          model: model.text.trim().isEmpty
              ? AiSettings.defaultModel
              : model.text.trim(),
          maxTokens: _num(maxTokens.text).round().clamp(64, 2000),
          temperature: _num(temperature.text).clamp(0, 1),
          systemInstruction: instruction.text.trim(),
          storeConversationText: storeHistory,
        );
        aiApiKey = enabled ? key.text.trim() : '';
        await prefs.setString('ai_settings', aiSettings.encode());
        if (aiApiKey.isNotEmpty) {
          await secretStore.write('ai_api_key', aiApiKey);
        } else {
          await secretStore.delete('ai_api_key');
        }
        if (!storeHistory) await prefs.remove('bot_test_conversations');
        if (mounted) setState(() {});
        if (enabled && aiApiKey.trim().isNotEmpty && avitoCalls.isNotEmpty) {
          unawaited(_autoProcessAvitoCalls());
        }
      }
    }
    for (final controller in [
      endpoint,
      model,
      maxTokens,
      temperature,
      instruction,
      key,
    ]) {
      controller.dispose();
    }
  }

  Future<void> _showKnowledgeBaseVersions() async {
    await showDialog<void>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('История базы знаний'),
        content: SizedBox(
          width: 680,
          height: 440,
          child: knowledgeVersions.isEmpty
              ? const Center(child: Text('Версий пока нет'))
              : ListView.builder(
                  itemCount: knowledgeVersions.length,
                  itemBuilder: (context, index) {
                    final version = knowledgeVersions.reversed.elementAt(index);
                    return ListTile(
                      title: Text('${version.source} • ${version.createdAt}'),
                      subtitle: Text(
                        version.comment.isEmpty
                            ? version.content.replaceAll('\n', ' ').trim()
                            : version.comment,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: TextButton(
                        child: const Text('Открыть'),
                        onPressed: () async {
                          final restore = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => DashboardAlertDialog(
                              title: const Text('Версия базы знаний'),
                              content: SingleChildScrollView(
                                child: SelectableText(version.content),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog, false),
                                  child: const Text('Закрыть'),
                                ),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(dialog, true),
                                  child: const Text('Восстановить'),
                                ),
                              ],
                            ),
                          );
                          if (restore == true) {
                            knowledgeBase = version.content;
                            await _saveKnowledgeBase(
                              source: 'восстановление версии',
                              comment: version.createdAt,
                            );
                            if (context.mounted) Navigator.pop(context);
                            if (mounted) setState(() {});
                          }
                        },
                      ),
                    );
                  },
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

  Future<void> _manageQuickReplies() async {
    if (!_canEdit('messages')) return;
    await showDialog<void>(
      context: context,
      builder: (_) => QuickRepliesDialog(
        templates: quickReplyTemplates,
        onSave: (templates) async {
          quickReplyTemplates
            ..clear()
            ..addAll(templates);
          await _saveMessageMeta();
        },
      ),
    );
  }
}
