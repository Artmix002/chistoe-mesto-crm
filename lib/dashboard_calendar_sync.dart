// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardCalendarSync on _DashboardState {
  Future<void> _connectCalendar() async {
    if (!canManageIntegrations) return;
    if (!AppConfig.googleClientIdConfigured) {
      const message =
          'Не задан GOOGLE_CLIENT_ID. Соберите приложение с OAuth Client ID из Google Cloud Console.';
      if (mounted) {
        setState(() => calendarStatus = message);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(message)));
      }
      CrmLogger.error(message, name: 'crm.calendar');
      return;
    }
    if (mounted) {
      setState(() {
        calendarStatus = 'Запускаю безопасный локальный приём ответа Google…';
        calendarLoading = true;
      });
    }
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirect = 'http://127.0.0.1:${server.port}/';
      final verifier = generatePkceCodeVerifier();
      final state = generateOAuthState();
      final auth = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': AppConfig.googleClientId,
        'redirect_uri': redirect,
        'response_type': 'code',
        'scope': 'https://www.googleapis.com/auth/calendar',
        'access_type': 'offline',
        'prompt': 'consent',
        'code_challenge': pkceCodeChallenge(verifier),
        'code_challenge_method': 'S256',
        'state': state,
      });
      final opened = await launchUrl(
        auth,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        if (Platform.isWindows) {
          await Process.run('cmd', ['/c', 'start', '', auth.toString()]);
        } else {
          await Process.run('open', [auth.toString()]);
        }
      }
      if (mounted) {
        setState(
          () => calendarStatus =
              'Подтвердите доступ в браузере. После этого CRM завершит подключение сама…',
        );
      }
      final req = await server.first.timeout(const Duration(minutes: 3));
      final code = req.uri.queryParameters['code'];
      final returnedState = req.uri.queryParameters['state'];
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.html;
      req.response.write('<h2>Готово. Вернитесь в CRM.</h2>');
      await req.response.close();
      await server.close();
      if (code == null) throw Exception('no code');
      if (returnedState != state) throw Exception('invalid oauth state');
      final token = await _apiClient.post(
        Uri.parse('https://oauth2.googleapis.com/token'),
        body: {
          'code': code,
          'client_id': AppConfig.googleClientId,
          'redirect_uri': redirect,
          'grant_type': 'authorization_code',
          'code_verifier': verifier,
          if (calendarClientSecret.trim().isNotEmpty)
            'client_secret': calendarClientSecret.trim(),
        },
      );
      if (token.statusCode != 200) {
        throw Exception('Google OAuth: ${_oauthErrorText(token)}');
      }
      final tokenData = jsonDecode(token.body) as Map<String, dynamic>;
      final access = tokenData['access_token'] as String;
      final refresh = tokenData['refresh_token']?.toString();
      calendarAccessToken = access;
      await secretStore.write('calendar_access_token', access);
      await prefs.remove('calendar_access_token');
      if (refresh != null && refresh.isNotEmpty) {
        calendarRefreshToken = refresh;
        await secretStore.write('calendar_refresh_token', refresh);
        await prefs.remove('calendar_refresh_token');
      }
      if (mounted) {
        setState(() {
          calendarConnected = true;
          calendarStatus = 'Календарь подключён. Загружаю записи…';
          dataSources = {...dataSources, 'appointments': 'google_calendar'};
        });
      }
      // OAuth выполняет только владелец, после чего токены остаются на
      // Apps Script. Остальные устройства получают общий источник календаря
      // из серверной конфигурации и не подключают Google по отдельности.
      await _migrateLocalConfiguration(clearLocalSecrets: false, silent: true);
      await _loadCalendarList();
      await _loadCalendarEvents();
      _audit('Подключена интеграция', 'Интеграция', 'Google Календарь');
    } catch (e) {
      final safeError = explainGoogleOAuthError(
        CrmLogger.redact(e.toString().replaceFirst('Exception: ', '')),
      );
      CrmLogger.error(
        'Calendar OAuth failed: $safeError',
        name: 'crm.calendar',
      );
      await server?.close();
      if (mounted) {
        setState(() => calendarStatus = 'Подключение не завершено: $safeError');
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Календарь: $safeError')));
      }
    } finally {
      if (mounted) setState(() => calendarLoading = false);
    }
  }

  String _oauthErrorText(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map) {
        final error = data['error']?.toString();
        final description = data['error_description']?.toString();
        if (error != null && description != null && description.isNotEmpty) {
          return '$error — $description';
        }
        if (error != null && error.isNotEmpty) return error;
      }
    } catch (_) {}
    return 'HTTP ${response.statusCode}';
  }

  Future<void> _configureCalendarClientSecret() async {
    if (!canManageIntegrations) return;
    final controller = TextEditingController();
    try {
      final value = await showDialog<String?>(
        context: context,
        builder: (dialogContext) => DashboardAlertDialog(
          title: const Text('Client secret Google OAuth'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Вставьте client secret из карточки OAuth-клиента Google. Секрет будет сохранён только в защищённом хранилище системы и не попадёт в исходный код или логи.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Client secret',
                    prefixIcon: Icon(Icons.key_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (calendarClientSecret.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, ''),
                child: const Text('Удалить сохранённый'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      );
      if (value == null) return;
      final secret = value.trim();
      try {
        if (secret.isEmpty) {
          await secretStore.delete('calendar_client_secret');
          final stored = await secretStore.read('calendar_client_secret');
          if (stored != null && stored.isNotEmpty) {
            throw StateError(
              'Защищённое хранилище не подтвердило удаление client secret',
            );
          }
        } else {
          await secretStore.write('calendar_client_secret', secret);
          final stored = await secretStore.read('calendar_client_secret');
          if (stored != secret) {
            throw StateError(
              'Защищённое хранилище не подтвердило сохранение client secret',
            );
          }
        }
      } catch (error) {
        CrmLogger.error(
          'Не удалось сохранить client secret в защищённом хранилище',
          error: error,
          name: 'crm.security',
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: Text(
              'Не удалось сохранить client secret в защищённом хранилище: $error',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      setState(() => calendarClientSecret = secret);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            secret.isEmpty
                ? 'Client secret удалён из защищённого хранилища'
                : 'Client secret сохранён в защищённом хранилище',
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<bool> _refreshCalendarAccessToken() async {
    final refresh = calendarRefreshToken;
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final response = await _apiClient.post(
        Uri.parse('https://oauth2.googleapis.com/token'),
        body: {
          'client_id': AppConfig.googleClientId,
          'refresh_token': refresh,
          'grant_type': 'refresh_token',
          if (calendarClientSecret.trim().isNotEmpty)
            'client_secret': calendarClientSecret.trim(),
        },
      );
      if (response.statusCode != 200) return false;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final access = data['access_token']?.toString();
      if (access == null || access.isEmpty) return false;
      calendarAccessToken = access;
      await secretStore.write('calendar_access_token', access);
      await prefs.remove('calendar_access_token');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadCalendarList() async {
    if (_usesServerCalendarProxy) {
      try {
        final payload = await _proxyIntegration('calendar.list', const {});
        final items = payload['items'] as List? ?? const [];
        if (mounted) {
          setState(
            () => availableCalendars = items
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList(),
          );
        }
      } catch (_) {}
      return;
    }
    final access = calendarAccessToken;
    if (access == null) return;
    try {
      var res = await _apiClient.get(
        Uri.parse(
          'https://www.googleapis.com/calendar/v3/users/me/calendarList',
        ),
        headers: {'Authorization': 'Bearer $access'},
      );
      if (res.statusCode == 401 && await _refreshCalendarAccessToken()) {
        res = await _apiClient.get(
          Uri.parse(
            'https://www.googleapis.com/calendar/v3/users/me/calendarList',
          ),
          headers: {'Authorization': 'Bearer $calendarAccessToken'},
        );
      }
      if (res.statusCode != 200) return;
      final items = (jsonDecode(res.body)['items'] as List? ?? []).cast<Map>();
      if (mounted) {
        setState(
          () => availableCalendars = items
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
        );
      }
    } catch (_) {}
  }

  Future<void> _chooseCalendar() async {
    if (!canManageIntegrations) return;
    if (availableCalendars.isEmpty) await _loadCalendarList();
    if (!mounted) return;
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => DashboardAlertDialog(
        title: const Text('Выберите календарь'),
        content: SizedBox(
          width: 460,
          height: 360,
          child: ListView(
            children: [
              for (final c in availableCalendars)
                ListTile(
                  selected: c['id'].toString() == calendarId,
                  leading: Icon(
                    c['id'].toString() == calendarId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  onTap: () => Navigator.pop(ctx, c),
                  title: Text(c['summary']?.toString() ?? 'Без названия'),
                  subtitle: Text(
                    c['primary'] == true
                        ? 'Основной календарь'
                        : c['id']?.toString() ?? '',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
        ],
      ),
    );
    if (selected == null) return;
    calendarId = selected['id'].toString();
    calendarName = selected['summary']?.toString() ?? 'Календарь';
    await prefs.setString('calendar_id', calendarId);
    await prefs.setString('calendar_name', calendarName);
    await _migrateLocalConfiguration(clearLocalSecrets: false, silent: true);
    if (mounted) {
      setState(() => calendarStatus = 'Выбран календарь: $calendarName');
    }
    await _loadCalendarEvents();
  }

  Future<void> _loadCalendarEvents() async {
    if (!_usesGoogleCalendar) return;
    if (mounted) setState(() => calendarLoading = true);
    try {
      final start = DateTime.now()
          .subtract(const Duration(days: 1))
          .toUtc()
          .toIso8601String();
      List<dynamic> items;
      if (_usesServerCalendarProxy) {
        final payload = await _proxyIntegration('calendar.read', {
          'timeMin': start,
          'maxResults': 250,
        });
        items = payload['items'] as List? ?? const [];
      } else {
        final access = calendarAccessToken;
        if (access == null) return;
        final uri = Uri.parse(
          'https://www.googleapis.com/calendar/v3/calendars/${Uri.encodeComponent(calendarId)}/events?maxResults=250&singleEvents=true&orderBy=startTime&timeMin=${Uri.encodeQueryComponent(start)}',
        );
        var res = await _apiClient.get(
          uri,
          headers: {'Authorization': 'Bearer $access'},
        );
        if (res.statusCode == 401 && await _refreshCalendarAccessToken()) {
          res = await _apiClient.get(
            uri,
            headers: {'Authorization': 'Bearer $calendarAccessToken'},
          );
        }
        if (res.statusCode == 401) {
          if (mounted) {
            setState(() {
              calendarConnected = false;
              calendarStatus =
                  'Срок доступа закончился. Подключите календарь снова.';
            });
          }
          return;
        }
        if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        items = decoded['items'] as List? ?? const [];
      }
      final loadedEvents = items
          .whereType<Map>()
          .map((event) => Map<String, dynamic>.from(event))
          .toList();
      final loadedIds = loadedEvents
          .map((event) => event['id']?.toString())
          .whereType<String>()
          .toSet();
      final previouslyLoadedIds = calendarEvents
          .map((event) => event['id']?.toString())
          .whereType<String>()
          .toSet();
      final removedVkAppointmentIds = _crmDataLoaded
          ? _vkAppointmentMessageIds.keys
                .where(
                  (eventId) =>
                      previouslyLoadedIds.contains(eventId) &&
                      !loadedIds.contains(eventId),
                )
                .toList(growable: false)
          : const <String>[];
      if (mounted) {
        setState(() {
          calendarEvents = loadedEvents;
          calendarConnected = true;
          calendarStatus =
              'Календарь подключён. Записей: ${loadedEvents.length}';
        });
      }
      await prefs.setString(
        'calendar_events_cache',
        jsonEncode(calendarEvents),
      );
      await _recordIncomingAppointments(calendarEvents);
      if (removedVkAppointmentIds.isNotEmpty) {
        for (final eventId in removedVkAppointmentIds) {
          await _removeVkAppointmentMessage(eventId);
        }
        await _sendVkAppointmentsSummary();
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => calendarStatus = _usesServerCalendarProxy
              ? 'Не удалось загрузить записи через CRM-сервер: ${_safeAuthError(error)}'
              : 'Не удалось загрузить записи календаря.',
        );
      }
    } finally {
      if (mounted) setState(() => calendarLoading = false);
    }
  }

  String _eventTime(Map<String, dynamic> e) {
    final start = (e['start'] as Map?) ?? {};
    final value = (start['dateTime'] ?? start['date'] ?? '').toString();
    if (DateTime.tryParse(value) == null) return value;
    final moscow = _googleToMoscow(value, DateTime.now());
    return '${moscow.day.toString().padLeft(2, '0')}.${moscow.month.toString().padLeft(2, '0')}.${moscow.year} ${moscow.hour.toString().padLeft(2, '0')}:${moscow.minute.toString().padLeft(2, '0')}';
  }

  DateTime? _eventStart(Map<String, dynamic> e) {
    final raw =
        ((e['start'] as Map?)?['dateTime'] ?? (e['start'] as Map?)?['date'])
            ?.toString();
    if (raw == null || raw.isEmpty) return null;
    return _googleToMoscow(raw, DateTime.now());
  }

  DateTime? _eventEnd(Map<String, dynamic> e) {
    final raw = ((e['end'] as Map?)?['dateTime'] ?? (e['end'] as Map?)?['date'])
        ?.toString();
    if (raw == null || raw.isEmpty) return null;
    return _googleToMoscow(raw, DateTime.now());
  }

  CalendarConflictKind? _calendarConflict(
    DateTime start,
    DateTime end, {
    String? ignoreId,
    String performer = '',
    String vehicleId = '',
    String vehicle = '',
  }) => findCalendarResourceConflict(
    calendarEvents,
    start,
    end,
    ignoreId: ignoreId,
    performer: performer,
    vehicleId: vehicleId,
    vehicle: vehicle,
  );

  String _calendarConflictText(CalendarConflictKind kind) => switch (kind) {
    CalendarConflictKind.performer => 'Этот мастер уже занят в указанное время',
    CalendarConflictKind.vehicle =>
      'Этот автомобиль уже записан на указанное время',
    CalendarConflictKind.time =>
      'Есть пересекающаяся старая запись без мастера или автомобиля',
  };

  String _candidateVehicleId({
    required String name,
    required String phone,
    required String car,
  }) {
    final normalizedPhone = normalizePhone(phone);
    final client = clients.cast<Client?>().firstWhere(
      (item) =>
          item != null &&
          ((normalizedPhone.isNotEmpty &&
                  item.phones.any(
                    (value) => normalizePhone(value) == normalizedPhone,
                  )) ||
              (name.trim().isNotEmpty &&
                  item.name.trim().toLowerCase() == name.trim().toLowerCase())),
      orElse: () => null,
    );
    return client?.vehicleIdFor(car) ?? '';
  }

  DateTime _googleToMoscow(String value, DateTime fallback) =>
      googleToMoscow(value, fallback);

  String _moscowIso(DateTime value) => moscowIso(value);

  String _appointmentDescription({
    required String name,
    required String source,
    required String car,
    required String service,
    required String cost,
    required String phone,
    required String note,
    String performer = '',
  }) {
    final rows = <String>[];
    void add(String title, String value) {
      if (value.trim().isNotEmpty) rows.add('$title: ${value.trim()}');
    }

    add('Клиент', name);
    add('Источник', source);
    add('Автомобиль', car);
    add('Услуга', service);
    add('Стоимость', cost);
    add('Телефон', phone);
    add('Исполнитель', performer);
    add('Заметка', note);
    return rows.isEmpty ? 'Запись из CRM «Чистое место»' : rows.join('\n');
  }

  Future<({String? error, int? id})> _notifyVkAboutAppointment({
    required DateTime when,
    required String name,
    required String source,
    required String car,
    required String service,
    required String cost,
    required String phone,
    required String note,
    String performer = '',
    String? items,
  }) async {
    if (messengerConnected['vk'] != true) return (error: null, id: null);
    final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
    if (peerId.isEmpty) return (error: null, id: null);
    final text = StringBuffer('📅 Новая запись в «Чистое место»\n\n');
    text.writeln(
      'Дата и время: ${when.day.toString().padLeft(2, '0')}.${when.month.toString().padLeft(2, '0')}.${when.year} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
    );
    if (name.trim().isNotEmpty) text.writeln('Клиент: ${name.trim()}');
    if (phone.trim().isNotEmpty) text.writeln('Телефон: ${phone.trim()}');
    if (car.trim().isNotEmpty) text.writeln('Автомобиль: ${car.trim()}');
    if (performer.trim().isNotEmpty) {
      text.writeln('Исполнитель: ${performer.trim()}');
    }
    if (items != null && items.trim().isNotEmpty) {
      text.writeln('Услуги и товары:');
      text.writeln(items.trim());
      if (cost.trim().isNotEmpty) text.writeln('Итого: ${cost.trim()} ₽');
    } else {
      if (service.trim().isNotEmpty) text.writeln('Услуга: ${service.trim()}');
      if (cost.trim().isNotEmpty) text.writeln('Стоимость: ${cost.trim()} ₽');
    }
    if (source.trim().isNotEmpty) text.writeln('Источник: ${source.trim()}');
    if (note.trim().isNotEmpty) text.writeln('Заметка: ${note.trim()}');
    return _sendVkMessage(peerId: peerId, text: text.toString().trim());
  }

  Future<void> _sendScheduledAppointmentReminders() async {
    if (!preferencesLoaded || calendarEvents.isEmpty) return;
    final now = DateTime.now();
    var changed = false;
    for (final event in calendarEvents) {
      final eventId = event['id']?.toString();
      final start = _eventStart(event);
      if (eventId == null || start == null) continue;
      if (!isAppointmentReminderDue(start: start, now: now)) continue;
      final private =
          ((event['extendedProperties'] as Map?)?['private'] as Map?) ?? {};
      final name = (private['name'] ?? event['summary'] ?? 'Клиент')
          .toString()
          .trim();
      final service = (private['service'] ?? event['summary'] ?? '').toString();
      final when = calendarEventLocalDate(event) ?? start;
      final time =
          '${when.day.toString().padLeft(2, '0')}.${when.month.toString().padLeft(2, '0')} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
      final staffKey = '$eventId:staff';
      if (!sentAppointmentReminderKeys.contains(staffKey)) {
        final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
        if (messengerConnected['vk'] == true && peerId.isNotEmpty) {
          final staffText =
              '⏰ Напоминание сотрудникам: через 2 часа запись\n$time — $name${service.trim().isEmpty ? '' : '\nУслуга: $service'}';
          final error = await _sendVkText(peerId: peerId, text: staffText);
          if (error == null) {
            sentAppointmentReminderKeys.add(staffKey);
            changed = true;
          } else {
            CrmLogger.error(
              'Не отправлено напоминание сотрудникам: $error',
              name: 'crm.reminders',
            );
            await _enqueuePendingMessage({
              'channel': 'vk',
              'peer': peerId,
              'text': staffText,
            });
          }
        }
      }
      final clientKey = '$eventId:client';
      if (sentAppointmentReminderKeys.contains(clientKey)) continue;
      final clientId = private['clientId']?.toString() ?? '';
      final client = clients.cast<Client?>().firstWhere(
        (value) => value?.id == clientId,
        orElse: () => null,
      );
      if (client == null) continue;
      final clientText =
          '⏰ Напоминаем о записи в «Чистое место» через 2 часа.\n$time${service.trim().isEmpty ? '' : '\nУслуга: $service'}';
      String? error;
      if (client.telegramChatId.trim().isNotEmpty) {
        error = await _sendTelegramText(
          chatId: client.telegramChatId.trim(),
          text: clientText,
        );
      } else if (client.vkPeerId.trim().isNotEmpty) {
        error = await _sendVkText(
          peerId: client.vkPeerId.trim(),
          text: clientText,
        );
      } else {
        continue;
      }
      if (error == null) {
        sentAppointmentReminderKeys.add(clientKey);
        changed = true;
      } else {
        CrmLogger.error(
          'Не отправлено напоминание клиенту: $error',
          name: 'crm.reminders',
        );
        await _enqueuePendingMessage({
          'channel': client.telegramChatId.trim().isNotEmpty
              ? 'telegram'
              : 'vk',
          if (client.telegramChatId.trim().isNotEmpty)
            'chat': client.telegramChatId.trim()
          else
            'peer': client.vkPeerId.trim(),
          'text': clientText,
        });
      }
    }
    if (changed) {
      await prefs.setStringList(
        'sent_appointment_reminders',
        sentAppointmentReminderKeys.toList(),
      );
    }
  }

  Future<String?> _sendVkAppointmentsSummary() async {
    final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
    if (peerId.isEmpty || messengerConnected['vk'] != true) return null;
    final nowDate = DateTime.now();
    final until = nowDate.add(const Duration(days: 7));
    final upcoming =
        calendarEvents.where((e) {
          final d = calendarEventLocalDate(e);
          return d != null &&
              d.isAfter(nowDate.subtract(const Duration(minutes: 1))) &&
              d.isBefore(until);
        }).toList()..sort(
          (a, b) => (calendarEventLocalDate(a) ?? nowDate).compareTo(
            calendarEventLocalDate(b) ?? nowDate,
          ),
        );
    final text = StringBuffer('📋 Актуальные записи\n\n');
    if (upcoming.isEmpty) {
      text.write('На ближайшие 7 дней записей нет.');
    } else {
      for (final e in upcoming) {
        final d = calendarEventLocalDate(e)!;
        final p = ((e['extendedProperties'] as Map?)?['private'] as Map?) ?? {};
        const weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
        final weekday = weekdays[d.weekday - 1];
        final name = (p['name'] ?? e['summary'] ?? 'Клиент').toString();
        text.writeln(
          '🕒 $weekday ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} — $name',
        );
        if ((p['car'] ?? '').toString().isNotEmpty) {
          text.writeln('🚗 ${p['car']}');
        }
        if ((p['service'] ?? e['summary'] ?? '').toString().isNotEmpty) {
          text.writeln('🧽 ${p['service'] ?? e['summary']}');
        }
        text.writeln();
      }
      text.writeln('Всего записей: ${upcoming.length}');
    }
    final previousId =
        _vkSummaryMessageId ?? prefs.getInt('messenger_vk_summary_message_id');
    if (previousId != null) {
      final deleteError = await _deleteVkMessage(previousId.toString());
      if (deleteError != null) return deleteError;
      _vkSummaryMessageId = null;
      await _saveMessageMeta();
    }
    final result = await _sendVkMessage(
      peerId: peerId,
      text: text.toString().trim(),
    );
    if (result.error != null) return result.error;
    final newId = result.id;
    if (newId != null) {
      _vkSummaryMessageId = newId;
      await _saveMessageMeta();
    }
    return null;
  }

  Future<String?> _sendVkText({
    required String peerId,
    required String text,
  }) async => (await _sendVkMessage(peerId: peerId, text: text)).error;

  Future<({String? error, int? id})> _sendVkMessage({
    required String peerId,
    required String text,
  }) async {
    try {
      final data = await _vkRequest('messages.send', {
        'peer_id': peerId,
        'random_id': DateTime.now().microsecondsSinceEpoch.toString(),
        'message': text,
      });
      if (data['error'] != null) {
        final error = data['error'] as Map;
        return (
          error: error['error_msg']?.toString() ?? 'VK не принял уведомление',
          id: null,
        );
      }
      final messageId = data['response'];
      return (
        error: null,
        id: messageId is int
            ? messageId
            : int.tryParse(messageId?.toString() ?? ''),
      );
    } catch (_) {
      return (error: 'Не удалось отправить уведомление ВКонтакте', id: null);
    }
  }

  Future<String?> _deleteVkMessage(String messageId) async {
    final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
    if (peerId.isEmpty || messageId.isEmpty) return null;
    try {
      final data = await _vkRequest('messages.delete', {
        'peer_id': peerId,
        'message_ids': messageId,
        'delete_for_all': '1',
      });
      if (data['error'] != null) {
        final error = data['error'] as Map;
        return error['error_msg']?.toString() ?? 'VK не удалил уведомление';
      }
      return null;
    } catch (_) {
      return 'Не удалось удалить уведомление ВКонтакте';
    }
  }

  Future<void> _rememberVkAppointmentMessage(
    String eventId,
    int messageId,
  ) async {
    _vkAppointmentMessageIds[eventId] = messageId;
    await prefs.setInt('messenger_vk_appointment_$eventId', messageId);
    await _saveMessageMeta();
  }

  Future<String?> _removeVkAppointmentMessage(String eventId) async {
    final key = 'messenger_vk_appointment_$eventId';
    final messageId = _vkAppointmentMessageIds[eventId] ?? prefs.getInt(key);
    if (messageId != null) {
      final deleteError = await _deleteVkMessage(messageId.toString());
      if (deleteError != null) return deleteError;
      _vkAppointmentMessageIds.remove(eventId);
      await prefs.remove(key);
      await _saveMessageMeta();
      return null;
    }
    // Старые записи могли быть созданы до сохранения ID сообщения.
    // Ищем уведомление по идентификатору записи в истории чата и удаляем его.
    final peerId = prefs.getString('messenger_vk_notify_peer') ?? '';
    if (peerId.isEmpty) return null;
    try {
      final data = await _vkRequest('messages.search', {
        'peer_id': peerId,
        'q': eventId,
        'count': '20',
      });
      final items = (data['response']?['items'] as List? ?? const []);
      for (final item in items) {
        final foundId = item is Map ? item['id']?.toString() : null;
        if (foundId != null) await _deleteVkMessage(foundId);
      }
    } catch (_) {}
    return null;
  }

  String _googleCalendarError(http.Response response) {
    try {
      final error = (jsonDecode(response.body) as Map)['error'];
      final message = error is Map ? error['message']?.toString() : null;
      if (response.statusCode == 401) {
        return 'Доступ к Google Календарю истёк. Подключите календарь заново.';
      }
      if (response.statusCode == 403) {
        return 'Нет права на изменение календаря. Подключите Google Календарь заново и подтвердите полный доступ.';
      }
      if (message != null && message.isNotEmpty) {
        return 'Google Календарь: $message';
      }
    } catch (_) {}
    return 'Не удалось сохранить запись. Код Google: ${response.statusCode}.';
  }

  Future<Map<String, dynamic>> _writeGoogleCalendarEvent({
    required String method,
    String? eventId,
    Map<String, dynamic> body = const {},
  }) async {
    if (_usesServerCalendarProxy) {
      return _proxyIntegration('calendar.write', {
        'method': method,
        if (eventId != null && eventId.isNotEmpty) 'eventId': eventId,
        'body': body,
      });
    }
    final access = calendarAccessToken;
    if (access == null || access.isEmpty) {
      throw StateError('Google Календарь не подключён.');
    }
    final base =
        'https://www.googleapis.com/calendar/v3/calendars/${Uri.encodeComponent(calendarId)}/events';
    final suffix = eventId == null || eventId.isEmpty
        ? ''
        : '/${Uri.encodeComponent(eventId)}';
    Future<http.Response> request() {
      final uri = Uri.parse('$base$suffix');
      final headers = {
        'Authorization': 'Bearer $calendarAccessToken',
        'Content-Type': 'application/json',
      };
      return switch (method.toUpperCase()) {
        'POST' => _apiClient.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PATCH' => _apiClient.patch(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'DELETE' => _apiClient.delete(uri, headers: headers),
        _ => throw ArgumentError.value(method, 'method'),
      };
    }

    var response = await request();
    if (response.statusCode == 401 && await _refreshCalendarAccessToken()) {
      response = await request();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(_googleCalendarError(response));
    }
    if (response.body.trim().isEmpty) return const {};
    final decoded = jsonDecode(response.body);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
  }
}
