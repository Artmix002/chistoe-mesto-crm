// The state owns setState; these extensions organise its existing methods.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardProducts on _DashboardState {
  Widget _products() {
    unawaited(_refreshProductAvitoExpenses());
    unawaited(_refreshProductsFromCloud());
    return ProductsPage(
      items: products,
      deliveries: deliveries,
      selectedDeliveryId: selectedDeliveryId,
      draft: productDraft,
      canEdit: _canEdit('stock'),
      onSelectDelivery: (id) => setState(() => selectedDeliveryId = id),
      onNewDelivery: () => unawaited(_editDelivery()),
      onEditDelivery: (delivery) => unawaited(_editDelivery(delivery)),
      onDeleteDelivery: _deleteDelivery,
      onStatusChanged: (item, status) =>
          unawaited(_changeProductStatus(item, status)),
      onExportExcel: _exportProductsExcel,
      onImportExcel: _importProductsExcel,
      onImportAvito: _importAvitoExcel,
      onBulkUpdate: _bulkUpdateProducts,
      onReconcile: _applyProductReconciliation,
      onUndoOperation: _undoProductOperation,
      onAllocateCost: _allocateProductCost,
      onSalePriceChanged: _updateProductSalePrice,
      onEditSale: _editProductSale,
      onSale: _applySale,
      onAvitoSync: _syncWithAvito,
      onRefreshFromServer: () => _refreshProductsFromCloud(force: true),
      onAvitoSettings: _showAvitoSettings,
      onAvitoCatalog: _showAvitoCatalogDialog,
      onAvitoStats: _refreshAvitoStats,
      onAvitoInventory: _showAvitoInventory,
      onAvitoPrices: _refreshAvitoRealPrices,
      onOrders: _showOrders,
      activeOrdersCount: _activeOrdersCount,
      onStartProduct: _startProduct,
      onImportFromAvito: _importProductFromAvito,
      onSaveProduct: (item) => unawaited(_saveProduct(item)),
      onDeleteProduct: _deleteProduct,
      onCloseDraft: _closeProductDraft,
      onEditProduct: (item) =>
          unawaited(_openProductEditor(item, isNew: false)),
      mediaBaseUrl: syncEndpoint,
      onUploadPhotos: _uploadProductPhotos,
      feedSkus: feedSkus,
      feedSkusLoaded: feedSkusLoaded,
      catalog: avitoCatalogData,
      catalogLoaded: avitoCatalogLoaded,
    );
  }

  Future<List<String>> _uploadProductPhotos(List<XFile> files) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return const [];
    final urls = <String>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Фото больше 8 МБ пропущено')),
          );
        }
        continue;
      }
      try {
        urls.add(await service.uploadPhoto(session.token, bytes));
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Не удалось загрузить фото: $error')),
          );
        }
      }
    }
    return urls;
  }

  Future<void> _importProductFromAvito() async {
    if (!_canEdit('stock')) return;
    final links = TextEditingController();
    final urls = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Добавить товары с Авито'),
        content: SizedBox(
          width: 540,
          child: TextField(
            controller: links,
            autofocus: true,
            minLines: 5,
            maxLines: 10,
            decoration: const InputDecoration(
              labelText: 'Ссылки на ваши объявления Авито',
              hintText:
                  'По одной ссылке в строке. Можно вставить сразу список.',
              alignLabelWithHint: true,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton.icon(
            onPressed: () {
              final parsed = prepareAvitoImports(
                links.text,
                products.map((p) => p.avitoItemId),
              );
              if (parsed.urls.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Нет новых объявлений. Проверьте ссылки: повторы и уже добавленные товары пропускаются.',
                    ),
                  ),
                );
                return;
              }
              Navigator.pop(dialogContext, parsed.urls);
            },
            icon: const Icon(Icons.cloud_download_outlined),
            label: const Text('Импортировать'),
          ),
        ],
      ),
    );
    links.dispose();
    if (urls == null || urls.isEmpty) return;

    final drafts = <Product>[];
    final failed = <String>[];
    for (var index = 0; index < urls.length; index++) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('Авито: ${index + 1} из ${urls.length}'),
        ),
      );
      final imported = await _importProductFromAvitoUrl(urls[index]);
      if (imported == null) failed.add(urls[index]);
      if (imported != null &&
          !drafts.any((p) => p.avitoItemId == imported.avitoItemId)) {
        if ([
          ...products,
          ...drafts,
        ].any((p) => skuEquals(p.sku, imported.sku))) {
          imported.sku = nextProductSku(
            [...products, ...drafts].map((p) => p.sku),
          );
        }
        drafts.add(imported);
      }
    }
    if (!mounted) return;
    if (failed.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (c) => DashboardAlertDialog(
          title: Text('Получено ${drafts.length} из ${urls.length}'),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: SelectableText(
                'Не удалось загрузить следующие объявления. Скопируйте ссылки, чтобы повторить импорт:\n\n${failed.join('\n')}',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Продолжить'),
            ),
          ],
        ),
      );
    }
    if (!mounted || drafts.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductImportReview(
          items: drafts,
          existing: products,
          deliveries: deliveries,
          mediaBaseUrl: syncEndpoint,
          onEdit: (p) => _openProductEditor(p, isNew: true, draftOnly: true),
          onSave: (selected) async {
            for (final p in selected) {
              if (products.any(
                (other) =>
                    other.avitoItemId == p.avitoItemId ||
                    skuEquals(other.sku, p.sku),
              )) {
                throw StateError(
                  'Товар ${p.sku} уже добавлен. Проверьте список.',
                );
              }
            }
            setState(() => products.addAll(selected));
            await _saveCrmData();
            _enqueueCloudSnapshot(
              'Товар на продажу',
              'Импорт ${selected.length} товаров с Авито',
            );
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Chrome and its extension accept one page-import request at a time, so a
  /// batch deliberately goes through the supplied links sequentially.
  Future<Product?> _importProductFromAvitoUrl(String url) async {
    final uiContext = context;
    if (!_canEdit('stock')) return null;

    final itemId = _avitoIdFromUrl(url);
    if (itemId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Вставьте ссылку на объявление Авито')),
        );
      }
      return null;
    }
    if (products.any((product) => product.avitoItemId == itemId)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Это объявление уже связано с товаром')),
        );
      }
      return null;
    }

    final completer = Completer<_AvitoListingImport>();
    _avitoImportRequestId = 'import-${DateTime.now().microsecondsSinceEpoch}';
    _avitoImportItemId = itemId;
    _avitoImportCompleter = completer;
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
      _avitoImportCompleter = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть Google Chrome')),
        );
      }
      return null;
    }

    await Future<void>.delayed(const Duration(seconds: 3));
    final expectedExtensionUrl = _avitoExtensionLastUrl;
    final extensionIsConnected =
        DateTime.now().millisecondsSinceEpoch - _avitoExtensionLastSeenAt <
            const Duration(seconds: 15).inMilliseconds &&
        _avitoIdFromUrl(expectedExtensionUrl) == itemId;
    if (!extensionIsConnected) {
      _avitoImportCompleter = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Расширение Chrome не подключилось к карточке. Перезагрузите расширение и страницу Авито.',
            ),
          ),
        );
      }
      return null;
    }

    if (!uiContext.mounted) return null;
    BuildContext? progressContext;
    unawaited(
      showDialog<void>(
        context: uiContext,
        barrierDismissible: false,
        builder: (dialogContext) {
          progressContext = dialogContext;
          return const DashboardAlertDialog(
            content: SizedBox(
              width: 330,
              child: Row(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(width: 16),
                  Flexible(child: Text('Получаю данные объявления из Chrome…')),
                ],
              ),
            ),
          );
        },
      ),
    );
    try {
      final listing = await completer.future.timeout(
        const Duration(seconds: 75),
      );
      if (listing.title.trim().isEmpty) {
        throw StateError('В объявлении не найдено название товара');
      }
      // Category labels displayed on a listing are human-readable. Resolve
      // them to the Autoload slug before opening the editor, so its required
      // Avito fields and allowed values are immediately available.
      if (avitoCatalogData == null) await _refreshAvitoCatalog();
      final importedCategory = await _resolveImportedAvitoCategory(listing);
      final photoUrls = await _uploadAvitoListingPhotos(listing.photos);
      if (progressContext?.mounted == true)
        Navigator.of(progressContext!).pop();

      final sourceSku = listing.article.trim();
      final sku =
          sourceSku.isNotEmpty &&
              !products.any((product) => skuEquals(product.sku, sourceSku))
          ? sourceSku
          : nextProductSku(products.map((product) => product.sku));
      final product = Product(
        id: 'product-${DateTime.now().microsecondsSinceEpoch}',
        name: listing.title.trim(),
        sku: sku,
        category: importedCategory.name,
        size: _avitoImportedSize(listing.attributes),
        description: listing.description,
        attributes: {
          'avito_slug': importedCategory.slug,
          ..._mapImportedAvitoAttributes(
            listing.attributes,
            importedCategory.slug,
          ),
        },
        marketplace: 'avito',
        marketplaceUrl: listing.itemUrl,
        avitoItemId: listing.itemId,
        marketplacePrice: listing.price,
        price: listing.price,
        discountPercent: 0,
        quantity: 1,
        photo: photoUrls.isEmpty ? '' : photoUrls.first,
        photos: photoUrls,
        deliveryId: selectedDeliveryId,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      if (!mounted) return null;
      return product;
    } on TimeoutException {
      if (progressContext?.mounted == true)
        Navigator.of(progressContext!).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Нет ответа от расширения Chrome. Откройте расширение и обновите страницу объявления.',
            ),
          ),
        );
      }
    } catch (error) {
      if (progressContext?.mounted == true)
        Navigator.of(progressContext!).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось получить объявление: $error')),
        );
      }
    } finally {
      if (identical(_avitoImportCompleter, completer)) {
        _avitoImportCompleter = null;
        _avitoImportRequestId = null;
        _avitoImportItemId = null;
      }
    }
    return null;
  }

  String _normalizeAvitoMatchText(String value) => value
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^a-zа-я0-9]+'), '');

  /// Finds the Autoload category represented by the breadcrumb on an Avito
  /// listing. We intentionally only accept an exact normalized match: a wrong
  /// category is worse than leaving a product for the user to choose.
  Future<({String name, String slug})> _resolveImportedAvitoCategory(
    _AvitoListingImport listing,
  ) async {
    final catalog = avitoCatalogData;
    final fallback = listing.category.trim().isEmpty
        ? 'Без категории'
        : listing.category.trim();
    if (catalog == null) return (name: fallback, slug: '');

    final candidates = <String>{
      if (listing.category.trim().isNotEmpty) listing.category.trim(),
      ...listing.categoryPath.reversed,
    };
    for (final candidate in candidates) {
      final needle = _normalizeAvitoMatchText(candidate);
      if (needle.isEmpty) continue;
      for (final category in catalog.categories) {
        if (_normalizeAvitoMatchText(category.name) == needle) {
          await _loadAvitoCategoryFields(category.slug);
          return (name: category.name, slug: category.slug);
        }
      }
    }
    return (name: fallback, slug: '');
  }

  /// Keeps all parsed characteristics, and additionally maps common label
  /// variations from the public listing to the labels used by Autoload.
  Map<String, String> _mapImportedAvitoAttributes(
    Map<String, String> source,
    String slug,
  ) {
    final result = <String, String>{
      for (final entry in source.entries)
        if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
    };
    final fields = avitoCatalogData?.fields[slug] ?? const <AvitoField>[];
    final byNormalizedName = <String, String>{
      for (final entry in result.entries)
        _normalizeAvitoMatchText(entry.key): entry.value,
    };
    const aliases = <String, List<String>>{
      'марка': ['бренд', 'производитель'],
      'бренд': ['марка', 'производитель'],
      'размер': ['размеродежды', 'размеробуви'],
      'состояние': ['состояниетовара'],
      'пол': ['длякого', 'гендер'],
    };
    for (final field in fields) {
      final normalized = _normalizeAvitoMatchText(field.label);
      var value = byNormalizedName[normalized];
      for (final alias in aliases[normalized] ?? const <String>[]) {
        value ??= byNormalizedName[alias];
      }
      if (value != null && value.trim().isNotEmpty) {
        result[field.label] = value.trim();
      }
    }
    return result;
  }

  String _avitoImportedSize(Map<String, String> attributes) {
    for (final entry in attributes.entries) {
      if (_normalizeAvitoMatchText(entry.key).startsWith('размер') &&
          entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    return '';
  }

  Future<List<String>> _uploadAvitoListingPhotos(List<String> photoUrls) async {
    final service = _authService;
    final session = _session;
    if (service == null || session == null) return const [];
    final uploaded = <String>[];
    for (final photoUrl in photoUrls.take(10)) {
      try {
        final response = await http
            .get(
              Uri.parse(photoUrl),
              headers: const {'user-agent': 'Mozilla/5.0'},
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          uploaded.add(
            await service.uploadPhoto(session.token, response.bodyBytes),
          );
        }
      } catch (_) {
        // Other photos still make the imported product usable.
      }
    }
    return uploaded;
  }

  void _startProduct() {
    if (!_canEdit('stock')) return;
    final draft = Product(
      id: 'product-${DateTime.now().microsecondsSinceEpoch}',
      name: '',
      sku: nextProductSku(products.map((item) => item.sku)),
      quantity: 1,
      deliveryId: selectedDeliveryId,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    unawaited(_openProductEditor(draft, isNew: true));
  }

  /// Открывает полноэкранный редактор товара.
  Future<void> _openProductEditor(
    Product product, {
    required bool isNew,
    bool draftOnly = false,
  }) async {
    final uiContext = context;
    if (!_canEdit('stock')) return;
    await _dbg(
      'editor: open (isNew=$isNew, catalog=${avitoCatalogData == null ? "null" : avitoCatalogData!.categories.length} cats, tree=${avitoCatalogData?.tree.length ?? -1})',
    );
    if (!uiContext.mounted) return;
    if (avitoCatalogData == null) unawaited(_refreshAvitoCatalog());
    await Navigator.of(uiContext).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductEditorScreen(
          product: product,
          isNew: isNew,
          catalog: avitoCatalogData,
          catalogLoaded: avitoCatalogLoaded,
          onLoadCatalog: () async {
            // Дерево и категории уже на сервере: быстрый запрос, без API Авито.
            await _refreshAvitoCatalog(force: true);
            if (avitoCatalogData == null || avitoCatalogData!.tree.isEmpty) {
              await _loadAvitoCatalogTree();
            }
            return avitoCatalogData;
          },
          onLoadFields: _loadAvitoCategoryFields,
          onLoadCategories: (String parent) async {
            final cacheName = 'children_${parent.isEmpty ? 'root' : parent}';
            final cached = await _readAvitoCache(cacheName);
            if (cached is List) {
              return cached
                  .whereType<Map>()
                  .map(
                    (item) => (
                      name: '${item['name'] ?? ''}',
                      slug: '${item['slug'] ?? ''}',
                      hasChildren: item['hasChildren'] == true,
                      hasFields: item['hasFields'] == true,
                    ),
                  )
                  .toList(growable: false);
            }
            final service = _authService;
            final session = _session;
            if (service == null || session == null) return const [];
            final result = await service.avitoCatalogChildren(
              session.token,
              parent: parent,
            );
            final items = result['items'];
            if (items is! List) return const [];
            final parsed = items
                .whereType<Map>()
                .map(
                  (item) => (
                    name: '${item['name'] ?? ''}',
                    slug: '${item['slug'] ?? ''}',
                    hasChildren: item['hasChildren'] == true,
                    hasFields: item['hasFields'] == true,
                  ),
                )
                .toList(growable: false);
            await _writeAvitoCache(cacheName, [
              for (final item in parsed)
                {
                  'name': item.name,
                  'slug': item.slug,
                  'hasChildren': item.hasChildren,
                  'hasFields': item.hasFields,
                },
            ]);
            return parsed;
          },
          onSearchCategories: (String query) async {
            final service = _authService;
            final session = _session;
            if (service == null || session == null) return const [];
            final result = await service.avitoCatalogSearch(
              session.token,
              query,
            );
            final items = result['items'];
            if (items is! List) return const [];
            return items
                .whereType<Map>()
                .map(
                  (item) => (
                    name: '${item['name'] ?? ''}',
                    slug: '${item['slug'] ?? ''}',
                    hasChildren: false,
                    hasFields: true,
                  ),
                )
                .toList(growable: false);
          },
          deliveries: deliveries,
          mediaBaseUrl: syncEndpoint,
          onSave: draftOnly ? (_) async {} : _saveProduct,
          isSkuTaken: (value) => products.any(
            (other) =>
                other.id != product.id &&
                skuEquals(other.sku, value) &&
                (isNew || !skuEquals(value, product.sku)),
          ),
          onDelete: isNew ? null : _deleteProduct,
          onUploadPhotos: _uploadProductPhotos,
          onSyncCatalog: () async {
            final hasTree = (avitoCatalogData?.tree ?? const []).isNotEmpty;
            if (!hasTree) {
              await _loadAvitoCatalogTree();
            } else {
              await _syncAvitoCatalogFromVps();
            }
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _closeProductDraft() {
    setState(() => productDraft = null);
    unawaited(prefs.remove('crm_product_draft'));
  }

  Future<void> _saveProduct(Product item) async {
    final index = products.indexWhere((value) => value.id == item.id);
    if (index >= 0) {
      products[index] = item;
    } else {
      products.add(item);
    }
    if (productDraft?.id == item.id) productDraft = item;
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Товар ${item.id}');
  }

  void _normalizeProductSkus() {
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    for (final product in products) {
      final normalized = normalizeSku(product.sku);
      if (normalized != product.sku) {
        product
          ..sku = normalized
          ..updatedAt = now;
        changed = true;
      }
    }
    if (!changed) return;
    localChangeQueue.enqueue(
      entity: 'Товар на продажу',
      details: 'Нумерация артикулов',
      payload: _syncPayload('Товар на продажу'),
    );
    unawaited(
      prefs.setString(
        'crm_products',
        jsonEncode(products.map((p) => p.toJson()).toList()),
      ),
    );
    unawaited(
      prefs.setString('pending_changes', jsonEncode(localChangeQueue.toJson())),
    );
  }

  bool _mergeDuplicateDeliveries({bool persist = true}) {
    final winners = <int, Delivery>{};
    for (final delivery in deliveries) {
      final current = winners[delivery.number];
      if (current == null || delivery.totalCost > current.totalCost) {
        winners[delivery.number] = delivery;
      }
    }
    if (winners.length == deliveries.length) return false;
    final winnerIds = winners.values.map((d) => d.id).toSet();
    final remap = <String, String>{
      for (final delivery in deliveries)
        if (!winnerIds.contains(delivery.id))
          delivery.id: winners[delivery.number]!.id,
    };
    deliveries
      ..clear()
      ..addAll(deliveries.where((d) => winnerIds.contains(d.id)));
    deletedDeliveryIds.addAll(remap.keys);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final product in products) {
      final replacement = remap[product.deliveryId];
      if (replacement != null) {
        product
          ..deliveryId = replacement
          ..updatedAt = now;
      }
    }
    final selectedReplacement = remap[selectedDeliveryId];
    if (selectedReplacement != null) selectedDeliveryId = selectedReplacement;
    if (persist) {
      unawaited(_saveCrmData());
      _enqueueCloudSnapshot('Поставка', 'Объединены дубли поставок');
      _enqueueCloudSnapshot('Товар на продажу', 'Объединены дубли поставок');
    }
    return true;
  }

  Future<void> _deleteDelivery(Delivery delivery) async {
    if (!_canEdit('stock')) return;
    final count = products.where((p) => p.deliveryId == delivery.id).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Удалить поставку?'),
        content: Text(
          count == 0
              ? 'Поставка #${delivery.number} будет удалена.'
              : 'Поставка #${delivery.number} будет удалена. Товары ($count) останутся в каталоге без поставки.',
        ),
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
    deliveries.removeWhere((d) => d.id == delivery.id);
    deletedDeliveryIds.add(delivery.id);
    for (final product in products.where((p) => p.deliveryId == delivery.id)) {
      product.deliveryId = '';
    }
    if (selectedDeliveryId == delivery.id) selectedDeliveryId = '';
    await _saveCrmData();
    _enqueueCloudSnapshot('Поставка', 'Поставка ${delivery.id}');
    _enqueueCloudSnapshot('Товар на продажу', 'Товары поставки ${delivery.id}');
  }

  Future<void> _editDelivery([Delivery? existing]) async {
    if (!_canEdit('stock')) return;
    final name = TextEditingController(text: existing?.name ?? '');
    final date = TextEditingController(
      text: existing?.date ?? DateTime.now().toIso8601String().split('T').first,
    );
    final supplier = TextEditingController(text: existing?.supplier ?? '');
    final comment = TextEditingController(text: existing?.comment ?? '');
    final cost = TextEditingController(
      text: existing == null || existing.totalCost == 0
          ? ''
          : '${existing.totalCost}',
    );
    var trackCost = existing?.trackItemCost ?? true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => DashboardAlertDialog(
          title: Text(
            existing == null ? 'Новая поставка' : 'Изменить поставку',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Название'),
                  ),
                  TextField(
                    controller: date,
                    decoration: const InputDecoration(
                      labelText: 'Дата (ГГГГ-ММ-ДД)',
                    ),
                  ),
                  TextField(
                    controller: supplier,
                    decoration: const InputDecoration(labelText: 'Поставщик'),
                  ),
                  TextField(
                    controller: comment,
                    decoration: const InputDecoration(labelText: 'Комментарий'),
                  ),
                  TextField(
                    controller: cost,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Стоимость поставки, ₽',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Учитывать себестоимость товаров'),
                    value: trackCost,
                    onChanged: (value) =>
                        setDialogState(() => trackCost = value),
                  ),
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
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final number =
        existing?.number ??
        (deliveries.isEmpty
            ? 1
            : deliveries.map((d) => d.number).reduce((a, b) => a > b ? a : b) +
                  1);
    final delivery = Delivery(
      id: existing?.id ?? 'delivery-${DateTime.now().microsecondsSinceEpoch}',
      number: number,
      name: name.text.trim(),
      date: date.text.trim(),
      supplier: supplier.text.trim(),
      comment: comment.text.trim(),
      totalCost: double.tryParse(cost.text.trim().replaceAll(',', '.')) ?? 0,
      trackItemCost: trackCost,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final index = deliveries.indexWhere((d) => d.id == delivery.id);
    if (index >= 0) {
      deliveries[index] = delivery;
    } else {
      deliveries.insert(0, delivery);
    }
    setState(() => selectedDeliveryId = delivery.id);
    await _saveCrmData();
    _enqueueCloudSnapshot('Поставка', 'Поставка ${delivery.id}');
  }

  Future<void> _updateProductSalePrice(Product product, double price) async {
    if (!_canEdit('stock') || price < 0) return;
    final before = captureProductState(products);
    setState(() {
      final old =
          product.sales.where((s) => !s.refunded).firstOrNull ??
          legacyProductSale(product);
      product.sales = [
        ...product.sales.where((s) => s.id != old.id),
        ProductSale.fromJson({...old.toJson(), 'unitPrice': price}),
      ];
      product
        ..salePrice = price
        ..sold = true
        ..status = 'sold'
        ..soldAt = product.soldAt > 0
            ? product.soldAt
            : DateTime.now().millisecondsSinceEpoch
        ..updatedAt = DateTime.now().millisecondsSinceEpoch;
    });
    recordProductOperation(products, before, 'Изменение цены продажи');
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Цена продажи ${product.sku}');
  }

  Future<void> _applySale(List<Product> targets, double percent) async {
    if (!_canEdit('stock') || targets.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = 0;
    for (final product in targets) {
      if (percent <= 0) {
        if (product.saleBasePrice > 0) {
          product.marketplacePrice = product.saleBasePrice;
        }
        product
          ..salePercent = 0
          ..saleBasePrice = 0
          ..myPriceOverride = null
          ..updatedAt = now;
        changed++;
        continue;
      }
      final base = product.saleBasePrice > 0
          ? product.saleBasePrice
          : product.marketplacePrice;
      if (base <= 0) continue;
      product
        ..saleBasePrice = base
        ..salePercent = percent
        ..marketplacePrice = base * (1 - percent / 100)
        ..myPriceOverride = base * (1 - percent / 100)
        ..updatedAt = now;
      changed++;
    }
    setState(() {});
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Распродажа');
    var apiUpdated = 0;
    try {
      final token = await _avitoAccessToken();
      for (final product in targets) {
        final itemId = int.tryParse(product.avitoItemId);
        if (itemId == null) continue;
        final price = product.marketplacePrice.round();
        if (price <= 0) continue;
        final response = await http
            .post(
              Uri.parse(
                'https://api.avito.ru/core/v1/items/$itemId/update_price',
              ),
              headers: {
                'authorization': 'Bearer $token',
                'content-type': 'application/json',
              },
              body: jsonEncode({'price': price}),
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode == 200) apiUpdated++;
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          percent <= 0
              ? 'Скидка снята с $changed товаров'
              : 'Скидка $percent% применена к $changed товарам'
                    '${apiUpdated > 0 ? ', на Авито обновлено $apiUpdated' : ''}',
        ),
      ),
    );
    // Даём расширению время прочитать список и отправить его в локальный мост.
    await Future<void>.delayed(const Duration(seconds: 5));
  }

  Future<void> _bulkUpdateProducts(
    List<Product> targets, {
    String? status,
    String? deliveryId,
    String? category,
  }) async {
    if (!_canEdit('stock') || targets.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final product in targets) {
      if (status != null && status != product.status) {
        await _changeProductStatus(product, status);
      }
      if (deliveryId != null) product.deliveryId = deliveryId;
      if (category != null && category.trim().isNotEmpty) {
        product.category = category.trim();
      }
      product.updatedAt = now;
    }
    setState(() {});
    await _saveCrmData();
    _enqueueCloudSnapshot('Товар на продажу', 'Массовое изменение товаров');
  }
}
