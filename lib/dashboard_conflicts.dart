// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member
part of 'main.dart';

extension _DashboardConflicts on _DashboardState {
  Future<Map<String, dynamic>> _previewConflict(
    Map<String, dynamic> payload,
    List<Map<String, dynamic>> choices,
  ) async {
    final response = await http
        .post(
          Uri.parse(syncEndpoint),
          headers: {
            'content-type': 'application/json',
            'authorization': 'Bearer $syncToken',
          },
          body: jsonEncode({
            'operation': 'previewConflict',
            'sessionToken': syncToken,
            'scope': payload['scope'],
            'payload': payload,
            'choices': choices,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final result = jsonDecode(response.body);
    if (response.statusCode != 200 ||
        result is! Map ||
        result['error'] != null) {
      throw StateError(
        result is Map
            ? '${result['error'] ?? response.statusCode}'
            : 'Ошибка сервера',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> _syncHistoryRequest(
    Map<String, dynamic> body,
  ) async {
    final response = await http
        .post(
          Uri.parse(syncEndpoint),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({...body, 'sessionToken': syncToken}),
        )
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(response.body);
    if (response.statusCode != 200 || data is! Map || data['error'] != null) {
      throw StateError(
        data is Map
            ? '${data['error'] ?? response.statusCode}'
            : 'Ошибка сервера',
      );
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> _browseSyncHistory() async {
    const scopes = {
      'manualDeals': 'Сделки',
      'clients': 'Клиенты',
      'appointments': 'Записи',
      'finance': 'Финансы',
      'stock': 'Склад',
      'products': 'Товары',
      'orders': 'Заказы',
      'deliveries': 'Поставки',
      'serviceCatalog': 'Услуги',
      'workspace': 'Заметки и планы',
    };
    final scope = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('История версий'),
        children: scopes.entries
            .map(
              (e) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, e.key),
                child: Text(e.value),
              ),
            )
            .toList(),
      ),
    );
    if (scope == null || !mounted) return;
    try {
      final result = await _syncHistoryRequest({
        'operation': 'listRecordHistory',
        'scope': scope,
      });
      if (!mounted) return;
      final records = (result['records'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      final record = await showDialog<Map>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Записи в истории'),
          content: SizedBox(
            width: 480,
            height: 360,
            child: records.isEmpty
                ? const Center(child: Text('История пока пуста'))
                : ListView(
                    children: records
                        .map(
                          (r) => ListTile(
                            title: Text('${r['field']} · ${r['id']}'),
                            subtitle: Text(
                              '${r['changedAt']} · ${r['deleted'] == true ? 'Удалено' : r['actor']}',
                            ),
                            onTap: () => Navigator.pop(context, r),
                          ),
                        )
                        .toList(),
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
      if (record == null || !mounted) return;
      final history = await _syncHistoryRequest({
        'operation': 'recordHistory',
        'scope': scope,
        'field': record['field'],
        'id': record['id'],
      });
      if (!mounted) return;
      final versions = (history['history'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      final selected = await showDialog<Map>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Версии записи'),
          content: SizedBox(
            width: 480,
            height: 360,
            child: ListView(
              children: versions
                  .map(
                    (v) => ListTile(
                      title: Text('Версия ${v['version']} · ${v['actor']}'),
                      subtitle: SelectableText(
                        '${v['changedAt']}\n${jsonEncode(v['value'])}',
                      ),
                      onTap: () => Navigator.pop(context, v),
                    ),
                  )
                  .toList(),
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
      if (selected == null || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Восстановить версию?'),
          content: const Text(
            'Текущая версия записи будет заменена выбранной. История сохранится.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Восстановить'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final workspace = await _syncHistoryRequest({
        'operation': 'readWorkspace',
      });
      final revisions = workspace['revisions'] as Map;
      final revisionScope = scope == 'dashboardNotes' || scope == 'revenuePlans'
          ? 'workspace'
          : scope;
      await _syncHistoryRequest({
        'operation': 'restoreRecord',
        'scope': scope,
        'field': record['field'],
        'id': record['id'],
        'version': selected['version'],
        'expectedRevision': revisions[revisionScope] ?? 0,
      });
      await _refreshWorkspaceFromCloud();
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Версия восстановлена')));
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('История версий: $error')));
    }
  }

  Future<Object?> _editConflictValue(Object? initial) async {
    final controller = TextEditingController(
      text: initial is String ? initial : jsonEncode(initial),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Исправить значение'),
        content: TextField(controller: controller, maxLines: 5, minLines: 2),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return null;
    if (initial is String) return value;
    return jsonDecode(value);
  }

  Future<List<dynamic>> _recordHistory(String scope, List<dynamic> path) async {
    if (path.length < 2 || path[0] is! String || path[1] is! String) return [];
    try {
      final response = await http
          .post(
            Uri.parse(syncEndpoint),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({
              'operation': 'recordHistory',
              'sessionToken': syncToken,
              'scope': scope,
              'field': path[0],
              'id': path[1],
            }),
          )
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(response.body);
      return data is Map && data['history'] is List
          ? data['history'] as List
          : [];
    } catch (_) {
      return [];
    }
  }

  Future<String?> _chooseConflict(
    String title,
    Object? local,
    Object? remote, {
    List<dynamic> history = const [],
  }) {
    String format(Object? value) => value == null
        ? 'Удалено или отсутствует'
        : value is String
        ? value
        : const JsonEncoder.withIndent('  ').convert(value);
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'На этом устройстве',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SelectableText(format(local)),
                const SizedBox(height: 16),
                const Text(
                  'На сервере',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SelectableText(format(remote)),
                if (history.isNotEmpty)
                  ...history
                      .whereType<Map>()
                      .take(20)
                      .map(
                        (entry) => ListTile(
                          dense: true,
                          title: Text(
                            'Версия ${entry['version']} · ${entry['actor']}',
                          ),
                          subtitle: Text('${entry['changedAt']}'),
                          onTap: () => Navigator.pop(
                            context,
                            'history:${history.indexOf(entry)}',
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Позже'),
          ),
          if (!title.contains('всего раздела'))
            TextButton(
              onPressed: () => Navigator.pop(context, 'edit'),
              child: const Text('Изменить вручную'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'remote'),
            child: const Text('Принять серверную'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'local'),
            child: const Text('Оставить локальную'),
          ),
        ],
      ),
    );
  }

  Future<void> _autoResolveSyncConflicts() async {
    if (_autoReviewRunning || pendingChangesSyncing) return;
    final candidates = localChangeQueue.items
        .where((e) => e.needsReview && !_autoReviewedChanges.contains(e.id))
        .toList();
    if (candidates.isEmpty) return;
    _autoReviewRunning = true;
    try {
      for (final item in candidates) {
        if (!mounted || !localChangeQueue.items.contains(item)) continue;
        final scope = item.payload['scope']?.toString() ?? '';
        if (scope.isEmpty) continue;
        final generation = localChangeQueue.localGeneration;
        try {
          final preview = await _previewConflict(item.payload, []);
          _autoReviewedChanges.add(item.id);
          if (mounted &&
              generation == localChangeQueue.localGeneration &&
              preview['alreadyApplied'] == true) {
            localChangeQueue.removeAccepted([item.id]);
            await _saveCrmData();
            continue;
          }
          if (!mounted ||
              generation != localChangeQueue.localGeneration ||
              preview['baseAvailable'] != true ||
              (preview['paths'] as List? ?? const []).isNotEmpty ||
              preview['merged'] is! Map)
            continue;
          // Only combine a scope when its latest local snapshot is the one reviewed.
          final sameScope = localChangeQueue.items.where(
            (e) => e.payload['scope'] == scope,
          );
          if (sameScope.isEmpty || !identical(sameScope.last, item)) continue;
          final merged = Map<String, dynamic>.from(preview['merged'] as Map)
            ..['baseRevision'] = preview['revision']
            ..['mergeProtocol'] = 1;
          localChangeQueue.resolveScope(scope, merged);
          await _saveCrmData();
        } catch (_) {
          // Network failures are retried on the next poll.
        }
      }
    } finally {
      _autoReviewRunning = false;
    }
  }

  Future<void> _reviewSyncConflicts() async {
    final scopes = localChangeQueue.items
        .where((e) => e.needsReview)
        .map((e) => e.payload['scope']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toSet();
    for (final scope in scopes) {
      if (!mounted) return;
      final generation = localChangeQueue.localGeneration;
      final item = localChangeQueue.items.lastWhere(
        (e) => e.payload['scope'] == scope,
      );
      try {
        final preview = await _previewConflict(item.payload, []);
        if (!mounted) return;
        final choices = <Map<String, dynamic>>[];
        Map<String, dynamic> resolved;
        if (preview['baseAvailable'] != true) {
          final choice = await _chooseConflict(
            '$scope · исходная версия недоступна. Выбор для всего раздела',
            item.payload,
            preview['remote'],
          );
          if (choice == null || !mounted) return;
          resolved = Map<String, dynamic>.from(
            choice == 'local' ? item.payload : preview['remote'] as Map,
          );
        } else {
          for (final entry
              in (preview['paths'] as List? ?? const []).whereType<Map>()) {
            final path = List<dynamic>.from(entry['path'] as List);
            final history = await _recordHistory(scope, path);
            if (!mounted) return;
            final choice = await _chooseConflict(
              path.join(' / '),
              entry['local'],
              entry['remote'],
              history: history,
            );
            if (choice == null || !mounted) return;
            if (choice == 'edit') {
              final edited = await _editConflictValue(entry['local']);
              if (edited == null || !mounted) return;
              choices.add({'path': path, 'choice': 'custom', 'value': edited});
            } else if (choice.startsWith('history:')) {
              final index = int.parse(choice.substring(8));
              dynamic value = (history[index] as Map)['value'];
              for (final part in path.skip(2)) {
                if (value is Map) {
                  value = value[part];
                } else if (value is List &&
                    part is int &&
                    part < value.length) {
                  value = value[part];
                } else {
                  value = null;
                  break;
                }
              }
              choices.add({'path': path, 'choice': 'custom', 'value': value});
            } else {
              choices.add({'path': path, 'choice': choice});
            }
          }
          final result = choices.isEmpty
              ? preview
              : await _previewConflict(item.payload, choices);
          if (!mounted) return;
          if (result['revision'] != preview['revision'] ||
              result['merged'] is! Map) {
            throw StateError(
              'Серверная версия изменилась. Откройте проверку снова.',
            );
          }
          resolved = Map<String, dynamic>.from(result['merged'] as Map);
        }
        if (generation != localChangeQueue.localGeneration) {
          throw StateError(
            'Локальные данные изменились. Откройте проверку снова.',
          );
        }
        resolved['baseRevision'] = preview['revision'];
        resolved['mergeProtocol'] = 1;
        localChangeQueue.resolveScope(scope, resolved);
        await _saveCrmData();
      } catch (error) {
        if (mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Проверка конфликта: $error')));
        return;
      }
    }
    await _syncPendingChanges();
    await _refreshWorkspaceFromCloud();
    if (mounted) setState(() {});
  }
}
