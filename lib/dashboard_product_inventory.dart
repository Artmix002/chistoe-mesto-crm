// The state owns setState; these extensions organise its existing methods.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardProductInventory on _DashboardState {
  Future<void> _exportProductsExcel() async {
    if (!_canEdit('stock')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет прав на экспорт товаров')),
        );
      }
      return;
    }
    try {
      final bytes = buildProductsExcel(products, deliveries);
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
        '${dir.path}/crm-products-${DateTime.now().millisecondsSinceEpoch}.xlsx',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Экспортировано: ${file.path}')));
      }
    } catch (error) {
      CrmLogger.error(
        'Ошибка экспорта Excel',
        error: error,
        name: 'crm.products',
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ошибка экспорта: $error')));
      }
    }
  }

  Future<void> _importAvitoExcel() async {
    if (!_canEdit('stock')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет прав на импорт товаров')),
        );
      }
      return;
    }
    const group = XTypeGroup(label: 'Excel Авито', extensions: ['xlsx']);
    final file = await openFile(acceptedTypeGroups: const [group]);
    if (file == null) return;
    List<AvitoExportRow> rows;
    try {
      rows = parseAvitoExport(await file.readAsBytes());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось прочитать файл: $error')),
        );
      }
      return;
    }
    if (rows.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('В файле не найдена выгрузка объявлений Авито'),
          ),
        );
      }
      return;
    }
    final service = _authService;
    final session = _session;
    if (!mounted) return;
    final totalPhotos = service != null && session != null
        ? rows.fold<int>(0, (sum, row) => sum + row.photos.take(10).length)
        : 0;
    final totalWork = rows.length + totalPhotos;
    var doneWork = 0;
    var cancelled = false;
    final progress = ValueNotifier<double>(0);
    final status = ValueNotifier<String>('Сопоставляю объявления…');
    BuildContext? progressContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          progressContext = ctx;
          return DashboardAlertDialog(
            title: const Text('Импорт Авито'),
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
                onPressed: () {
                  cancelled = true;
                  status.value = 'Останавливаю…';
                },
                child: const Text('Остановить'),
              ),
            ],
          );
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    void tick(String text) {
      if (totalWork <= 0) return;
      doneWork++;
      progress.value = (doneWork / totalWork).clamp(0.0, 1.0);
      status.value = text;
    }

    var matched = 0;
    var descriptions = 0;
    var photos = 0;
    var prices = 0;
    final unmatched = <String>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var index = 0; index < rows.length; index++) {
      if (cancelled) break;
      final row = rows[index];
      Product? product;
      for (final item in products) {
        if (item.avitoItemId == row.avitoId) {
          product = item;
          break;
        }
      }
      if (product == null) {
        final sku = normalizeSku(row.article);
        if (sku.isNotEmpty) {
          for (final item in products) {
            if (item.sku == sku) {
              product = item;
              break;
            }
          }
        }
      }
      if (product == null) {
        unmatched.add(row.article.isEmpty ? row.avitoId : row.article);
        tick('Объявление ${index + 1} из ${rows.length}');
        continue;
      }
      product
        ..avitoItemId = row.avitoId
        ..marketplace = 'avito'
        ..updatedAt = now;
      if (row.description.isNotEmpty) {
        product.description = row.description;
        descriptions++;
      }
      if (row.title.isNotEmpty && product.name.trim().isEmpty) {
        product.name = row.title;
      }
      final price = _excelNumber(row.price);
      if (price != null && price > 0) {
        product
          ..marketplacePrice = price
          ..myPriceOverride = price;
        prices++;
      }
      if (row.category.isNotEmpty) product.category = row.category;
      if (row.attributes.isNotEmpty) {
        product.attributes = row.attributes;
        final size = row.attributes['Размер'];
        if (size != null && size.trim().isNotEmpty) {
          product.size = size.trim();
        }
      }
      if (row.photos.isNotEmpty && service != null && session != null) {
        final uploaded = <String>[];
        for (final photo in row.photos.take(10)) {
          if (cancelled) break;
          try {
            final response = await http
                .get(
                  Uri.parse(photo),
                  headers: const {'user-agent': 'Mozilla/5.0'},
                )
                .timeout(const Duration(seconds: 20));
            if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
              uploaded.add(
                await service.uploadPhoto(session.token, response.bodyBytes),
              );
            }
          } catch (_) {}
          tick('Фото объявления ${index + 1}');
        }
        if (uploaded.isNotEmpty) {
          product.photos = uploaded;
          photos += uploaded.length;
        }
      }
      matched++;
      tick('Объявление ${index + 1} из ${rows.length}');
    }
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Импорт выгрузки Авито');
    if (progressContext != null && progressContext!.mounted) {
      Navigator.of(progressContext!).pop();
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Импорт Авито завершён'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Объявлений в файле: ${rows.length}'),
              if (cancelled)
                const Text(
                  'Импорт остановлен',
                  style: TextStyle(color: Colors.orange),
                ),
              Text('Сопоставлено с товарами: $matched'),
              Text('Описаний сохранено: $descriptions'),
              Text('Цен обновлено: $prices'),
              Text('Фото добавлено товарам: $photos'),
              if (unmatched.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Не найдено товаров: ${unmatched.length}'),
                const SizedBox(height: 4),
                Text(
                  unmatched.take(10).join(', '),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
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
        ],
      ),
    );
  }

  Future<void> _importProductsExcel() async {
    try {
      await _runProductsImport();
    } catch (error) {
      CrmLogger.error(
        'Ошибка импорта Excel',
        error: error,
        name: 'crm.products',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Ошибка импорта: ${CrmLogger.redact(error.toString())}',
            ),
          ),
        );
      }
    }
  }

  double? _excelNumber(String value) {
    var text = value.trim();
    if (text.isEmpty) return null;
    text = text.replaceAll(RegExp(r'[\s\u00a0\u202f]'), '');
    text = text.replaceAll(
      RegExp(r'(₽|руб\.?|р\.|шт\.?|%|RUB)', caseSensitive: false),
      '',
    );
    text = text.replaceAll(RegExp(r'[^0-9,.\-]'), '');
    if (text.isEmpty || text == '-' || text == '.' || text == ',') return null;
    if (text.contains(',') && text.contains('.')) {
      if (text.lastIndexOf(',') > text.lastIndexOf('.')) {
        text = text.replaceAll('.', '').replaceAll(',', '.');
      } else {
        text = text.replaceAll(',', '');
      }
    } else if (text.contains(',')) {
      text = text.replaceAll(',', '.');
    }
    return double.tryParse(text);
  }

  Future<void> _runProductsImport() async {
    if (!_canEdit('stock')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет прав на импорт товаров')),
        );
      }
      return;
    }
    const group = XTypeGroup(label: 'Excel', extensions: ['xlsx']);
    final file = await openFile(acceptedTypeGroups: const [group]);
    if (file == null) return;
    final rows = parseProductsExcel(await file.readAsBytes());
    if (rows.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('В файле нет товаров')));
      }
      return;
    }
    double number(String? value) => _excelNumber(value ?? '') ?? 0;
    bool validNumber(String value) {
      final text = value.trim().toLowerCase();
      if (text.isEmpty ||
          text == '-' ||
          text == '—' ||
          text == '–' ||
          text == 'нет' ||
          text == 'н/д' ||
          text == 'nd') {
        return true;
      }
      final parsed = _excelNumber(value);
      return parsed != null && parsed >= 0;
    }

    final invalid = <int>{};
    final errors = <String>[];
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      final line = index + 2;
      final name = (row['Название'] ?? '').trim();
      if (name.isEmpty) {
        errors.add('Строка $line: не указано название');
        invalid.add(index);
        continue;
      }
      if (!validNumber(row['Количество'] ?? '') ||
          !validNumber(row['Себестоимость'] ?? '') ||
          !validNumber(row['Цена маркетплейса'] ?? '') ||
          !validNumber(row['Цена продажи'] ?? '')) {
        errors.add('Строка $line: некорректное число');
        invalid.add(index);
        continue;
      }
      final id = (row['ID'] ?? '').trim();
      final sku = normalizeSku((row['Артикул'] ?? '').trim());
      final knownId = id.isNotEmpty && products.any((p) => p.id == id);
      if (!knownId && sku.isNotEmpty) {
        final matches = products.where((p) => p.sku == sku).length;
        if (matches > 1) {
          errors.add(
            'Строка $line: артикул «$sku» встречается несколько раз — укажите ID',
          );
          invalid.add(index);
        }
      }
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Импорт товаров'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Строк в файле: ${rows.length}'),
                Text('Будет импортировано: ${rows.length - invalid.length}'),
                if (selectedDeliveryId.isNotEmpty)
                  const Text(
                    'Товары без номера поставки попадут в выбранную поставку',
                    style: TextStyle(fontSize: 12),
                  ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Ошибок: ${errors.length}',
                    style: const TextStyle(color: Colors.red),
                  ),
                  for (final error in errors.take(10))
                    Text(error, style: const TextStyle(fontSize: 12)),
                  if (errors.length > 10) const Text('…'),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: rows.length == invalid.length
                ? null
                : () => Navigator.pop(dialogContext, true),
            child: const Text('Импортировать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var added = 0;
    var updated = 0;
    final createdDeliveries = <Delivery>[];
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      if (invalid.contains(rowIndex)) continue;
      final row = rows[rowIndex];
      final sku = normalizeSku((row['Артикул'] ?? '').trim());
      final name = (row['Название'] ?? '').trim();
      Product? target;
      final importedId = (row['ID'] ?? '').trim();
      if (importedId.isNotEmpty) {
        for (final p in products) {
          if (p.id == importedId) {
            target = p;
            break;
          }
        }
      }
      if (target == null && sku.isNotEmpty) {
        for (final p in products) {
          if (p.sku == sku) {
            target = p;
            break;
          }
        }
      }
      if (target == null && sku.isEmpty) {
        for (final p in products) {
          if (p.sku.isEmpty && p.name == name) {
            target = p;
            break;
          }
        }
      }
      final isNew = target == null;
      final p =
          target ??
          Product(
            id: 'product-${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          );
      p.name = name;
      p.sku = sku;
      p.category = (row['Категория'] ?? '').trim().isEmpty
          ? 'Без категории'
          : row['Категория']!.trim();
      p.size = (row['Размер'] ?? '').trim();
      p.quantity = number(row['Количество']);
      final cost = (row['Себестоимость'] ?? '').trim();
      p.costPrice = cost.isEmpty ? null : number(cost);
      p.marketplacePrice = number(row['Цена маркетплейса']);
      p.marketplaceUrl = (row['Ссылка'] ?? '').trim();
      final market = (row['Маркетплейс'] ?? '').trim().toLowerCase();
      p.marketplace = market.contains('ozon')
          ? 'ozon'
          : market.contains('wb') || market.contains('wildberries')
          ? 'wb'
          : '';
      final discount = (row['Скидка %'] ?? '').trim();
      p.discountPercent = discount.isEmpty ? 30 : number(discount);
      final myPrice = (row['Моя цена'] ?? '').trim();
      p.myPriceOverride = myPrice.isEmpty ? null : number(myPrice);
      p.status = productStatusValue(row['Статус'] ?? '');
      p.sold = p.status == 'sold';
      p.salePrice = number(row['Цена продажи']);
      final deliveryNumber = (row['Поставка №'] ?? '').trim().replaceAll(
        RegExp(r'\D'),
        '',
      );
      p.deliveryId = '';
      if (deliveryNumber.isNotEmpty) {
        for (final d in deliveries) {
          if ('${d.number}' == deliveryNumber) {
            p.deliveryId = d.id;
            break;
          }
        }
        if (p.deliveryId.isEmpty) {
          final numberValue = int.tryParse(deliveryNumber);
          if (numberValue != null) {
            final created = Delivery(
              id: 'delivery-${DateTime.now().microsecondsSinceEpoch}',
              number: numberValue,
              name: (row['Поставка'] ?? '').trim().isEmpty
                  ? 'Поставка $numberValue'
                  : row['Поставка']!.trim(),
              totalCost: number(row['Стоимость поставки']),
              trackItemCost: true,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            );
            deliveries.add(created);
            createdDeliveries.add(created);
            p.deliveryId = created.id;
          }
        }
      }
      if (p.deliveryId.isEmpty &&
          deliveryNumber.isEmpty &&
          selectedDeliveryId.isNotEmpty) {
        p.deliveryId = selectedDeliveryId;
      }
      p.photos = (row['Фото'] ?? '')
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(10)
          .toList();
      p.updatedAt = DateTime.now().millisecondsSinceEpoch;
      if (isNew) {
        products.add(p);
        added++;
      } else {
        updated++;
      }
    }
    _normalizeProductSkus();
    _mergeDuplicateDeliveries(persist: false);
    if (createdDeliveries.isNotEmpty) {
      selectedDeliveryId = createdDeliveries.first.id;
    }
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Импорт товаров');
    if (createdDeliveries.isNotEmpty) {
      _enqueueCloudSnapshot('Поставка', 'Импорт поставок');
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Импорт: добавлено $added, обновлено $updated')),
      );
    }
  }

  Future<void> _applyProductReconciliation(
    List<ProductReconciliation> changes,
  ) async {
    if (!_canEdit('stock') || changes.isEmpty) return;
    final before = captureProductState(products);
    final now = DateTime.now();
    final movedToStock = <Product>[];
    for (final change in changes) {
      final product = products.cast<Product?>().firstWhere(
        (item) => item?.id == change.productId,
        orElse: () => null,
      );
      if (product == null) continue;
      final statusChanged = product.status != change.status;
      final quantityChanged =
          (product.quantity - change.actualQuantity).abs() > .0001;
      if (!statusChanged && !quantityChanged) continue;
      if (product.sold && change.status != 'sold') {
        final history = product.sales.isEmpty
            ? [legacyProductSale(product)]
            : product.sales;
        product.sales = [
          for (final s in history)
            ProductSale.fromJson({...s.toJson(), 'refunded': true}),
        ];
      }
      product
        ..quantity = change.actualQuantity
        ..status = change.status
        ..sold = change.status == 'sold'
        ..soldAt = change.status == 'sold' ? now.millisecondsSinceEpoch : 0
        ..salePrice = change.status == 'sold' ? product.myPrice : 0
        ..updatedAt = now.millisecondsSinceEpoch;
      product.recordStatusEvent(change.status, change.actualQuantity, at: now);
      if (change.status == 'in_stock') movedToStock.add(product);
    }
    for (final product in movedToStock) {
      if (products.any((item) => item.id == product.id)) {
        _mergeReturnedUnitIntoStock(product);
      }
    }
    recordProductOperation(products, before, 'Сверка остатков');
    setState(() {});
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Сверка остатков');
  }

  void _mergeReturnedUnitIntoStock(Product moved) {
    if (moved.status != 'in_stock' || moved.sku.trim().isEmpty) return;
    final target = products.cast<Product?>().firstWhere(
      (candidate) =>
          candidate != null &&
          candidate.id != moved.id &&
          candidate.status == 'in_stock' &&
          candidate.sku.trim() == moved.sku.trim() &&
          candidate.deliveryId == moved.deliveryId,
      orElse: () => null,
    );
    if (target == null) return;
    target
      ..quantity += moved.quantity
      ..updatedAt = DateTime.now().millisecondsSinceEpoch;
    final events = [...target.statusEvents, ...moved.statusEvents]
      ..sort((a, b) => a.at.compareTo(b.at));
    target.statusEvents = events;
    target.sales = {
      for (final sale in [...target.sales, ...moved.sales]) sale.id: sale,
    }.values.toList();
    target.operations = productOperations([target, moved]);
    if (target.statusEvents.length > 50) {
      target.statusEvents = target.statusEvents.sublist(
        target.statusEvents.length - 50,
      );
    }
    products.removeWhere((product) => product.id == moved.id);
  }

  Future<void> _undoProductOperation(Map<String, dynamic> operation) async {
    if (!_canEdit('stock')) return;
    undoProductOperation(products, operation);
    attachAvitoExpenses(
      products,
      _avitoExpenseState,
      '${_activeAvitoAccount?['userId'] ?? ''}',
    );
    setState(() {});
    await _saveCrmData();
    _enqueueCloudSnapshot(
      'Товар на продажу',
      'Отмена операции ${operation['id']}',
    );
  }

  Future<void> _allocateProductCost(
    String deliveryId,
    double total,
    ProductCostMethod method,
    Map<String, double> preview,
  ) async {
    if (!_canEdit('stock')) return;
    final rows =
        products
            .where((p) => p.deliveryId == deliveryId && p.quantity > 0)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final current = allocateDeliveryCost(rows, total, method);
    if (current.length != preview.length ||
        current.entries.any((e) => preview[e.key] != e.value))
      throw StateError('Товары изменились. Откройте предпросмотр заново.');
    final before = captureProductState(products);
    for (final p in rows) {
      p.costPrice = current[p.id];
      p.sales = [
        for (final sale in p.sales)
          ProductSale.fromJson({...sale.toJson(), 'unitCost': current[p.id]}),
      ];
      p.updatedAt = DateTime.now().millisecondsSinceEpoch;
    }
    recordProductOperation(products, before, 'Распределение закупки');
    setState(() {});
    await _saveCrmData();
    _enqueueCloudSnapshot(
      'Товар на продажу',
      'Распределение закупки поставки $deliveryId',
    );
  }

  Future<void> _changeProductStatus(Product item, String status) async {
    if (!_canEdit('stock') || item.status == status || item.quantity <= 0)
      return;
    if (!_productStatusBusy.add(item.id)) return;
    try {
      ProductSale? sale;
      if (status == 'sold') {
        await _refreshProductAvitoExpenses(force: true);
        if (!mounted) return;
        sale = await showProductSaleDialog(context, item, products: products);
        if (sale == null || !mounted) return;
      }
      if (!products.contains(item) ||
          (sale != null && sale.quantity > item.quantity)) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Остаток изменился. Откройте товар заново.'),
            ),
          );
        return;
      }
      final before = captureProductState(products);
      final moved = moveProductUnits(
        products,
        item,
        status,
        sale?.quantity ??
            ((item.sold || item.status == 'sold')
                ? item.quantity
                : item.quantity <= 1
                ? item.quantity
                : 1),
        sale: sale,
        at: sale == null ? null : DateTime.parse(sale.date),
      );
      _mergeReturnedUnitIntoStock(moved);
      recordProductOperation(
        products,
        before,
        status == 'sold'
            ? 'Продажа'
            : status == 'shipped'
            ? 'Отправление'
            : status == 'returned'
            ? 'Возврат'
            : 'Возврат в наличие',
      );
      setState(() {});
      await _saveCrmData();
      _enqueueCloudSnapshot('Товар на продажу', 'Статус товара ${item.sku}');
    } finally {
      _productStatusBusy.remove(item.id);
    }
  }

  Future<void> _editProductSale(ProductSale sale) async {
    if (!_canEdit('stock')) return;
    final owner = products
        .where(
          (p) =>
              p.sales.any((s) => s.id == sale.id) ||
              sale.id == 'legacy:${p.id}',
        )
        .firstOrNull;
    if (owner == null) return;
    final edited = await showProductSaleDialog(
      context,
      owner,
      initial: sale,
      products: products,
    );
    if (edited == null || !mounted) return;
    final before = captureProductState(products);
    setState(() {
      owner.sales = [...owner.sales.where((s) => s.id != sale.id), edited];
      if (!edited.refunded && owner.status == 'sold') {
        owner.salePrice = edited.unitPrice;
        owner.soldAt = DateTime.parse(edited.date).millisecondsSinceEpoch;
      }
      owner.updatedAt = DateTime.now().millisecondsSinceEpoch;
    });
    recordProductOperation(products, before, 'Изменение продажи');
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Расходы продажи ${sale.sku}');
  }

  Future<void> _deleteProduct(Product item) async {
    if (!_canEdit('stock')) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Удалить товар?'),
        content: Text(item.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    products.removeWhere((value) => value.id == item.id);
    deletedProductIds.add(item.id);
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Товар ${item.id}');
  }
}
