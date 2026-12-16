// The state owns setState; these extensions organise its existing methods.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardOrders on _DashboardState {
  String _avitoOrderStatus(String status) => switch (status) {
    'on_confirmation' || 'confirming' => 'new',
    'ready_to_ship' => 'paid',
    'in_transit' => 'shipped',
    'on_return' => 'returned',
    'delivered' || 'closed' => 'done',
    'canceled' => 'canceled',
    'in_dispute' => 'paid',
    _ => 'new',
  };

  Future<Map<String, String>> _avitoOrderExtra(String id) async {
    const js =
        r'''(()=>{const b=document.body.innerText;const m=b.match(/Назовите номер заказа:\s*([\d\s]+)/);const lines=b.split('\n').map(s=>s.trim());let pvz='';for(const line of lines){if(/^г\s.+,\s*ул/i.test(line)){pvz=line;break;}}return JSON.stringify({barcode:m?m[1].replace(/\s+/g,''):'',pvz})})()''';
    final encoded = base64Encode(utf8.encode(js));
    final script =
        '''
tell application "Safari"
  launch
  make new document with properties {URL:"https://www.avito.ru/orders/$id?source=orders_list"}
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
    if (result.exitCode != 0) return const {};
    try {
      final data = jsonDecode(result.stdout.toString());
      if (data is Map) {
        return {
          'barcode': '${data['barcode'] ?? ''}',
          'pvz': '${data['pvz'] ?? ''}',
        };
      }
    } catch (_) {}
    return const {};
  }

  Future<Map<String, Map<String, String>>> _avitoOrderDetails(
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final extract = base64Encode(
      utf8.encode(
        r'''(()=>{const b=document.body.innerText;const m=b.match(/Назовите (?:номер заказа|этот номер):\s*([\d\s]+)/);const lines=b.split('\n').map(s=>s.trim());let pvz='';for(const l of lines){if(/^г\s.+,\s*ул/i.test(l)){pvz=l;break;}}const id=(location.pathname.match(/\/orders\/(\d+)/)||[])[1]||'';const itemIds=[...new Set((window.__crmOrderLinks||[]).map(u=>(String(u).match(/(?:\/|_)(\d{7,})(?:[/?#]|$)/)||[])[1]).filter(Boolean))];if(window.__crmOriginalOpen)window.open=window.__crmOriginalOpen;return JSON.stringify({id,barcode:m?m[1].replace(/\s+/g,''):'',pvz,itemIds:itemIds.join(',')})})()''',
      ),
    );
    final lines = StringBuffer();
    for (final id in ids) {
      final click = base64Encode(
        utf8.encode(
          "document.querySelector('a[href^=\"/orders/$id\"]')?.click()",
        ),
      );
      final order = orders.firstWhere((o) => o.id == 'avito-$id');
      final titleJson = jsonEncode(order.product);
      final capture = base64Encode(
        utf8.encode(
          '''(()=>{const title=$titleJson;const found=[...document.querySelectorAll("span")].filter(e=>e.textContent.trim()===title);window.__crmOrderLinks=[];window.__crmOriginalOpen=window.open;window.open=(url)=>{window.__crmOrderLinks.push(String(url));return null};if(found.length===1)found[0].click();return found.length})()''',
        ),
      );
      lines.writeln('''
  do JavaScript "eval(atob('$click'))" in t
  delay 5
  do JavaScript "eval(atob('$capture'))" in t
  delay 2
  set part to do JavaScript "eval(atob('$extract'))" in t
  set out to out & part & linefeed
  do JavaScript "history.back()" in t
  delay 2''');
    }
    final script =
        '''
tell application "Safari"
  launch
  make new document with properties {URL:"https://www.avito.ru/orders?source=sidebar"}
  set w to front window
  set miniaturized of w to true
  delay 9
  set t to current tab of w
  set out to ""
$lines
  close w
  return out
end tell
''';
    final result = await Process.run('osascript', [
      '-e',
      script,
    ]).timeout(Duration(seconds: 30 + ids.length * 12));
    if (result.exitCode != 0) return const {};
    final out = <String, Map<String, String>>{};
    for (final line in result.stdout.toString().split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      try {
        final data = jsonDecode(trimmed);
        if (data is Map && '${data['id'] ?? ''}'.isNotEmpty) {
          out['${data['id']}'] = {
            'barcode': '${data['barcode'] ?? ''}',
            'pvz': '${data['pvz'] ?? ''}',
            'itemIds': '${data['itemIds'] ?? ''}',
          };
        }
      } catch (_) {}
    }
    return out;
  }

  Future<void> _loadAvitoOrdersViaChrome() async {
    final uiContext = context;
    const url = 'https://www.avito.ru/orders?source=sidebar';
    final syncedBefore = ordersAvitoSyncedAt;
    final opened = Platform.isMacOS
        ? (await Process.run('open', ['-a', 'Google Chrome', url])).exitCode ==
              0
        : Platform.isWindows
        ? (await Process.run('cmd', [
                '/c',
                'start',
                '',
                'chrome',
                url,
              ])).exitCode ==
              0
        : await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть Chrome')),
        );
      return;
    }
    if (!uiContext.mounted) return;
    BuildContext? progress;
    unawaited(
      showDialog<void>(
        context: uiContext,
        barrierDismissible: false,
        builder: (ctx) {
          progress = ctx;
          return const DashboardAlertDialog(
            title: Text('Заказы Авито'),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Text('Открываю карточки товаров…'),
              ],
            ),
          );
        },
      ),
    );
    var completed = false;
    for (var attempt = 0; attempt < 300; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (ordersAvitoSyncedAt > syncedBefore) {
        completed = true;
        break;
      }
    }
    if (progress != null && progress!.mounted) Navigator.of(progress!).pop();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          completed
              ? 'Заказы обновлены. Артикулы сверены по карточкам объявлений.'
              : 'Chrome не завершил обновление за 2,5 минуты. Проверьте расширение.',
        ),
      ),
    );
  }

  Future<void> _loadAvitoOrdersViaSafari() async {
    if (!Platform.isMacOS) return;
    BuildContext? progress;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          progress = ctx;
          return const DashboardAlertDialog(
            title: Text('Заказы Авито'),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Text('Читаю заказы в Chrome…'),
              ],
            ),
          );
        },
      ),
    );
    try {
      const js =
          r'''(()=>{const rows=Array.from(document.querySelectorAll('[data-marker="order-row"]')).map(e=>{const a=e.querySelector('a[href^="/orders/"]');const href=a?a.getAttribute('href'):'';const m=href.match(/\/orders\/(\d+)/);const img=e.querySelector('img');return {id:m?m[1]:'',text:(e.innerText||'').replace(/\n+/g,' | '),title:img?(img.getAttribute('alt')||''):''};}).filter(r=>r.id);return JSON.stringify(rows)})()''';
      final encoded = base64Encode(utf8.encode(js));
      final script =
          '''
tell application "Safari"
  launch
  make new document with properties {URL:"https://www.avito.ru/orders?source=sidebar"}
  set w to front window
  set miniaturized of w to true
  delay 9
  set t to current tab of w
  set r to do JavaScript "eval(atob('$encoded'))" in t
  close w
  return r
end tell
''';
      final result = await Process.run('osascript', [
        '-e',
        script,
      ]).timeout(const Duration(minutes: 2));
      if (result.exitCode != 0) {
        throw StateError(CrmLogger.redact(result.stderr.toString()));
      }
      final rows = jsonDecode(result.stdout.toString());
      if (rows is! List) throw StateError('Не удалось прочитать заказы');
      final counts = _applyAvitoOrderRows(rows);
      // Штрихкоды для отправки: читаем страницы заказов, у которых их ещё нет.
      try {
        final loadedIds = rows
            .whereType<Map>()
            .map((r) => '${r['id'] ?? ''}')
            .toSet();
        final need = orders
            .where(
              (o) =>
                  o.source == 'avito' &&
                  loadedIds.contains(o.id.replaceFirst('avito-', '')) &&
                  (o.barcode.isEmpty || o.article.isEmpty),
            )
            .map((o) => o.id.replaceFirst('avito-', ''))
            .toList();
        if (need.isNotEmpty) {
          final details = await _avitoOrderDetails(need);
          for (final entry in details.entries) {
            final order = orders.firstWhere(
              (o) => o.id == 'avito-${entry.key}',
              orElse: () => Order(id: ''),
            );
            if (order.id.isEmpty) continue;
            if ('${entry.value['barcode'] ?? ''}'.isNotEmpty) {
              order.barcode = '${entry.value['barcode']}';
            }
            if ('${entry.value['pvz'] ?? ''}'.isNotEmpty) {
              order.pvz = '${entry.value['pvz']}';
            }
          }
        }
      } catch (error) {
        await _dbg('orders: barcode fetch failed ${error.runtimeType}');
      }
      ordersAvitoSyncedAt = DateTime.now().millisecondsSinceEpoch;
      await _saveCrmData();
      _enqueueCloudSnapshot('Заказ', 'Заказы из Авито (Chrome)');
      if (progress != null && progress!.mounted) {
        Navigator.of(progress!).pop();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Заказы Авито: получено ${rows.length}, новых ${counts.added}, '
            'обновлено ${counts.updated}',
          ),
        ),
      );
    } catch (error) {
      if (progress != null && progress!.mounted) {
        Navigator.of(progress!).pop();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось прочитать заказы в Chrome: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
    }
  }

  /// Применяет строки заказов Авито (id/text/title) к локальному списку.
  ///
  /// Используется и Safari-путём, и серверной загрузкой (fetchAvitoOrders),
  /// чтобы статусы, суммы и сроки разбирались одинаково на любом устройстве.
  /// Возвращает {added, updated}. Существующие barcode/pvz сохраняются.
  ({int added, int updated}) _applyAvitoOrderRows(List<dynamic> rows) {
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    var added = 0;
    var updated = 0;
    for (final raw in rows.whereType<Map>()) {
      final item = Map<String, dynamic>.from(raw);
      final avitoId = '${item['id'] ?? ''}';
      if (avitoId.isEmpty) continue;
      final text = '${item['text'] ?? ''}';
      final parts = text
          .split(' | ')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final flattenedStatus = RegExp(
        r'^(.*?)(?=\s+До\s+\d|\s+\d[\d\s\u00a0]*₽|\s+(?:Почта России|СДЭК|Яндекс Доставка|Boxberry|Авито)\b)',
        caseSensitive: false,
      ).firstMatch(text)?.group(1)?.trim();
      final statusText = parts.length > 1
          ? parts.first
          : (flattenedStatus?.isNotEmpty == true ? flattenedStatus! : text);
      final deadlineRaw = parts.firstWhere(
        (p) => p.startsWith('До ') || p.contains('срок доставки'),
        orElse: () => '',
      );
      final deadline = deadlineRaw
          .replaceFirst('Примерный срок доставки — ', '')
          .trim();
      final amountMatch = RegExp(r'([\d\s\u00a0]+)\s*₽').firstMatch(text);
      final amount = amountMatch == null
          ? 0.0
          : _excelNumber(amountMatch.group(1)!) ?? 0;
      final services = [
        'Почта России',
        'Яндекс Доставка',
        'СДЭК',
        'Boxberry',
        'DHL',
        'Авито',
      ];
      final listService = services.firstWhere(
        (s) => parts.contains(s) || text.contains(s),
        orElse: () => '',
      );
      final extractedService = '${item['shippingService'] ?? ''}'.trim();
      final service = extractedService.isNotEmpty
          ? extractedService
          : listService;
      // Номер для отправки (штрихкод) идёт в строке сразу после службы.
      var shippingCode = '';
      final serviceIndex = parts.indexOf(listService);
      if (serviceIndex >= 0 && serviceIndex + 1 < parts.length) {
        final candidate = parts[serviceIndex + 1].trim();
        final cleaned = candidate.replaceAll(RegExp(r'[\s\u00a0]'), '');
        if (RegExp(r'^[A-Za-zА-Яа-я0-9]{6,24}$').hasMatch(cleaned)) {
          shippingCode = cleaned;
        }
      }
      final isReturn =
          statusText.contains('Возврат') ||
          statusText.contains('Закрыт после возврата') ||
          statusText.contains('Заберите заказ');
      final status = statusText.contains('Отменён')
          ? 'canceled'
          : isReturn
          ? 'returned'
          : statusText.contains('Завершён') || statusText.contains('Закрыт')
          ? 'done'
          : statusText.contains('Едет') || statusText.contains('Ждёт выдачи')
          ? 'shipped'
          : 'new';
      final id = 'avito-$avitoId';
      final existingIndex = orders.indexWhere((o) => o.id == id);
      final existing = existingIndex >= 0 ? orders[existingIndex] : null;
      // Приоритет: полный штрихкод из карточки → номер из строки списка →
      // то, что уже сохранено в CRM.
      final serverBarcode = '${item['barcode'] ?? ''}'.trim();
      final barcode = serverBarcode.isNotEmpty
          ? serverBarcode
          : (shippingCode.isNotEmpty
                ? shippingCode
                : (existing?.barcode ?? ''));
      final pvz = '${item['pvz'] ?? ''}'.trim().isNotEmpty
          ? '${item['pvz']}'.trim()
          : (existing?.pvz ?? '');
      final order = Order(
        id: id,
        number: int.tryParse(avitoId) ?? 0,
        date: today,
        product: '${item['title'] ?? ''}',
        article: existing?.article ?? '',
        productId: existing?.productId ?? '',
        barcode: barcode,
        pvz: pvz,
        quantity: (item['quantity'] is num && (item['quantity'] as num) > 0)
            ? (item['quantity'] as num).toDouble()
            : existing?.quantity ?? 1,
        amount: amount,
        status: status,
        source: 'avito',
        comment: [statusText, if (service.isNotEmpty) service].join(' · '),
        avitoStatus: statusText,
        avitoDeadline: deadline,
        stockWrittenOff: existing?.stockWrittenOff ?? false,
        stockWriteOffAt: existing?.stockWriteOffAt ?? 0,
        saleProductId: existing?.saleProductId ?? '',
        inventoryProductId: existing?.inventoryProductId ?? '',
        updatedAt: now.millisecondsSinceEpoch,
      );
      if (existingIndex >= 0) {
        orders[existingIndex] = order;
        updated++;
      } else {
        orders.add(order);
        added++;
      }
    }
    // Historical imports could leave more than one local record for the same
    // Avito order. Keep one, preferring a resolved article over an empty copy.
    final uniqueOrders = <String, Order>{};
    for (final order in orders) {
      final saved = uniqueOrders[order.id];
      if (saved == null ||
          (saved.article.isEmpty && order.article.isNotEmpty) ||
          (saved.article.isEmpty == order.article.isEmpty &&
              order.updatedAt > saved.updatedAt)) {
        uniqueOrders[order.id] = order;
      }
    }
    if (uniqueOrders.length != orders.length) {
      orders
        ..clear()
        ..addAll(uniqueOrders.values);
    }
    return (added: added, updated: updated);
  }

  /// Обновляет заказы Авито через сервер VPS (headless-Chromium), чтобы
  /// обновлять их с телефона без Safari на Mac и без «Авито Доставки для
  /// бизнеса». Список применяется той же логикой, что и локальный Safari-путь,
  /// затем сохраняется локально и публикуется в облачный снимок.
  Future<void> _loadAvitoOrders() async {
    final uiContext = context;
    final clientId = await secretStore.read('avito_client_id') ?? '';
    final clientSecret = await secretStore.read('avito_client_secret') ?? '';
    if (clientId.isEmpty || clientSecret.isEmpty) {
      await _loadAvitoOrdersViaChrome();
      return;
    }
    if (!uiContext.mounted) return;
    BuildContext? progress;
    unawaited(
      showDialog<void>(
        context: uiContext,
        barrierDismissible: false,
        builder: (ctx) {
          progress = ctx;
          return const DashboardAlertDialog(
            title: Text('Заказы Авито'),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Text('Загружаю заказы…'),
              ],
            ),
          );
        },
      ),
    );
    try {
      final tokenResponse = await http
          .post(
            Uri.parse('https://api.avito.ru/token'),
            headers: const {
              'content-type': 'application/x-www-form-urlencoded',
            },
            body: {
              'grant_type': 'client_credentials',
              'client_id': clientId,
              'client_secret': clientSecret,
            },
          )
          .timeout(const Duration(seconds: 30));
      if (tokenResponse.statusCode != 200) {
        throw StateError(
          'Не удалось получить токен: ${tokenResponse.statusCode} ${tokenResponse.body}',
        );
      }
      final token = (jsonDecode(tokenResponse.body) as Map)['access_token'];
      if (token == null) throw StateError('В ответе нет access_token');
      final dateFrom =
          DateTime.now()
              .subtract(const Duration(days: 180))
              .millisecondsSinceEpoch ~/
          1000;
      final fetched = <Map<String, dynamic>>[];
      for (var page = 1; page <= 50; page++) {
        final uri = Uri.https('api.avito.ru', '/order-management/1/orders', {
          'page': '$page',
          'limit': '20',
          'dateFrom': '$dateFrom',
        });
        final response = await http
            .get(uri, headers: {'authorization': 'Bearer $token'})
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 403) {
          throw StateError(
            'API заказов работает только с «Авито Доставкой для бизнеса». '
            'Укажите реквизиты компании и подключите тариф в разделе '
            '«Авито Доставка» личного кабинета.',
          );
        }
        if (response.statusCode != 200) {
          throw StateError(
            'Ошибка заказов ${response.statusCode}: ${response.body}',
          );
        }
        final body = jsonDecode(response.body) as Map;
        final ordersJson = (body['orders'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        fetched.addAll(ordersJson);
        if (body['hasMore'] != true || ordersJson.isEmpty) break;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      var added = 0;
      var updated = 0;
      for (final raw in fetched) {
        final avitoId = '${raw['id']}';
        if (avitoId.isEmpty) continue;
        final items = (raw['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        final prices = raw['prices'] is Map
            ? Map<String, dynamic>.from(raw['prices'] as Map)
            : <String, dynamic>{};
        final delivery = raw['delivery'] is Map
            ? Map<String, dynamic>.from(raw['delivery'] as Map)
            : <String, dynamic>{};
        final buyer = delivery['buyerInfo'] is Map
            ? Map<String, dynamic>.from(delivery['buyerInfo'] as Map)
            : <String, dynamic>{};
        final title = items
            .map((item) => '${item['title'] ?? ''}')
            .where((value) => value.isNotEmpty)
            .join(', ');
        final quantity = items.fold<double>(
          0,
          (sum, item) => sum + ((item['count'] as num?)?.toDouble() ?? 0),
        );
        final createdAt = '${raw['createdAt'] ?? ''}';
        final id = 'avito-$avitoId';
        final index = orders.indexWhere((order) => order.id == id);
        final existing = index >= 0 ? orders[index] : null;
        final mapped = Order(
          id: id,
          number:
              int.tryParse('${raw['marketplaceId'] ?? avitoId}') ??
              int.tryParse(avitoId) ??
              0,
          date: createdAt.length >= 10 ? createdAt.substring(0, 10) : createdAt,
          customer: '${buyer['fullName'] ?? ''}',
          phone: '${buyer['phoneNumber'] ?? ''}',
          product: title,
          article: existing?.article ?? '',
          productId: existing?.productId ?? '',
          barcode: existing?.barcode ?? '',
          pvz: existing?.pvz ?? '',
          quantity: quantity == 0 ? 1 : quantity,
          amount:
              (prices['price'] as num?)?.toDouble() ??
              (prices['total'] as num?)?.toDouble() ??
              0,
          status: _avitoOrderStatus('${raw['status'] ?? ''}'),
          source: 'avito',
          comment: 'Статус Авито: ${raw['status'] ?? ''}',
          stockWrittenOff: existing?.stockWrittenOff ?? false,
          stockWriteOffAt: existing?.stockWriteOffAt ?? 0,
          saleProductId: existing?.saleProductId ?? '',
          inventoryProductId: existing?.inventoryProductId ?? '',
          updatedAt: now,
        );
        if (index >= 0) {
          orders[index] = mapped;
          updated++;
        } else {
          orders.add(mapped);
          added++;
        }
      }
      ordersAvitoSyncedAt = DateTime.now().millisecondsSinceEpoch;
      await _saveCrmData();
      _enqueueCloudSnapshot('Заказ', 'Заказы из Авито');
      if (progress != null && progress!.mounted) {
        Navigator.of(progress!).pop();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Заказы Авито: получено ${fetched.length}, новых $added, обновлено $updated',
          ),
        ),
      );
    } catch (error) {
      if (progress != null && progress!.mounted) {
        Navigator.of(progress!).pop();
      }
      final message = CrmLogger.redact(error.toString());
      if (message.contains('Авито Доставкой') || message.contains('403')) {
        await _loadAvitoOrdersViaChrome();
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка загрузки заказов: $message')),
        );
      }
    }
  }

  Future<Order?> _editOrder(Order? existing) async {
    final customer = TextEditingController(text: existing?.customer ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final product = TextEditingController(text: existing?.product ?? '');
    final article = TextEditingController(text: existing?.article ?? '');
    final barcode = TextEditingController(text: existing?.barcode ?? '');
    final pvz = TextEditingController(text: existing?.pvz ?? '');
    final quantity = TextEditingController(
      text: existing == null ? '1' : _orderQuantity(existing.quantity),
    );
    final amount = TextEditingController(
      text: existing == null ? '' : existing.amount.toStringAsFixed(0),
    );
    final comment = TextEditingController(text: existing?.comment ?? '');
    var status = existing?.status ?? 'new';
    var source = existing?.source ?? 'manual';
    final result = await showDialog<Order>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => DashboardAlertDialog(
          title: Text(
            existing == null ? 'Новый заказ' : 'Заказ №${existing.number}',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: customer,
                    decoration: const InputDecoration(labelText: 'Покупатель'),
                  ),
                  TextField(
                    controller: phone,
                    decoration: const InputDecoration(labelText: 'Телефон'),
                  ),
                  TextField(
                    controller: product,
                    decoration: const InputDecoration(labelText: 'Товар'),
                  ),
                  TextField(
                    controller: article,
                    decoration: const InputDecoration(labelText: 'Артикул'),
                  ),
                  TextField(
                    controller: barcode,
                    decoration: const InputDecoration(labelText: 'Штрихкод'),
                  ),
                  TextField(
                    controller: pvz,
                    decoration: const InputDecoration(labelText: 'ПВЗ / адрес'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: quantity,
                          decoration: const InputDecoration(
                            labelText: 'Количество',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: amount,
                          decoration: const InputDecoration(
                            labelText: 'Сумма, ₽',
                          ),
                        ),
                      ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'Статус'),
                    items: const [
                      DropdownMenuItem(value: 'new', child: Text('Новый')),
                      DropdownMenuItem(value: 'paid', child: Text('Оплачен')),
                      DropdownMenuItem(
                        value: 'shipped',
                        child: Text('Отправлен'),
                      ),
                      DropdownMenuItem(value: 'done', child: Text('Выполнен')),
                      DropdownMenuItem(
                        value: 'canceled',
                        child: Text('Отменён'),
                      ),
                      DropdownMenuItem(
                        value: 'returned',
                        child: Text('Возврат'),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => status = value ?? 'new'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: source,
                    decoration: const InputDecoration(labelText: 'Источник'),
                    items: const [
                      DropdownMenuItem(value: 'manual', child: Text('Вручную')),
                      DropdownMenuItem(value: 'avito', child: Text('Авито')),
                      DropdownMenuItem(value: 'wb', child: Text('Wildberries')),
                      DropdownMenuItem(value: 'ozon', child: Text('Ozon')),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => source = value ?? 'manual'),
                  ),
                  TextField(
                    controller: comment,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Комментарий'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final now = DateTime.now();
                final order = Order(
                  id: existing?.id ?? 'order-${now.microsecondsSinceEpoch}',
                  number:
                      existing?.number ??
                      (orders.isEmpty
                          ? 1
                          : orders
                                    .map((o) => o.number)
                                    .reduce((a, b) => a > b ? a : b) +
                                1),
                  date:
                      existing?.date ??
                      '${now.year.toString().padLeft(4, '0')}-'
                          '${now.month.toString().padLeft(2, '0')}-'
                          '${now.day.toString().padLeft(2, '0')}',
                  customer: customer.text.trim(),
                  phone: phone.text.trim(),
                  product: product.text.trim(),
                  article: article.text.trim(),
                  productId: existing?.productId ?? '',
                  barcode: barcode.text.trim(),
                  pvz: pvz.text.trim(),
                  quantity: _excelNumber(quantity.text) ?? 1,
                  amount: _excelNumber(amount.text) ?? 0,
                  status: status,
                  source: source,
                  comment: comment.text.trim(),
                  avitoStatus: existing?.avitoStatus ?? '',
                  avitoDeadline: existing?.avitoDeadline ?? '',
                  stockWrittenOff: existing?.stockWrittenOff ?? false,
                  stockWriteOffAt: existing?.stockWriteOffAt ?? 0,
                  saleProductId: existing?.saleProductId ?? '',
                  inventoryProductId: existing?.inventoryProductId ?? '',
                  updatedAt: now.millisecondsSinceEpoch,
                );
                Navigator.pop(dialogContext, order);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    customer.dispose();
    phone.dispose();
    product.dispose();
    article.dispose();
    barcode.dispose();
    pvz.dispose();
    quantity.dispose();
    amount.dispose();
    comment.dispose();
    return result;
  }

  String _orderQuantity(double value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString();

  String _orderStatusLabel(String status) => switch (status) {
    'paid' => 'Оплачен',
    'shipped' => 'Отправлен',
    'done' => 'Выполнен',
    'canceled' => 'Отменён',
    'returned' => 'Возврат',
    _ => 'Новый',
  };

  String _orderSourceLabel(String source) => switch (source) {
    'avito' => 'Авито',
    'wb' => 'WB',
    'ozon' => 'Ozon',
    _ => 'Вручную',
  };

  int get _activeOrdersCount {
    var count = 0;
    for (final order in orders) {
      final text = order.avitoStatus.toLowerCase();
      if (text.contains('закрыт после возврата')) continue;
      if (order.status == 'new' ||
          order.status == 'shipped' ||
          order.status == 'returned') {
        count++;
      }
    }
    return count;
  }

  Future<void> _showOrders() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => OrdersView(
        orders: orders,
        lastAvitoSync: ordersAvitoSyncedAt,
        onClose: () => Navigator.pop(dialogContext),
        onLoadAvito: () async {
          // Заказы собираются только локально через Safari на Mac: серверный
          // сборщик убран по требованию владельца (Авито блокирует IP VPS).
          await _loadAvitoOrders();
          if (mounted) setState(() {});
          return ordersAvitoSyncedAt;
        },
        onCreate: () async {
          final order = await _editOrder(null);
          if (order == null) return null;
          setState(() {
            orders.add(order);
          });
          await _saveCrmData();
          _enqueueCloudSnapshot('Заказ', 'Заказ №${order.number}');
          return order;
        },
        onEdit: (order) async {
          final updated = await _editOrder(order);
          if (updated == null) return null;
          setState(() {
            final index = orders.indexWhere((item) => item.id == updated.id);
            if (index >= 0) {
              orders[index] = updated;
            }
          });
          await _saveCrmData();
          _enqueueCloudSnapshot('Заказ', 'Заказ №${updated.number}');
          return updated;
        },
        onDelete: (order) async {
          setState(() {
            orders.removeWhere((item) => item.id == order.id);
            deletedOrderIds.add(order.id);
          });
          await _saveCrmData();
          _enqueueCloudSnapshot('Заказ', 'Удалён заказ №${order.number}');
        },
        onChanged: () {
          if (mounted) setState(() {});
        },
        onShowLabels: (labelOrders, title) =>
            showOrderLabels(context, labelOrders, title: title),
      ),
    );
  }
}
