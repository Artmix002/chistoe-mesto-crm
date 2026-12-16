// The state owns setState; these extensions organise its existing methods.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAvitoProducts on _DashboardState {
  Future<String> _avitoAccessToken() async {
    final clientId = await secretStore.read('avito_client_id') ?? '';
    final clientSecret = await secretStore.read('avito_client_secret') ?? '';
    if (clientId.isEmpty || clientSecret.isEmpty) {
      throw StateError('Сначала заполните ключи Авито в настройках');
    }
    final response = await http
        .post(
          Uri.parse('https://api.avito.ru/token'),
          headers: const {'content-type': 'application/x-www-form-urlencoded'},
          body: {
            'grant_type': 'client_credentials',
            'client_id': clientId,
            'client_secret': clientSecret,
          },
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw StateError('Не удалось получить токен: ${response.statusCode}');
    }
    final token = (jsonDecode(response.body) as Map)['access_token'];
    if (token == null) throw StateError('В ответе Авито нет токена');
    return '$token';
  }

  Future<String> _avitoUserId() async {
    final clientId = await secretStore.read('avito_client_id') ?? '';
    final raw = await secretStore.read('avito_accounts');
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            if ('${item['clientId'] ?? ''}' == clientId) {
              final userId = '${item['userId'] ?? ''}';
              if (userId.isNotEmpty) return userId;
            }
          }
        }
      } catch (_) {}
    }
    final stored = await secretStore.read('avito_user_id') ?? '';
    if (stored.isNotEmpty) return stored;
    throw StateError('Не найден ID профиля Авито');
  }

  Future<double?> _avitoPagePrice(String url) async {
    const js =
        r'''(()=>{const p=document.querySelector('[data-marker="item-view/item-price"]');return p?p.innerText.trim():''})()''';
    final encoded = base64Encode(utf8.encode(js));
    final script =
        '''
tell application "Safari"
  launch
  make new document with properties {URL:"$url"}
  set w to front window
  set miniaturized of w to true
  delay 4
  set t to current tab of w
  set r to do JavaScript "eval(atob('$encoded'))" in t
  close w
  return r
end tell
''';
    final result = await Process.run('osascript', [
      '-e',
      script,
    ]).timeout(const Duration(seconds: 40));
    if (result.exitCode != 0) return null;
    return _excelNumber(result.stdout.toString());
  }

  Future<void> _refreshAvitoRealPrices() async {
    final targets = products
        .where((p) => p.marketplaceUrl.contains('avito.ru'))
        .toList();
    if (targets.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет товаров со ссылками на Авито')),
        );
      }
      return;
    }
    final progress = ValueNotifier<double>(0);
    final status = ValueNotifier<String>('Открываю объявления…');
    var cancelled = false;
    BuildContext? dialogContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          dialogContext = ctx;
          return DashboardAlertDialog(
            title: const Text('Реальные цены Авито'),
            content: SizedBox(
              width: 420,
              child: AnimatedBuilder(
                animation: Listenable.merge([progress, status]),
                builder: (_, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(value: progress.value),
                    const SizedBox(height: 10),
                    Text(
                      '${(progress.value * 100).round()}%',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(status.value, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => cancelled = true,
                child: const Text('Остановить'),
              ),
            ],
          );
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    var updated = 0;
    var failed = 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var index = 0; index < targets.length; index++) {
      if (cancelled) break;
      final product = targets[index];
      status.value = '${product.sku} · ${index + 1} из ${targets.length}';
      final price = await _avitoPagePrice(product.marketplaceUrl);
      if (price != null && price > 0) {
        product
          ..marketplacePrice = price
          ..myPriceOverride = price
          ..updatedAt = now;
        updated++;
      } else {
        failed++;
      }
      progress.value = (index + 1) / targets.length;
    }
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Реальные цены Авито');
    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Цены обновлены: $updated, не удалось: $failed'
          '${cancelled ? ' (остановлено)' : ''}',
        ),
      ),
    );
  }

  Future<void> _refreshAvitoStats() => _showAvitoInventory(initialTab: 1);

  Future<void> _showAvitoInventory({int initialTab = 0}) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Войдите в CRM для обмена с Авито')),
      );
      return;
    }
    final account = _activeAvitoAccount;
    final userId = '${account?['userId'] ?? ''}';
    final accountKey = '${account?['key'] ?? ''}';
    await showDialog<void>(
      context: context,
      builder: (_) => AvitoInventoryDialog(
        profileName: '${account?['name'] ?? 'Профиль не выбран'}',
        userId: userId,
        initialTab: initialTab,
        load: () => service.avitoSyncStatus(session.token),
        connect: currentRole == 'Владелец' || currentRole == 'Администратор'
            ? () async {
                await _loadSecureAvitoAccounts();
                final selected = avitoAccounts
                    .where((a) => '${a['key']}' == accountKey)
                    .firstOrNull;
                var id = '${selected?['clientId'] ?? ''}';
                var secret = '${selected?['clientSecret'] ?? ''}';
                // Older settings stored a standalone pair. The server verifies
                // its owner against this profile before accepting those keys.
                if (id.isEmpty || secret.isEmpty) {
                  id = await secretStore.read('avito_client_id') ?? '';
                  secret = await secretStore.read('avito_client_secret') ?? '';
                }
                if (id.isEmpty || secret.isEmpty || userId.isEmpty) {
                  throw StateError(
                    'В настройках выбранного профиля Авито отсутствуют ключи API или ID. Ключи другого профиля использовать нельзя.',
                  );
                }
                await service.avitoSyncConfigure(
                  session.token,
                  clientId: id,
                  clientSecret: secret,
                  userId: userId,
                );
              }
            : null,
      ),
    );
  }

  /// Диалог «Параметры категорий Авито»: показывает состояние справочника и
  /// позволяет обновить его с VPS. Открывается из меню «Авито» на странице
  /// товаров, чтобы не искать кнопку внутри настроек.
  Future<void> _showAvitoCatalogDialog() async {
    var busy = false;
    String progressText = '';
    double? progressValue;
    Timer? poll;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final catalog = avitoCatalogData;
          final updatedAt = prefs.getInt('crm_avito_catalog_at') ?? 0;
          return DashboardAlertDialog(
            width: 620,
            title: const Text('Параметры категорий Авито'),
            content: SizedBox(
              width: 580,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CRM показывает поля, которые нужно заполнить для '
                    'публикации товара в выбранной категории Авито, и передаёт '
                    'их в фид автозагрузки как <Params>.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    catalog == null
                        ? 'Справочник ещё не загружен.'
                        : 'Загружено категорий: ${catalog.categories.length}, '
                              'наборов полей: ${catalog.fields.length}'
                              '${updatedAt > 0 ? '\nОбновлён: ${DateTime.fromMillisecondsSinceEpoch(updatedAt)}' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_session == null) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Нужен вход на общий CRM-сервер и права владельца.',
                      style: TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: preloadingTree || _session == null
                            ? null
                            : _preloadAvitoTree,
                        icon: const Icon(
                          Icons.download_for_offline_outlined,
                          size: 18,
                        ),
                        label: const Text('Скачать дерево в кэш'),
                      ),
                      const SizedBox(width: 10),
                      if (preloadingTree)
                        Expanded(
                          child: Text(
                            'Скачано $preloadDone из $preloadTotal узлов',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  if (busy) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: progressValue),
                    const SizedBox(height: 8),
                    Text(progressText, style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    const Text(
                      'Окно можно не закрывать: ход загрузки обновляется '
                      'автоматически.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Закрыть'),
              ),
              if (avitoCatalogErrors > 0 && !busy && _session != null)
                OutlinedButton.icon(
                  onPressed: () async {
                    final service = _authService;
                    final session = _session;
                    setDialogState(() {
                      busy = true;
                      progressValue = null;
                      progressText = 'Повторяю незагруженные категории…';
                    });
                    poll?.cancel();
                    poll = Timer.periodic(const Duration(milliseconds: 1200), (
                      _,
                    ) async {
                      if (service == null || session == null) return;
                      try {
                        final p = await service.avitoCatalogProgress(
                          session.token,
                        );
                        if (!dialogContext.mounted) return;
                        final stage = '${p['stage'] ?? ''}';
                        final total = (p['total'] as num?)?.toInt() ?? 0;
                        final done = (p['done'] as num?)?.toInt() ?? 0;
                        final errors = (p['errors'] as num?)?.toInt() ?? 0;
                        setDialogState(() {
                          progressValue = total > 0 ? done / total : null;
                          progressText = switch (stage) {
                            'fields' =>
                              'Повтор: $done из $total · ошибок $errors',
                            'saving' => 'Сохраняю…',
                            'done' => 'Готово',
                            _ => progressText,
                          };
                        });
                      } catch (_) {}
                    });
                    await _syncAvitoCatalogFromVps(onlyFailed: true);
                    poll?.cancel();
                    poll = null;
                    if (!dialogContext.mounted) return;
                    setDialogState(() {
                      busy = false;
                      progressValue = null;
                      progressText = '';
                    });
                  },
                  icon: const Icon(Icons.replay, size: 18),
                  label: Text('Повторить ошибки ($avitoCatalogErrors)'),
                ),
              FilledButton.icon(
                onPressed: busy || _session == null
                    ? null
                    : () async {
                        final service = _authService;
                        final session = _session;
                        setDialogState(() {
                          busy = true;
                          progressValue = null;
                          progressText = 'Запускаю загрузку…';
                        });
                        poll?.cancel();
                        poll = Timer.periodic(const Duration(milliseconds: 1200), (
                          _,
                        ) async {
                          if (service == null || session == null) return;
                          try {
                            final p = await service.avitoCatalogProgress(
                              session.token,
                            );
                            if (!dialogContext.mounted) return;
                            final stage = '${p['stage'] ?? ''}';
                            final total = (p['total'] as num?)?.toInt() ?? 0;
                            final done = (p['done'] as num?)?.toInt() ?? 0;
                            final errors = (p['errors'] as num?)?.toInt() ?? 0;
                            final current = '${p['current'] ?? ''}';
                            final startedAt =
                                (p['startedAt'] as num?)?.toInt() ?? 0;
                            var eta = '';
                            if (done > 0 && total > done && startedAt > 0) {
                              final elapsed =
                                  DateTime.now().millisecondsSinceEpoch -
                                  startedAt;
                              final left =
                                  ((total - done) * (elapsed / done) / 1000)
                                      .round();
                              eta = ' · осталось ~$left с';
                            }
                            setDialogState(() {
                              progressValue = total > 0 ? done / total : null;
                              progressText = switch (stage) {
                                'token' => 'Получаю токен Авито…',
                                'tree' => 'Читаю дерево категорий…',
                                'fields' =>
                                  'Обработано $done из $total'
                                      '${current.isNotEmpty ? ' · $current' : ''}'
                                      '$eta'
                                      '${errors > 0 ? ' · ошибок $errors' : ''}',
                                'saving' => 'Сохраняю справочник…',
                                'done' => 'Готово',
                                'error' => 'Ошибка: ${p['message'] ?? ''}',
                                _ => progressText,
                              };
                            });
                          } catch (_) {
                            // Сетевые сбои опроса не мешают самой загрузке.
                          }
                        });
                        await _syncAvitoCatalogFromVps();
                        poll?.cancel();
                        poll = null;
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          busy = false;
                          progressValue = null;
                          progressText = '';
                        });
                      },
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('Обновить каталог'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      poll?.cancel();
      poll = null;
    });
  }

  Future<void> _showAvitoSettings() async {
    final uiContext = context;
    await _loadSecureAvitoAccounts();
    final account = _activeAvitoAccount;
    final expectedUserId = '${account?['userId'] ?? ''}';
    var clientId = '${account?['clientId'] ?? ''}';
    var clientSecret = '${account?['clientSecret'] ?? ''}';
    if (clientId.isEmpty || clientSecret.isEmpty) {
      clientId = await secretStore.read('avito_client_id') ?? '';
      clientSecret = await secretStore.read('avito_client_secret') ?? '';
    }
    final idController = TextEditingController(text: clientId);
    final secretController = TextEditingController(text: clientSecret);
    var status = '';
    var testing = false;
    Future<void> verifyProfile() async {
      if (account == null || expectedUserId.isEmpty) {
        throw StateError('Выберите профиль Авито с ID пользователя');
      }
      final tokenResponse = await http
          .post(
            Uri.parse('https://api.avito.ru/token'),
            body: {
              'grant_type': 'client_credentials',
              'client_id': idController.text.trim(),
              'client_secret': secretController.text.trim(),
            },
          )
          .timeout(const Duration(seconds: 20));
      if (tokenResponse.statusCode != 200) {
        throw StateError(
          'Авито не выдал токен: HTTP ${tokenResponse.statusCode}',
        );
      }
      final token = (jsonDecode(tokenResponse.body) as Map)['access_token'];
      if (token is! String || token.isEmpty) {
        throw StateError('Авито не вернул токен');
      }
      final profileResponse = await http
          .get(
            Uri.parse('https://api.avito.ru/core/v1/accounts/self'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      if (profileResponse.statusCode != 200) {
        throw StateError(
          'Не удалось проверить профиль: HTTP ${profileResponse.statusCode}',
        );
      }
      final actualId =
          '${(jsonDecode(profileResponse.body) as Map)['id'] ?? ''}';
      if (actualId != expectedUserId) {
        throw StateError(
          'Ключ принадлежит профилю $actualId, выбран ${account['name']} ($expectedUserId). Выберите соответствующий профиль.',
        );
      }
    }

    if (!uiContext.mounted) return;
    await showDialog<void>(
      context: uiContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => DashboardAlertDialog(
          title: Text(
            'Настройки Авито · ${account?['name'] ?? 'Профиль не выбран'}',
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ключи API из личного кабинета разработчика Авито: '
                  '«Мои приложения» → Client ID и Client Secret.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Для заказов нужна «Авито Доставка для бизнеса»: '
                  'реквизиты компании и подключённый тариф.',
                  style: TextStyle(fontSize: 12, color: Colors.orange),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idController,
                  decoration: const InputDecoration(labelText: 'Client ID'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: secretController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Client Secret'),
                ),
                const SizedBox(height: 16),
                if (status.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(status, style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
            TextButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDialogState(() {
                        testing = true;
                        status = 'Проверяю подключение…';
                      });
                      try {
                        await verifyProfile();
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          testing = false;
                          status =
                              'Подключение к ${account?['name']} подтверждено. Нажмите «Сохранить», чтобы подключить сервер.';
                        });
                      } catch (error) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          testing = false;
                          status = 'Ошибка: $error';
                        });
                      }
                    },
              child: const Text('Проверить'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDialogState(() {
                        testing = true;
                        status = 'Проверяю профиль и сохраняю ключи…';
                      });
                      try {
                        await verifyProfile();
                        account!['clientId'] = idController.text.trim();
                        account['clientSecret'] = secretController.text.trim();
                        await _saveAvitoAccounts();
                        final service = _authService;
                        final session = _session;
                        if (service != null &&
                            session != null &&
                            (currentRole == 'Владелец' ||
                                currentRole == 'Администратор')) {
                          await service.avitoSyncConfigure(
                            session.token,
                            clientId: idController.text.trim(),
                            clientSecret: secretController.text.trim(),
                            userId: expectedUserId,
                          );
                          status =
                              'Ключи сохранены для ${account['name']}. Сервер подключён; остатки и расходы загружаются.';
                        } else {
                          status =
                              'Ключи профиля сохранены на этом компьютере. Для подключения сервера войдите как владелец или администратор.';
                        }
                      } catch (error) {
                        status = 'Не удалось завершить подключение: $error';
                      }
                      if (!dialogContext.mounted) return;
                      setDialogState(() => testing = false);
                    },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    idController.dispose();
    secretController.dispose();
  }

  String _avitoIdFromUrl(String url) {
    return avitoListingId(url);
  }

  void _fillAvitoItemIds() {
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    for (final product in products) {
      if (product.avitoItemId.isNotEmpty) continue;
      if (product.marketplaceUrl.isEmpty) continue;
      final id = _avitoIdFromUrl(product.marketplaceUrl);
      if (id.isEmpty) continue;
      product
        ..avitoItemId = id
        ..marketplace = product.marketplace.isEmpty
            ? 'avito'
            : product.marketplace
        ..updatedAt = now;
      changed = true;
    }
    if (changed) {
      localChangeQueue.enqueue(
        entity: 'Товар на продажу',
        details: 'Привязка объявлений Авито по ID',
        payload: _syncPayload('Товар на продажу'),
      );
      unawaited(
        prefs.setString(
          'crm_products',
          jsonEncode(products.map((p) => p.toJson()).toList()),
        ),
      );
    }
  }

  Future<void> _syncWithAvito() async {
    if (!Platform.isMacOS) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Синхронизация с Авито доступна на macOS'),
          ),
        );
      }
      return;
    }
    final service = _authService;
    final session = _session;
    if (service == null || session == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Войдите в CRM, чтобы синхронизировать Авито'),
          ),
        );
      }
      return;
    }
    BuildContext? progressContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          progressContext = ctx;
          return const DashboardAlertDialog(
            title: Text('Синхронизация с Авито'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 14),
                Text(
                  'Собираю объявления и обновляю товары.\n'
                  'Это может занять несколько минут.',
                ),
              ],
            ),
          );
        },
      ),
    );
    try {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final script = File('${Directory.systemTemp.path}/crm_avito_sync.py');
      await script.writeAsString(avitoSyncScript);
      final result = await Process.run('/usr/bin/python3', [
        script.path,
      ]).timeout(const Duration(minutes: 20));
      if (result.exitCode != 0) {
        throw StateError(CrmLogger.redact(result.stderr.toString().trim()));
      }
      final decoded = jsonDecode(result.stdout.toString());
      if (decoded is! List) throw StateError('Авито вернул неожиданный ответ');
      var matched = 0;
      var photos = 0;
      final missing = <String>[];
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final raw in decoded.whereType<Map>()) {
        final item = Map<String, dynamic>.from(raw);
        final article = normalizeSku((item['article'] ?? '').toString());
        final url = (item['url'] ?? '').toString();
        if (article.isEmpty || url.isEmpty) continue;
        Product? target;
        for (final product in products) {
          if (product.sku == article) {
            target = product;
            break;
          }
        }
        if (target == null) {
          missing.add(article);
          continue;
        }
        target
          ..marketplace = 'avito'
          ..marketplaceUrl = url
          ..avitoItemId = _avitoIdFromUrl(url)
          ..marketplacePrice =
              _excelNumber((item['price'] ?? '').toString()) ?? 0
          ..myPriceOverride = null
          ..updatedAt = now;
        matched++;
        if (target.photos.isEmpty) {
          final images = (item['imgs'] as List? ?? const [])
              .whereType<String>()
              .take(3);
          final uploaded = <String>[];
          for (final image in images) {
            try {
              final response = await http
                  .get(
                    Uri.parse(image),
                    headers: const {'user-agent': 'Mozilla/5.0'},
                  )
                  .timeout(const Duration(seconds: 15));
              if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
                uploaded.add(
                  await service.uploadPhoto(session.token, response.bodyBytes),
                );
              }
            } catch (_) {}
          }
          if (uploaded.isNotEmpty) {
            target.photos = uploaded;
            photos++;
          }
        }
      }
      setState(() {});
      await _saveCrmData();
      _enqueueCloudSnapshot('Товар на продажу', 'Синхронизация с Авито');
      if (progressContext != null && progressContext!.mounted) {
        Navigator.of(progressContext!).pop();
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => DashboardAlertDialog(
          title: const Text('Синхронизация завершена'),
          content: Text(
            'Объявлений: ${decoded.length}\n'
            'Сопоставлено товаров: $matched\n'
            'Загружено фото: $photos\n'
            'Не найдено по артикулу: ${missing.length}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (progressContext != null && progressContext!.mounted) {
        Navigator.of(progressContext!).pop();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Ошибка синхронизации: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
    }
  }
}
