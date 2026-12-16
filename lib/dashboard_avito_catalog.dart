// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAvitoCatalog on _DashboardState {
  Future<void> _dbg(String message) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/crm_debug.log');
      final line = '${DateTime.now().toIso8601String()} $message\n';
      await file.writeAsString(line, mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  /// Загружает справочник категорий Авито с сервера и кэширует локально.
  /// Вызывается при входе и после ручного обновления в настройках.
  Future<void> _refreshAvitoCatalog({bool force = false}) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return;
    if (avitoCatalogLoaded && !force) return;
    final started = DateTime.now();
    await _dbg('catalog: start (force=$force)');
    try {
      final result = await service.avitoCatalog(session.token);
      await _dbg(
        'catalog: response ${DateTime.now().difference(started).inMilliseconds} ms',
      );
      if (result['ok'] != true) return;
      final parsed = AvitoCatalogData.fromJson(result);
      if (parsed.categories.isEmpty && !force) return;
      avitoCatalogData = parsed;
      avitoCatalogLoaded = true;
      avitoCatalogErrors = (result['errorCount'] as num?)?.toInt() ?? 0;
      // Категории есть, а дерева нет — подтягиваем его одним запросом.
      if (parsed.tree.isEmpty && !_treeLoadRequested) {
        _treeLoadRequested = true;
        unawaited(_loadAvitoCatalogTree());
      }
      await prefs.setInt(
        'crm_avito_catalog_at',
        DateTime.now().millisecondsSinceEpoch,
      );
      await prefs.setString(
        'crm_avito_catalog',
        jsonEncode({
          'categories': result['categories'],
          'tree': result['tree'],
        }),
      );
      if (mounted) setState(() {});
    } catch (error) {
      await _dbg(
        'catalog: ERROR ${error.runtimeType} '
        '${DateTime.now().difference(started).inMilliseconds} ms',
      );
      // Офлайн: пробуем кэш из prefs.
      await _restoreAvitoCatalogFromCache();
    }
  }

  Future<void> _restoreAvitoCatalogFromCache() async {
    if (avitoCatalogLoaded) return;
    final raw = prefs.getString('crm_avito_catalog') ?? '';
    if (raw.isEmpty) return;
    try {
      final parsed = AvitoCatalogData.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      avitoCatalogData = parsed;
      // Без дерева пошаговый выбор категорий невозможен — грузим заново.
      avitoCatalogLoaded = parsed.tree.isNotEmpty;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  /// Ключи Авито: сначала отдельные поля, иначе — из списка аккаунтов
  /// (в старых версиях ключи хранились только там).
  Future<({String id, String secret})> _avitoCredentials() async {
    final id = await secretStore.read('avito_client_id') ?? '';
    final secret = await secretStore.read('avito_client_secret') ?? '';
    if (id.isNotEmpty && secret.isNotEmpty) return (id: id, secret: secret);
    final raw = await secretStore.read('avito_accounts') ?? '';
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            final cid = '${item['clientId'] ?? ''}'.trim();
            final csec = '${item['clientSecret'] ?? ''}'.trim();
            if (cid.isNotEmpty && csec.isNotEmpty) {
              return (id: cid, secret: csec);
            }
          }
        }
      } catch (_) {}
    }
    return (id: '', secret: '');
  }

  // --- Локальный кэш справочника Авито на Mac ---------------------------
  // Канал до VPS нестабилен, поэтому всё, что уже загружали, сохраняем на
  // диск: повторные открытия категорий и полей идут без сети.
  Future<Directory> _avitoCacheDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/crm_avito_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<dynamic> _readAvitoCache(String name) async {
    try {
      final dir = await _avitoCacheDir();
      final file = File('${dir.path}/$name.json');
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeAvitoCache(String name, Object value) async {
    try {
      final dir = await _avitoCacheDir();
      await File(
        '${dir.path}/$name.json',
      ).writeAsString(jsonEncode(value), flush: true);
    } catch (_) {}
  }

  /// Скачивает дерево категорий в локальный кэш: сначала корень, затем
  /// по уровням. Каждый ответ маленький, поэтому работает даже на слабом
  /// канале. Поля категорий кэшируются отдельно, по мере использования.
  Future<void> _preloadAvitoTree() async {
    if (preloadingTree) return;
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return;
    setState(() {
      preloadingTree = true;
      preloadDone = 0;
      preloadTotal = 1;
    });
    final visited = <String>{};
    final queue = <String>[''];
    try {
      while (queue.isNotEmpty) {
        final parent = queue.removeAt(0);
        if (visited.contains(parent)) continue;
        visited.add(parent);
        final cacheName = 'children_${parent.isEmpty ? 'root' : parent}';
        List<dynamic> items = const [];
        final cached = await _readAvitoCache(cacheName);
        if (cached is List) {
          items = cached;
        } else {
          final result = await service.avitoCatalogChildren(
            session.token,
            parent: parent,
          );
          final raw = result['items'];
          if (raw is! List) continue;
          items = raw;
          await _writeAvitoCache(cacheName, raw);
        }
        for (final item in items) {
          if (item is Map && item['hasChildren'] == true) {
            final slug = '${item['slug'] ?? ''}';
            if (slug.isNotEmpty) queue.add(slug);
          }
        }
        if (mounted) {
          setState(() {
            preloadDone = visited.length;
            preloadTotal = visited.length + queue.length;
          });
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Дерево категорий сохранено в кэш: '
              '${visited.length} узлов. Категории открываются без сети.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Закачка прервалась: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => preloadingTree = false);
    }
  }

  /// Загружает поля одной категории с сервера (точечно, быстро).
  Future<AvitoCatalogData?> _loadAvitoCategoryFields(String slug) async {
    final service = _authService;
    final session = _session;
    final current = avitoCatalogData;
    if (service == null || session == null || current == null) return current;
    bool needsSizes(List<AvitoField> fields) => fields.any(
      (field) =>
          field.tag == 'Size' &&
          field.content.any(
            (content) =>
                content.fieldType == 'select' && content.values.isEmpty,
          ),
    );
    final existing = current.fields[slug] ?? const <AvitoField>[];
    if (existing.isNotEmpty && !needsSizes(existing)) return current;
    final cached = await _readAvitoCache('fields_$slug');
    if (cached is List) {
      final parsedCached = cached
          .whereType<Map>()
          .map((e) => AvitoField.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (!needsSizes(parsedCached)) {
        final cachedResult = current.withFields(slug, parsedCached);
        avitoCatalogData = cachedResult;
        if (mounted) setState(() {});
        return cachedResult;
      }
    }
    final fieldStarted = DateTime.now();
    await _dbg('fields: start $slug');
    try {
      final result = await service.avitoCatalog(session.token, slug: slug);
      await _dbg(
        'fields: ok $slug '
        '${DateTime.now().difference(fieldStarted).inMilliseconds} ms',
      );
      if (result['ok'] != true) return current;
      final node = result['fields'];
      final rawFields = node is Map ? node['fields'] : null;
      final parsed = (rawFields is List ? rawFields : const [])
          .whereType<Map>()
          .map((e) => AvitoField.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
      final enriched = await _loadAvitoSizeOptions(parsed);
      final updated = current.withFields(slug, enriched);
      avitoCatalogData = updated;
      await _writeAvitoCache(
        'fields_$slug',
        enriched.map((f) => f.toJson()).toList(),
      );
      if (mounted) setState(() {});
      return updated;
    } catch (_) {
      return current;
    }
  }

  Future<List<AvitoField>> _loadAvitoSizeOptions(
    List<AvitoField> fields,
  ) async {
    final missing = fields.where(
      (field) =>
          field.tag == 'Size' &&
          field.content.any(
            (content) =>
                content.fieldType == 'select' &&
                content.values.isEmpty &&
                content.valuesLinkJson.isNotEmpty,
          ),
    );
    if (missing.isEmpty) return fields;
    try {
      String? token = avitoAccessToken;
      if (!_usesServerAvitoProxy) {
        final credentials = await _avitoCredentials();
        if (credentials.id.isEmpty || credentials.secret.isEmpty) {
          if (token == null || token.isEmpty || token == 'server-managed') {
            return fields;
          }
        } else {
          final response = await http
              .post(
                Uri.https('api.avito.ru', '/token'),
                body: {
                  'grant_type': 'client_credentials',
                  'client_id': credentials.id,
                  'client_secret': credentials.secret,
                },
              )
              .timeout(const Duration(seconds: 30));
          if (response.statusCode != 200) return fields;
          final body = jsonDecode(response.body);
          token = body is Map ? body['access_token']?.toString() : null;
          if (token == null || token.isEmpty) return fields;
        }
      }
      final result = <AvitoField>[];
      for (final field in fields) {
        final contents = <AvitoFieldContent>[];
        for (final content in field.content) {
          var values = content.values;
          final uri = Uri.tryParse(content.valuesLinkJson);
          if (field.tag == 'Size' &&
              content.fieldType == 'select' &&
              values.isEmpty &&
              uri != null &&
              uri.scheme == 'https' &&
              uri.host == 'api.avito.ru' &&
              uri.path.startsWith('/autoload/v1/user-docs/node/')) {
            final response = await _avitoGet(
              uri,
              headers: {'Authorization': 'Bearer ${token ?? ''}'},
            );
            if (response.statusCode == 200) {
              dynamic decoded = jsonDecode(response.body);
              if (decoded is Map && decoded['result'] is Map) {
                decoded = decoded['result'];
              }
              if (decoded is Map) decoded = decoded['values'];
              if (decoded is List) values = decoded;
            }
          }
          contents.add(
            AvitoFieldContent(
              fieldType: content.fieldType,
              dataType: content.dataType,
              required: content.required,
              values: values,
              valuesLinkJson: content.valuesLinkJson,
            ),
          );
        }
        result.add(
          AvitoField(tag: field.tag, label: field.label, content: contents),
        );
      }
      return result;
    } catch (_) {
      return fields;
    }
  }

  /// Быстро загружает дерево категорий (если поля уже есть, полный синк
  /// не нужен — достаточно одного запроса к API).
  Future<bool> _loadAvitoCatalogTree() async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return false;
    final credentials = await _avitoCredentials();
    if (credentials.id.isEmpty || credentials.secret.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Сначала введите Client ID и Client Secret Авито'),
          ),
        );
      }
      return false;
    }
    final treeStarted = DateTime.now();
    await _dbg('tree: start');
    try {
      final result = await service.avitoCatalogTree(
        session.token,
        clientId: credentials.id,
        clientSecret: credentials.secret,
      );
      await _dbg(
        'tree: ok ${DateTime.now().difference(treeStarted).inMilliseconds} ms',
      );
      if (result['ok'] != true) {
        throw StateError('${result['error'] ?? 'не удалось загрузить дерево'}');
      }
      await _refreshAvitoCatalog(force: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Дерево категорий загружено: ${result['categories']} категорий',
            ),
          ),
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось загрузить дерево: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
      return false;
    }
  }

  /// Полностью обновляет справочник каталога Авито через VPS (владелец).
  Future<bool> _syncAvitoCatalogFromVps({bool onlyFailed = false}) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return false;
    final credentials = await _avitoCredentials();
    if (credentials.id.isEmpty || credentials.secret.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Сначала введите Client ID и Client Secret Авито'),
          ),
        );
      }
      return false;
    }
    try {
      final result = await service.avitoCatalogSync(
        session.token,
        clientId: credentials.id,
        clientSecret: credentials.secret,
        onlyFailed: onlyFailed,
      );
      if (result['ok'] != true) {
        throw StateError(
          '${result['error'] ?? 'Сервер не смог обновить каталог'}',
        );
      }
      await _refreshAvitoCatalog(force: true);
      if (mounted) {
        final errors = (result['errorCount'] as num?)?.toInt() ?? 0;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Каталог Авито: ${result['categories']} категорий, '
              'полей загружено ${result['fields']}'
              '${errors > 0 ? ', не удалось: $errors (можно повторить)' : ''}',
            ),
          ),
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось обновить каталог: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
      return false;
    }
  }

}
