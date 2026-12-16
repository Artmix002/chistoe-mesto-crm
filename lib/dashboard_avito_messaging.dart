// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAvitoMessaging on _DashboardState {
  Map<String, String> _avitoHeaders() => {
    'Authorization': 'Bearer ${avitoAccessToken ?? ''}',
    'Content-Type': 'application/json',
    'Accept': 'application/json, audio/mpeg, audio/wav, */*',
  };

  bool get _usesServerAvitoProxy =>
      prefs.getBool('crm_server_managed_secrets') == true &&
      _session != null &&
      _authService != null &&
      _activeAvitoAccount != null;

  Future<http.Response> _proxyAvitoRequest(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final response = await _proxyIntegration('avito.request', {
      'method': method,
      'url': uri.toString(),
      'accountKey': _activeAvitoAccount?['key']?.toString() ?? '',
      'contentType':
          headers?['Content-Type'] ??
          headers?['content-type'] ??
          'application/json',
      if (body != null) 'body': body.toString(),
    });
    final status = int.tryParse(response['status']?.toString() ?? '') ?? 502;
    final contentType =
        response['contentType']?.toString() ?? 'application/json';
    return http.Response(
      response['bodyText']?.toString() ?? '',
      status,
      headers: {'content-type': contentType},
      request: http.Request(method, uri),
    );
  }

  Future<void> _avitoLog(String text) async {
    // Не выводим токены и тела запросов в stdout; developer log можно
    // отключить на production-сборке, а файл ограничивается диагностикой.
    final safeText = CrmLogger.redact(text);
    CrmLogger.info(safeText, name: 'crm.avito');
    try {
      final file = File('${Directory.systemTemp.path}/crm-avito.log');
      await file.writeAsString(
        '[${DateTime.now().toIso8601String()}] $safeText\n',
        mode: FileMode.append,
        flush: true,
      );
      if (await file.length() > 2 * 1024 * 1024) {
        final content = await file.readAsString();
        await file.writeAsString(content.substring(content.length ~/ 2));
      }
    } catch (_) {}
  }

  Future<http.Response> _avitoGet(
    Uri uri, {
    Map<String, String>? headers,
  }) async {
    await _avitoLog('GET $uri\nheaders: ${_safeAvitoHeaders(headers)}');
    final response = _usesServerAvitoProxy && uri.host == 'api.avito.ru'
        ? await _proxyAvitoRequest('GET', uri, headers: headers)
        : await _apiClient.get(uri, headers: headers);
    final type = response.headers['content-type'] ?? '';
    final payload = type.startsWith('audio/')
        ? '<аудиофайл: ${response.bodyBytes.length} байт>'
        : _safeAvitoBody(response.body);
    await _avitoLog('RESPONSE ${response.statusCode} $type\n$payload');
    return response;
  }

  Future<http.Response> _avitoPost(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    await _avitoLog(
      'POST $uri\nheaders: ${_safeAvitoHeaders(headers)}\nbody: ${_safeAvitoBody(body?.toString() ?? '')}',
    );
    final response = _usesServerAvitoProxy && uri.host == 'api.avito.ru'
        ? await _proxyAvitoRequest('POST', uri, headers: headers, body: body)
        : await _apiClient.post(uri, headers: headers, body: body);
    final type = response.headers['content-type'] ?? '';
    final payload = type.startsWith('audio/')
        ? '<аудиофайл: ${response.bodyBytes.length} байт>'
        : _safeAvitoBody(response.body);
    await _avitoLog('RESPONSE ${response.statusCode} $type\n$payload');
    return response;
  }

  Map<String, String> _safeAvitoHeaders(Map<String, String>? headers) =>
      (headers ?? {}).map(
        (key, value) => MapEntry(
          key,
          key.toLowerCase() == 'authorization' ? 'Bearer ***' : value,
        ),
      );

  String _safeAvitoBody(String body) {
    final hidden = body.replaceAllMapped(
      RegExp(
        r'''(["']?(?:access_token|refresh_token|client_secret)["']?\s*[:=]\s*["']?)([^,"'&}\s]+)''',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}***',
    );
    return hidden.length > 10000 ? '${hidden.substring(0, 10000)}…' : hidden;
  }

  List<Map<String, dynamic>> _avitoList(dynamic data, List<String> keys) {
    dynamic value = data;
    for (final key in keys) {
      if (value is Map && value[key] != null) {
        value = value[key];
        break;
      }
    }
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _connectAvito({bool silent = false, bool sync = true}) async {
    final account = _activeAvitoAccount;
    final clientId = account?['clientId']?.toString() ?? '';
    final clientSecret = account?['clientSecret']?.toString() ?? '';
    if ((clientId.isEmpty || clientSecret.isEmpty) && !_usesServerAvitoProxy) {
      return;
    }
    if (mounted) setState(() => avitoLoading = true);
    try {
      if (_usesServerAvitoProxy) {
        // В этом режиме Apps Script получает и обновляет токен Avito сам.
        // Маркер нужен только существующему клиентскому коду как индикатор
        // доступной сессии и никогда не является настоящим секретом.
        avitoAccessToken = 'server-managed';
      } else {
        final tokenResponse = await _avitoPost(
          Uri.parse('https://api.avito.ru/token'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {
            'grant_type': 'client_credentials',
            'client_id': clientId,
            'client_secret': clientSecret,
          },
        );
        final tokenData =
            jsonDecode(tokenResponse.body) as Map<String, dynamic>;
        final token = tokenData['access_token']?.toString();
        if (tokenResponse.statusCode != 200 || token == null || token.isEmpty) {
          throw Exception(
            tokenData['error_description'] ?? 'Не удалось получить токен',
          );
        }
        avitoAccessToken = token;
      }
      final me = await _avitoGet(
        Uri.parse('https://api.avito.ru/core/v1/accounts/self'),
        headers: _avitoHeaders(),
      );
      final meData = jsonDecode(me.body) as Map<String, dynamic>;
      final userId = meData['id'] ?? meData['user_id'] ?? meData['user']?['id'];
      if (me.statusCode != 200 || userId == null) {
        throw Exception('Не удалось получить данные профиля Avito');
      }
      avitoUserId = userId.toString();
      avitoConnected = true;
      if (account != null) {
        account['userId'] = avitoUserId!;
        if ((account['name']?.toString().trim() ?? '').isEmpty) {
          account['name'] = 'Аккаунт $avitoUserId';
        }
      }
      avitoStatus = 'Подключён • ${account?['name'] ?? 'аккаунт $avitoUserId'}';
      await _saveAvitoAccounts();
      if (sync) await _syncAvito(silent: silent);
    } catch (e) {
      avitoConnected = false;
      avitoStatus =
          'Ошибка подключения: ${e.toString().replaceFirst('Exception: ', '')}';
      if (mounted && !silent) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(avitoStatus)));
      }
    } finally {
      if (mounted) setState(() => avitoLoading = false);
    }
  }

  Future<bool> _refreshAvitoTokenOnly() async {
    if (_usesServerAvitoProxy) return avitoUserId != null;
    final account = _activeAvitoAccount;
    final clientId = account?['clientId']?.toString() ?? '';
    final clientSecret = account?['clientSecret']?.toString() ?? '';
    if (clientId.isEmpty || clientSecret.isEmpty) return false;
    final response = await _avitoPost(
      Uri.parse('https://api.avito.ru/token/'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'application/json',
      },
      body: {
        'grant_type': 'client_credentials',
        'client_id': clientId,
        'client_secret': clientSecret,
      },
    );
    if (response.statusCode != 200) return false;
    final body = jsonDecode(response.body);
    final token = body is Map ? body['access_token']?.toString() : null;
    if (token == null || token.isEmpty) return false;
    avitoAccessToken = token;
    return true;
  }

  Future<void> _syncAvito({bool silent = false}) async {
    if (avitoAccessToken == null || avitoUserId == null) return;
    if (mounted) setState(() => avitoLoading = true);
    try {
      final chatsResponse = await _avitoGet(
        Uri.https('api.avito.ru', '/messenger/v2/accounts/$avitoUserId/chats', {
          'limit': '100',
          'offset': '0',
        }),
        headers: _avitoHeaders(),
      );
      if (chatsResponse.statusCode == 200) {
        final body = jsonDecode(chatsResponse.body);
        avitoChats = _avitoList(body, ['chats']);
      }
      final until = DateTime.now().toUtc();
      final since = until.subtract(const Duration(days: 30));
      final callsResponse = await _avitoPost(
        Uri.parse('https://api.avito.ru/calltracking/v1/getCalls/'),
        headers: _avitoHeaders(),
        body: jsonEncode({
          'dateTimeFrom': since.toIso8601String(),
          'dateTimeTo': until.toIso8601String(),
          'limit': 100,
          'offset': 0,
        }),
      );
      if (callsResponse.statusCode == 200) {
        final body = jsonDecode(callsResponse.body);
        avitoCalls = _avitoList(body, ['calls', 'result']);
        if (aiSettings.enabled && aiApiKey.trim().isNotEmpty) {
          unawaited(_autoProcessAvitoCalls());
        } else {
          unawaited(_cacheAllAvitoCalls());
        }
      }
      if (chatsResponse.statusCode != 200 && callsResponse.statusCode != 200) {
        throw Exception('Avito не дал доступ к чатам и звонкам');
      }
      avitoStatus =
          'Подключён • чатов: ${avitoChats.length} • звонков: ${avitoCalls.length}';
      final account = _activeAvitoAccount;
      if (account != null) account['status'] = avitoStatus;
      await _saveAvitoAccounts();
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Avito: данные обновлены')),
        );
      }
    } catch (e) {
      avitoStatus =
          'Ошибка синхронизации: ${e.toString().replaceFirst('Exception: ', '')}';
    } finally {
      if (mounted) setState(() => avitoLoading = false);
    }
  }

  Future<void> _openAvitoChat(Map<String, dynamic> chat) async {
    final id = chat['id']?.toString();
    if (id == null || avitoUserId == null) return;
    readMessageDialogs.add('Avito:$id');
    await _saveMessageMeta();
    if (!mounted) return;
    setState(() {
      selectedAvitoChat = chat;
      avitoChatMessages = [];
      avitoLoading = true;
    });
    try {
      final response = await _avitoGet(
        Uri.https(
          'api.avito.ru',
          '/messenger/v3/accounts/$avitoUserId/chats/$id/messages/',
          {'limit': '100', 'offset': '0'},
        ),
        headers: _avitoHeaders(),
      );
      if (response.statusCode != 200) {
        throw Exception('Не удалось загрузить сообщения');
      }
      final body = jsonDecode(response.body);
      avitoChatMessages = _avitoList(body, ['messages']);
      await _avitoPost(
        Uri.parse(
          'https://api.avito.ru/messenger/v1/accounts/$avitoUserId/chats/$id/read',
        ),
        headers: _avitoHeaders(),
      );
    } catch (e) {
      avitoStatus =
          'Ошибка чата: ${e.toString().replaceFirst('Exception: ', '')}';
    } finally {
      if (mounted) setState(() => avitoLoading = false);
    }
  }

  Future<void> _sendAvitoMessage() async {
    if (!_canEdit('messages')) return;
    final text = avitoReplyController.text.trim();
    final chatId = selectedAvitoChat?['id']?.toString();
    if (text.isEmpty || chatId == null || avitoUserId == null) return;
    try {
      final response = await _withRetry(
        () => _avitoPost(
          Uri.parse(
            'https://api.avito.ru/messenger/v1/accounts/$avitoUserId/chats/$chatId/messages',
          ),
          headers: _avitoHeaders(),
          body: jsonEncode({
            'type': 'text',
            'message': {'text': text},
          }),
        ),
      );
      if (response.statusCode != 200) {
        throw Exception('Avito не принял сообщение');
      }
      avitoReplyController.clear();
      await _openAvitoChat(selectedAvitoChat!);
    } catch (e) {
      await _enqueuePendingMessage({
        'channel': 'avito',
        'account': avitoUserId ?? '',
        'chat': chatId,
        'text': text,
      });
      await _saveMessageMeta();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  String? _avitoCallId(Map<String, dynamic> call) {
    // CallTracking API принимает именно числовой callId (не id объявления,
    // не UUID и не строковый идентификатор другого сервиса).
    for (final key in ['callId', 'call_id', 'id']) {
      final value = call[key]?.toString();
      if (value != null &&
          int.tryParse(value) != null &&
          int.parse(value) > 0) {
        return value;
      }
    }
    final nested = call['call'];
    if (nested is Map) {
      for (final key in ['callId', 'call_id', 'id']) {
        final value = nested[key]?.toString();
        if (value != null &&
            int.tryParse(value) != null &&
            int.parse(value) > 0) {
          return value;
        }
      }
    }
    return null;
  }

  String? _avitoRecordUrl(dynamic value) {
    if (value is Map) {
      for (final key in [
        'url',
        'recordUrl',
        'record_url',
        'downloadUrl',
        'download_url',
      ]) {
        final url = value[key]?.toString();
        if (url != null && Uri.tryParse(url)?.hasScheme == true) return url;
      }
      for (final child in value.values) {
        final url = _avitoRecordUrl(child);
        if (url != null) return url;
      }
    }
    if (value is List) {
      for (final child in value) {
        final url = _avitoRecordUrl(child);
        if (url != null) return url;
      }
    }
    return null;
  }

  String _avitoErrorText(http.Response response) {
    String? internalCode;
    String? message;
    try {
      final payload = jsonDecode(response.body);
      if (payload is Map) {
        internalCode = payload['code']?.toString();
        message = payload['message']?.toString();
        final errorObject = payload['error'];
        if (errorObject is Map) {
          internalCode ??= errorObject['code']?.toString();
          message ??= errorObject['message']?.toString();
        }
        final errors = payload['errors'];
        if (errors is List && errors.isNotEmpty) {
          final listMessage = errors
              .map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .join(', ');
          if (listMessage.isNotEmpty) message ??= listMessage;
        }
        for (final key in [
          'message',
          'error_description',
          'error',
          'description',
          'detail',
        ]) {
          final value = payload[key];
          if (value is String && value.trim().isNotEmpty) {
            message ??= value.trim();
          }
          if (value is Map) {
            final nested =
                value['message']?.toString() ??
                value['description']?.toString();
            if (nested != null && nested.isNotEmpty) message ??= nested;
          }
        }
        final result = payload['result'];
        if (result is Map) {
          final messages = result['messages'];
          if (messages is List && messages.isNotEmpty) {
            message ??= messages.map((item) => item.toString()).join(', ');
          }
        }
      }
    } catch (_) {}
    final details = [
      if (internalCode != null && internalCode.isNotEmpty)
        'внутренний код Avito $internalCode',
      if (message != null && message.trim().isNotEmpty) message.trim(),
    ].join(': ');
    if (response.statusCode == 403) {
      final hint = internalCode == '1002'
          ? 'Ошибка авторизации токена Client Credentials — переподключите аккаунт Avito.'
          : 'Avito запретил запрос; проверьте права приложения и настройки CallTracking.';
      return 'HTTP 403${details.isNotEmpty ? ' — $details' : ''}. $hint';
    }
    return 'HTTP ${response.statusCode}${details.isNotEmpty ? ' — $details' : ''}';
  }

  String _avitoResponseError(dynamic payload) {
    if (payload is Map) {
      final candidates = [
        payload['error'],
        payload['result'] is Map ? payload['result']['error'] : null,
        payload,
      ];
      for (final candidate in candidates) {
        if (candidate is Map) {
          final code = candidate['code']?.toString();
          final message = candidate['message']?.toString();
          if (code != null && code != '0') {
            return 'код $code${message != null && message.isNotEmpty ? ' — $message' : ''}';
          }
        }
      }
    }
    return '';
  }

  Future<Directory> _avitoRecordingDirectory() async {
    final root = await getApplicationSupportDirectory();
    final folder = Directory('${root.path}/avito-recordings');
    if (!await folder.exists()) await folder.create(recursive: true);
    return folder;
  }

  Future<File> _avitoRecordingFile(String callId) async {
    final folder = await _avitoRecordingDirectory();
    return File('${folder.path}/$callId.mp3');
  }

  Future<void> _refreshAvitoAudioCacheUsage() async {
    final folder = await _avitoRecordingDirectory();
    var bytes = 0;
    var count = 0;
    await for (final entity in folder.list()) {
      if (entity is! File || !entity.path.endsWith('.mp3')) continue;
      final length = await entity.length();
      if (length <= 0) continue;
      bytes += length;
      count++;
    }
    if (!mounted) return;
    setState(() {
      avitoCachedAudioCount = count;
      avitoCachedAudioBytes = bytes;
    });
  }

  Future<void> _enforceAvitoAudioCacheLimit() async {
    final folder = await _avitoRecordingDirectory();
    final entries = <CachedAudioFile>[];
    await for (final entity in folder.list()) {
      if (entity is! File || !entity.path.endsWith('.mp3')) continue;
      final stat = await entity.stat();
      if (stat.size <= 0) continue;
      entries.add(
        CachedAudioFile(
          path: entity.path,
          byteLength: stat.size,
          modified: stat.modified,
        ),
      );
    }
    final plan = planAvitoCache(
      entries,
      maxFiles: AppConstants.maxCachedCalls,
      maxBytes: AppConstants.maxAvitoAudioCacheBytes,
    );
    for (final entry in plan.evictions) {
      await File(entry.path).delete();
    }
    if (!mounted) return;
    setState(() {
      avitoCachedAudioCount = plan.retainedCount;
      avitoCachedAudioBytes = plan.retainedBytes;
    });
  }

  Future<void> _playLocalAvitoRecording(String callId, File file) async {
    final duration = await avitoAudioPlayer.setFilePath(file.path);
    if (!mounted) return;
    setState(() {
      playingAvitoCallId = callId;
      playingAvitoAudioPath = file.path;
      avitoAudioDuration = duration ?? Duration.zero;
      avitoAudioPosition = Duration.zero;
    });
    await avitoAudioPlayer.play();
  }

  Future<File> _saveAvitoAudio(String callId, http.Response response) async {
    final contentType = response.headers['content-type'] ?? '';
    if (contentType.contains('json')) {
      final url = _avitoRecordUrl(jsonDecode(response.body));
      if (url == null) {
        throw Exception('Avito не передал ссылку на аудиозапись');
      }
      response = await _avitoGet(Uri.parse(url));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Не удалось сохранить запись: ${_avitoErrorText(response)}',
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw Exception('Avito передал пустой аудиофайл');
    }
    if (response.bodyBytes.length > AppConstants.maxAvitoAudioCacheBytes) {
      throw Exception(
        'Аудиозапись превышает допустимый размер локального кэша',
      );
    }
    final file = await _avitoRecordingFile(callId);
    await file.writeAsBytes(response.bodyBytes, flush: true);
    await _enforceAvitoAudioCacheLimit();
    return file;
  }

  String _avitoAudioTime(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  Future<void> _playAvitoCall(
    Map<String, dynamic> call, {
    bool autoplay = true,
  }) async {
    final id = _avitoCallId(call);
    if (id == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Avito не передал идентификатор этого звонка — запись недоступна.',
            ),
          ),
        );
      }
      return;
    }
    setState(() => loadingAvitoCallIds.add(id));
    try {
      final cached = await _avitoRecordingFile(id);
      if (await cached.exists() && await cached.length() > 0) {
        if (autoplay) await _playLocalAvitoRecording(id, cached);
        return;
      }
      // В списке звонков Avito иногда уже передаёт временную прямую ссылку.
      // Она приоритетнее отдельного запроса к методу получения записи.
      final directUrl = _avitoRecordUrl(call);
      if (directUrl != null) {
        final file = await _saveAvitoAudio(
          id,
          await _avitoGet(Uri.parse(directUrl)),
        );
        if (autoplay) await _playLocalAvitoRecording(id, file);
        return;
      }
      // По документации CallTracking подробная карточка звонка также может
      // содержать recordUrl, даже если его нет в ответе списка звонков.
      final detailsResponse = await _avitoPost(
        Uri.parse('https://api.avito.ru/calltracking/v1/getCallById/'),
        headers: _avitoHeaders(),
        body: jsonEncode({'callId': int.parse(id)}),
      );
      var details = detailsResponse;
      if (details.statusCode == 200) {
        var detailsBody = jsonDecode(details.body);
        var detailError = _avitoResponseError(detailsBody);
        if (detailError.startsWith('код 1002')) {
          await _refreshAvitoTokenOnly();
          details = await _avitoPost(
            Uri.parse('https://api.avito.ru/calltracking/v1/getCallById/'),
            headers: _avitoHeaders(),
            body: jsonEncode({'callId': int.parse(id)}),
          );
          if (details.statusCode == 200) {
            detailsBody = jsonDecode(details.body);
            detailError = _avitoResponseError(detailsBody);
          }
        }
        if (detailError.isNotEmpty) {
          throw Exception('Avito CallTracking: $detailError (callId $id)');
        }
        final detailsUrl = _avitoRecordUrl(detailsBody);
        if (detailsUrl != null) {
          final file = await _saveAvitoAudio(
            id,
            await _avitoGet(Uri.parse(detailsUrl)),
          );
          if (autoplay) await _playLocalAvitoRecording(id, file);
          return;
        }
      }
      Future<http.Response> requestRecord() => _avitoGet(
        Uri.https('api.avito.ru', '/calltracking/v1/getRecordByCallId/', {
          'callId': id,
        }),
        headers: {
          ..._avitoHeaders(),
          'Accept': 'audio/mpeg, audio/wav, application/json',
        },
      );
      var response = await requestRecord();
      // Access tokens Avito действуют ограниченное время. При коде 1002
      // обновляем Client Credentials и повторяем запрос один раз.
      if (response.statusCode == 403) {
        var authCode = '';
        try {
          final body = jsonDecode(response.body);
          if (body is Map) {
            authCode = (body['code'] ?? body['error']?['code'] ?? '')
                .toString();
          }
        } catch (_) {}
        if (authCode == '1002') {
          await _refreshAvitoTokenOnly();
          response = await requestRecord();
          // Старый CPA-метод помечен Avito как deprecated, но для части
          // аккаунтов запись ещё доступна только через него. Используем его
          // как совместимый fallback после отказа нового CallTracking API.
          if (response.statusCode == 403) {
            try {
              final fallback = await _avitoGet(
                Uri.https('api.avito.ru', '/cpa/v1/call/$id'),
                headers: {
                  ..._avitoHeaders(),
                  'Accept': 'audio/mpeg, audio/wav, application/json',
                },
              );
              if (fallback.statusCode >= 200 && fallback.statusCode < 300) {
                response = fallback;
              }
            } catch (_) {}
          }
        }
      }
      if (response.statusCode == 425) {
        throw Exception(
          'Запись ещё готовится. Повторите через несколько минут.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Avito не отдал запись: ${_avitoErrorText(response)}');
      }
      final file = await _saveAvitoAudio(id, response);
      if (autoplay) await _playLocalAvitoRecording(id, file);
    } catch (e) {
      if (mounted && autoplay) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => loadingAvitoCallIds.remove(id));
    }
  }

  Future<void> _transcribeAvitoCall(Map<String, dynamic> call) async {
    if (!aiSettings.enabled || aiApiKey.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Для расшифровки подключите AI API в «Настройках».'),
          ),
        );
      }
      return;
    }
    final id = _avitoCallId(call);
    if (id == null || transcribingAvitoCallIds.contains(id)) return;
    setState(() => transcribingAvitoCallIds.add(id));
    try {
      var file = await _avitoRecordingFile(id);
      if (!await file.exists() || await file.length() == 0) {
        await _playAvitoCall(call, autoplay: false);
        // Re-resolve the path after downloading: the audio loader may have
        // created/replaced the cache file during the previous await.
        file = await _avitoRecordingFile(id);
      }
      if (!await file.exists() || await file.length() == 0) {
        throw StateError('Не удалось получить аудиозапись звонка Avito');
      }
      final rawText = await _aiProvider.transcribe(
        file,
        settings: aiSettings,
        cancellation: _lifecycleCancellation,
      );
      // Speech recognition often returns a single paragraph. A second,
      // text-only GPT pass adds speaker labels without inventing audio facts.
      final text = await _aiProvider.formatTranscript(
        rawText,
        settings: aiSettings,
        cancellation: _lifecycleCancellation,
      );
      if (!mounted) return;
      setState(() => avitoTranscriptions[id] = text);
      await _saveAvitoAiCache();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => DashboardAlertDialog(
          title: const Text('Расшифровка звонка Avito'),
          content: SizedBox(
            width: 680,
            height: 520,
            child: _transcriptionChat(text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        _pushNotification(
          CrmNotificationLevel.warning,
          'Не удалось расшифровать звонок Avito',
          CrmLogger.redact(error.toString()),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Расшифровка не получена: ${_friendlyTranscriptionError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => transcribingAvitoCallIds.remove(id));
    }
  }

  void _loadAvitoAiCache() {
    try {
      final encoded = prefs.getString('avito_ai_cache');
      if (encoded == null || encoded.trim().isEmpty) return;
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        final item = entry.value;
        if (item is! Map) continue;
        final id = entry.key.toString();
        final transcript = item['transcript']?.toString().trim() ?? '';
        if (transcript.isNotEmpty) avitoTranscriptions[id] = transcript;
        final analysisJson = item['analysis'];
        if (analysisJson is Map) {
          avitoCallAnalyses[id] = AiTranscriptAnalysis.fromJson(
            Map<String, dynamic>.from(analysisJson),
          );
        }
      }
    } catch (error) {
      CrmLogger.error(
        'Не удалось восстановить кэш расшифровок Avito',
        error: error,
        name: 'crm.avito.ai-cache',
      );
    }
  }

  Future<void> _saveAvitoAiCache() async {
    final ids = <String>{
      ...avitoTranscriptions.keys,
      ...avitoCallAnalyses.keys,
    };
    final payload = <String, dynamic>{};
    for (final id in ids) {
      payload[id] = {
        if (avitoTranscriptions[id] != null)
          'transcript': avitoTranscriptions[id],
        if (avitoCallAnalyses[id] != null)
          'analysis': avitoCallAnalyses[id]!.toJson(),
        'updatedAt': DateTime.now().toIso8601String(),
      };
    }
    await prefs.setString('avito_ai_cache', jsonEncode(payload));
  }

  Future<void> _autoProcessAvitoCalls() async {
    if (!aiSettings.enabled || aiApiKey.trim().isEmpty || avitoCalls.isEmpty) {
      return;
    }
    for (final call in List<Map<String, dynamic>>.from(avitoCalls)) {
      if (!mounted) return;
      final id = _avitoCallId(call);
      if (id == null ||
          analyzingAvitoCallIds.contains(id) ||
          transcribingAvitoCallIds.contains(id) ||
          (avitoTranscriptions.containsKey(id) &&
              avitoCallAnalyses.containsKey(id))) {
        continue;
      }
      setState(() {
        if (!avitoTranscriptions.containsKey(id)) {
          transcribingAvitoCallIds.add(id);
        } else {
          analyzingAvitoCallIds.add(id);
        }
      });
      try {
        var transcript = avitoTranscriptions[id];
        if (transcript == null || transcript.trim().isEmpty) {
          var file = await _avitoRecordingFile(id);
          if (!await file.exists() || await file.length() == 0) {
            await _playAvitoCall(call, autoplay: false);
            file = await _avitoRecordingFile(id);
          }
          if (!await file.exists() || await file.length() == 0) {
            throw StateError('Не удалось получить аудиозапись звонка Avito');
          }
          final raw = await _aiProvider.transcribe(
            file,
            settings: aiSettings,
            cancellation: _lifecycleCancellation,
          );
          transcript = await _aiProvider.formatTranscript(
            raw,
            settings: aiSettings,
            cancellation: _lifecycleCancellation,
          );
          if (!mounted) return;
          avitoTranscriptions[id] = transcript;
          await _saveAvitoAiCache();
          setState(() {
            transcribingAvitoCallIds.remove(id);
            analyzingAvitoCallIds.add(id);
          });
        }
        final analysisText = await _aiProvider.analyzeTranscript(
          transcript,
          settings: aiSettings,
          cancellation: _lifecycleCancellation,
        );
        if (!mounted) return;
        avitoCallAnalyses[id] = parseTranscriptAnalysis(analysisText);
        await _saveAvitoAiCache();
      } catch (error) {
        CrmLogger.error(
          'Автоматическая обработка звонка Avito не завершена',
          error: error,
          name: 'crm.avito.ai-cache',
        );
      } finally {
        if (mounted) {
          setState(() {
            transcribingAvitoCallIds.remove(id);
            analyzingAvitoCallIds.remove(id);
          });
        }
      }
    }
  }

  Future<void> _analyzeAvitoCall(Map<String, dynamic> call) async {
    if (!aiSettings.enabled || aiApiKey.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Для анализа подключите AI API в «Настройках».'),
          ),
        );
      }
      return;
    }
    final id = _avitoCallId(call);
    if (id == null || analyzingAvitoCallIds.contains(id)) return;
    final transcript = avitoTranscriptions[id];
    if (transcript == null || transcript.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Сначала нажмите «В текст», дождитесь расшифровки, затем «Анализ».',
            ),
          ),
        );
      }
      return;
    }
    setState(() => analyzingAvitoCallIds.add(id));
    try {
      final rawAnalysis = await _aiProvider.analyzeTranscript(
        transcript,
        settings: aiSettings,
        cancellation: _lifecycleCancellation,
      );
      if (!mounted) return;
      final analysis = parseTranscriptAnalysis(rawAnalysis);
      setState(() => avitoCallAnalyses[id] = analysis);
      await _saveAvitoAiCache();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => DashboardAlertDialog(
          title: const Text('Анализ звонка Avito'),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    analysis.displayText,
                    style: const TextStyle(fontSize: 15, height: 1.45),
                  ),
                  if (analysis.actions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Text(
                      'Рекомендованные действия',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ...analysis.actions.asMap().entries.map(
                      (entry) => _analysisActionTile(
                        call: call,
                        action: entry.value,
                        actionKey: '${id}_${entry.key}',
                        dialogContext: context,
                      ),
                    ),
                  ],
                ],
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
      );
    } catch (error) {
      if (mounted) {
        _pushNotification(
          CrmNotificationLevel.warning,
          'Не удалось проанализировать звонок Avito',
          CrmLogger.redact(error.toString()),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Анализ не получен: ${_friendlyTranscriptionError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => analyzingAvitoCallIds.remove(id));
    }
  }

  Widget _analysisActionTile({
    required Map<String, dynamic> call,
    required AiActionRecommendation action,
    required String actionKey,
    required BuildContext dialogContext,
  }) {
    final missing = action.missing;
    final type = switch (action.type) {
      AiActionType.note => 'Заметка',
      AiActionType.appointment => 'Запись',
      AiActionType.deal => 'Сделка',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('$type: ${action.title}'),
        subtitle: Text(
          [
            action.details,
            if (missing.isNotEmpty) 'Нужно уточнить: ${missing.join(', ')}',
          ].where((part) => part.trim().isNotEmpty).join('\n'),
        ),
        trailing: missing.isNotEmpty
            ? const Text('Уточнить')
            : appliedAnalysisActions.contains(actionKey)
            ? const Text('Создано')
            : TextButton(
                onPressed: () async {
                  var created = false;
                  if (action.type == AiActionType.note) {
                    created = await _createAnalysisNote(call, action);
                  } else if (action.type == AiActionType.appointment) {
                    await _createAnalysisAppointment(call, action);
                    created = true;
                  } else {
                    created = await _createAnalysisDeal(call, action);
                  }
                  if (created && dialogContext.mounted) {
                    appliedAnalysisActions.add(actionKey);
                    Navigator.pop(dialogContext);
                  }
                },
                child: const Text('Создать'),
              ),
      ),
    );
  }

  Future<bool> _createAnalysisNote(
    Map<String, dynamic> call,
    AiActionRecommendation action,
  ) async {
    if (!_canEdit('dashboard') || dashboardNotes.length >= 8) return false;
    final phone = call['buyerPhone']?.toString() ?? '';
    final text = [
      if (phone.isNotEmpty) 'Звонок Avito • $phone',
      action.title,
      action.details,
    ].where((part) => part.trim().isNotEmpty).join('\n');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => DashboardAlertDialog(
        title: const Text('Добавить заметку?'),
        content: SelectableText(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    dashboardNotes.add(
      StickyNote(
        id: stableWorkspaceId('note'),
        text: text,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
    await _saveWorkspaceData();
    if (mounted) setState(() {});
    return true;
  }

  DateTime? _analysisDateTime(AiActionRecommendation action) {
    final date = action.date?.trim() ?? '';
    final time = action.time?.trim() ?? '10:00';
    if (date.isEmpty) return null;
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return null;
    final parts = time.split(':');
    final hour = int.tryParse(parts.first) ?? 10;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(parsed.year, parsed.month, parsed.day, hour, minute);
  }

  Future<void> _createAnalysisAppointment(
    Map<String, dynamic> call,
    AiActionRecommendation action,
  ) async {
    final when = _analysisDateTime(action);
    if (when == null) return;
    final phone = action.clientPhone?.trim().isNotEmpty == true
        ? action.clientPhone!.trim()
        : call['buyerPhone']?.toString() ?? '';
    final event = <String, dynamic>{
      'summary': action.service ?? action.title,
      'start': {'dateTime': _moscowIso(when)},
      'extendedProperties': {
        'private': {
          'name': '',
          'phone': phone,
          'service': action.service ?? action.title,
          'source': 'Avito',
          'note': action.details,
          'status': 'Записан',
        },
      },
    };
    await _editCalendarEvent(event);
  }

  Future<bool> _createAnalysisDeal(
    Map<String, dynamic> call,
    AiActionRecommendation action,
  ) async {
    final phone = action.clientPhone?.trim().isNotEmpty == true
        ? action.clientPhone!.trim()
        : call['buyerPhone']?.toString() ?? '';
    return _addManualDeal({
      'extendedProperties': {
        'private': {
          'name': '',
          'phone': phone,
          'service': action.service ?? action.title,
          'source': 'Avito',
          'note': action.details,
        },
      },
    });
  }

  String _friendlyTranscriptionError(Object error) {
    final value = error.toString().replaceFirst('Exception: ', '').trim();
    if (value.isEmpty) return 'проверьте доступ к записи и AI API';
    return value.length > 240 ? '${value.substring(0, 240)}…' : value;
  }

  Widget _transcriptionChat(String transcript) {
    final lines = parseTranscriptLines(transcript);
    if (lines.isEmpty) return const Text('Расшифровка пуста');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Клиент — слева · Вы — справа',
          style: TextStyle(color: _mutedTextColor, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            itemCount: lines.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final line = lines[index];
              final isEmployee = line.speaker == TranscriptSpeaker.employee;
              final isUnknown = line.speaker == TranscriptSpeaker.unknown;
              final label = switch (line.speaker) {
                TranscriptSpeaker.client => 'Клиент',
                TranscriptSpeaker.employee => 'Вы',
                TranscriptSpeaker.unknown => 'Говорящий не определён',
              };
              final bubble = Container(
                constraints: const BoxConstraints(maxWidth: 520),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isUnknown
                      ? _surfaceColor.withValues(alpha: .55)
                      : isEmployee
                      ? const Color(0xFFB86B20)
                      : _surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _cardBorderColor),
                ),
                child: SelectableText(
                  '$label\n${line.text}',
                  style: TextStyle(
                    color: isEmployee ? Colors.white : _mainTextColor,
                    height: 1.35,
                  ),
                ),
              );
              return Align(
                alignment: isUnknown
                    ? Alignment.center
                    : isEmployee
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: bubble,
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _cacheAllAvitoCalls() async {
    if (avitoCacheLoading || avitoCalls.isEmpty) return;
    setState(() => avitoCacheLoading = true);
    var saved = 0;
    try {
      for (final call in avitoCalls.take(AppConstants.maxCachedCalls)) {
        final id = _avitoCallId(call);
        if (id == null) continue;
        final file = await _avitoRecordingFile(id);
        final existed = await file.exists() && await file.length() > 0;
        await _playAvitoCall(call, autoplay: false);
        if (!existed && await file.exists() && await file.length() > 0) saved++;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved == 0
                  ? 'Все доступные записи уже сохранены'
                  : 'Сохранено записей: $saved',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => avitoCacheLoading = false);
    }
  }

  Future<void> _clearAvitoAudioCache() async {
    final dir = await _avitoRecordingDirectory();
    var removed = 0;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.mp3')) {
        await entity.delete();
        removed++;
      }
    }
    if (playingAvitoAudioPath?.startsWith(dir.path) == true) {
      await avitoAudioPlayer.stop();
      playingAvitoCallId = null;
      playingAvitoAudioPath = null;
      avitoAudioPosition = Duration.zero;
      avitoAudioDuration = Duration.zero;
      avitoAudioPlaying = false;
    }
    if (mounted) {
      setState(() {
        avitoCachedAudioCount = 0;
        avitoCachedAudioBytes = 0;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Очищено аудиозаписей: $removed')));
    }
  }

  Future<void> _selectAvitoAccount(String key) async {
    if (key == activeAvitoAccountKey) return;
    setState(() {
      activeAvitoAccountKey = key;
      avitoAccessToken = null;
      avitoUserId = null;
      avitoConnected = false;
      avitoChats = [];
      avitoCalls = [];
      avitoChatMessages = [];
      selectedAvitoChat = null;
      avitoStatus = 'Подключаю выбранный аккаунт…';
    });
    await _saveAvitoAccounts();
    await _connectAvito();
  }

  Future<void> _setupAvito() async {
    if (!canManageIntegrations) return;
    final name = TextEditingController(text: '');
    final clientId = TextEditingController();
    final clientSecret = TextEditingController();
    final webhook = TextEditingController();
    void disposeControllers() {
      name.dispose();
      clientId.dispose();
      clientSecret.dispose();
      webhook.dispose();
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => DashboardAlertDialog(
        title: const Text('Добавить аккаунт Avito'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Название аккаунта',
                  hintText: 'Например: Основной профиль',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: clientId,
                decoration: const InputDecoration(
                  labelText: 'Client ID',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: clientSecret,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Client secret',
                  prefixIcon: Icon(Icons.password_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: webhook,
                decoration: const InputDecoration(
                  labelText: 'Webhook URL — необязательно',
                  hintText: 'https://ваш-сервер.ru/avito/webhook',
                  prefixIcon: Icon(Icons.webhook_outlined),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Ключи получите в Avito: «Для профессионалов» → API. Webhook нужен для мгновенных сообщений, когда CRM закрыта.',
                style: TextStyle(fontSize: 12, color: _mutedTextColor),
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
            child: const Text('Подключить'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        clientId.text.trim().isEmpty ||
        clientSecret.text.trim().isEmpty) {
      disposeControllers();
      return;
    }
    try {
      final key =
          '${clientId.text.trim()}-${DateTime.now().millisecondsSinceEpoch}';
      avitoAccounts.add({
        'key': key,
        'name': name.text.trim().isEmpty
            ? 'Новый аккаунт Avito'
            : name.text.trim(),
        'clientId': clientId.text.trim(),
        'clientSecret': clientSecret.text.trim(),
        'webhook': webhook.text.trim(),
        'userId': '',
      });
      activeAvitoAccountKey = key;
      await _saveAvitoAccounts();
      await _connectAvito();
      if (avitoConnected &&
          webhook.text.trim().isNotEmpty &&
          avitoAccessToken != null) {
        await _avitoPost(
          Uri.parse('https://api.avito.ru/messenger/v3/webhook'),
          headers: _avitoHeaders(),
          body: jsonEncode({'url': webhook.text.trim()}),
        );
      }
      _audit(
        avitoConnected
            ? 'Подключена интеграция'
            : 'Ошибка подключения интеграции',
        'Интеграция',
        'Avito: ${name.text.trim().isEmpty ? 'Новый аккаунт Avito' : name.text.trim()}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось подключить Avito: '
              '${e.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
      CrmLogger.error('Avito setup failed', error: e, name: 'crm.avito');
    } finally {
      disposeControllers();
    }
  }

}
