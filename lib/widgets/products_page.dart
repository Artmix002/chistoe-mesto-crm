import 'glass_popup.dart';
import 'dashboard_dialog.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:file_selector/file_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cached_photo.dart';
import '../models.dart';
import '../product_sale_logic.dart';
import '../avito_catalog.dart';
import 'product_finance_dashboard.dart';
import 'product_sales_view.dart';
import 'product_avito_expenses_card.dart';
import 'product_workflow_summary.dart';
import 'product_sync_badge.dart';
import '../product_issues.dart';
import '../product_cost_allocation.dart';
import 'product_attention_dialog.dart';
import 'product_operations_dialog.dart';
import 'product_cost_dialog.dart';

class ProductReconciliation {
  const ProductReconciliation({
    required this.productId,
    required this.actualQuantity,
    required this.status,
  });

  final String productId;
  final double actualQuantity;
  final String status;
}

class ProductsPage extends StatelessWidget {
  const ProductsPage({
    super.key,
    required this.items,
    required this.deliveries,
    required this.selectedDeliveryId,
    required this.draft,
    required this.canEdit,
    required this.onSelectDelivery,
    required this.onNewDelivery,
    required this.onEditDelivery,
    required this.onDeleteDelivery,
    this.onStatusChanged,
    this.onAvitoSync,
    this.onRefreshFromServer,
    this.onAvitoSettings,
    this.onAvitoCatalog,
    this.onAvitoStats,
    this.onAvitoInventory,
    this.onAvitoPrices,
    this.onOrders,
    this.activeOrdersCount = 0,
    this.onExportExcel,
    this.onImportExcel,
    this.onImportAvito,
    this.onBulkUpdate,
    this.onReconcile,
    this.onUndoOperation,
    this.onAllocateCost,
    this.onSale,
    this.onSalePriceChanged,
    this.onEditSale,
    required this.onStartProduct,
    this.onImportFromAvito,
    required this.onSaveProduct,
    required this.onDeleteProduct,
    required this.onCloseDraft,
    required this.onEditProduct,
    this.mediaBaseUrl = '',
    this.onUploadPhotos,
    this.feedSkus = const {},
    this.feedSkusLoaded = false,
    this.catalog,
    this.catalogLoaded = false,
  });

  final Future<void> Function(Map<String, dynamic>)? onUndoOperation;
  final Future<void> Function(
    String,
    double,
    ProductCostMethod,
    Map<String, double>,
  )?
  onAllocateCost;
  final List<Product> items;
  final Future<void> Function(ProductSale)? onEditSale;
  final List<Delivery> deliveries;
  final String selectedDeliveryId;
  final Product? draft;
  final bool canEdit;
  final ValueChanged<String> onSelectDelivery;
  final VoidCallback onNewDelivery;
  final ValueChanged<Delivery> onEditDelivery;
  final Future<void> Function(Delivery) onDeleteDelivery;
  final void Function(Product product, String status)? onStatusChanged;
  final Future<void> Function()? onAvitoSync;
  final Future<int> Function()? onRefreshFromServer;
  final Future<void> Function()? onAvitoSettings;
  final Future<void> Function()? onAvitoCatalog;
  final Future<void> Function()? onAvitoStats;
  final Future<void> Function()? onAvitoPrices;
  final Future<void> Function()? onAvitoInventory;
  final Future<void> Function()? onOrders;
  final int activeOrdersCount;
  final Future<void> Function()? onExportExcel;
  final Future<void> Function()? onImportExcel;
  final Future<void> Function()? onImportAvito;
  final Future<void> Function(
    List<Product> products, {
    String? status,
    String? deliveryId,
    String? category,
  })?
  onBulkUpdate;
  final Future<void> Function(List<ProductReconciliation> changes)? onReconcile;
  final Future<void> Function(List<Product> products, double percent)? onSale;
  final Future<void> Function(Product product, double price)?
  onSalePriceChanged;
  final VoidCallback onStartProduct;
  final Future<void> Function()? onImportFromAvito;
  final ValueChanged<Product> onSaveProduct;
  final Future<void> Function(Product) onDeleteProduct;
  final VoidCallback onCloseDraft;
  final ValueChanged<Product> onEditProduct;
  final String mediaBaseUrl;
  final Future<List<String>> Function(List<XFile> files)? onUploadPhotos;
  // SKU товаров, которые есть в фиде автозагрузки Авито. Значок «на Авито»
  // в карточке товара строится по этому списку.
  final Set<String> feedSkus;
  final bool feedSkusLoaded;
  // Справочник категорий Авито для формы товара (обязательные параметры).
  final AvitoCatalogData? catalog;
  final bool catalogLoaded;

  Widget _headerStat(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: const Color(0xFFC7D2FE)),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Color(0xFFC7D2FE), fontSize: 10),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolbarMenu(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.expand_more, size: 16, color: color),
        ],
      ),
    );
  }

  double _percent(Delivery delivery) {
    final records = productSales(
      items,
    ).where((s) => s.deliveryId == delivery.id);
    final revenue = records.fold(
      0.0,
      (sum, s) => sum + s.revenue - s.expenseTotal,
    );
    if (delivery.totalCost <= 0) return revenue > 0 ? 100 : 0;
    return revenue / delivery.totalCost * 100;
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFB2B8C2)
        : const Color(0xFF626975);
    final delivery = deliveries.cast<Delivery?>().firstWhere(
      (d) => d?.id == selectedDeliveryId,
      orElse: () => null,
    );
    final totalAmount = items.fold<double>(
      0,
      (sum, product) => sum + product.amount,
    );
    final soldCount = items.where((product) => product.sold).length;
    final inStock = items
        .where((product) => product.status == 'in_stock')
        .length;
    return CustomScrollView(
      key: const PageStorageKey('products-workspace-scroll'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF0F172A),
                      Color(0xFF1E3A8A),
                      Color(0xFF4338CA),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x221E3A8A),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Wrap(
                  spacing: 22,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Товары',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          '${items.length} позиций · ${_fmtMoney(totalAmount)} ₽',
                          style: const TextStyle(
                            color: Color(0xFFC7D2FE),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    _headerStat(
                      'В наличии',
                      '$inStock',
                      Icons.inventory_2_outlined,
                    ),
                    _headerStat(
                      'Продано',
                      '$soldCount',
                      Icons.check_circle_outline,
                    ),
                    _headerStat(
                      'Поставок',
                      '${deliveries.length}',
                      Icons.local_shipping_outlined,
                    ),
                    if (canEdit)
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: onStartProduct,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF1E3A8A),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                            ),
                            icon: const Icon(Icons.add),
                            label: const Text('Товар'),
                          ),
                          if (onImportFromAvito != null)
                            FilledButton.tonalIcon(
                              onPressed: () => unawaited(onImportFromAvito!()),
                              icon: const Icon(Icons.cloud_download_outlined),
                              label: const Text('С Авито'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 6),
                child: Row(
                  children: [
                    const Text(
                      'Поставки',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'нажмите на поставку для деталей',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 82,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _DeliveryBubble(
                      label: 'Все',
                      percent: null,
                      selected: selectedDeliveryId.isEmpty,
                      onTap: () => onSelectDelivery(''),
                    ),
                    for (final d in deliveries)
                      _DeliveryBubble(
                        label: '#${d.number} ${d.name}',
                        percent: _percent(d),
                        selected: selectedDeliveryId == d.id,
                        onTap: () => _showDeliveryDetails(
                          context,
                          d,
                          items,
                          onSelectDelivery,
                          onEditDelivery,
                          onDeleteDelivery,
                          onSalePriceChanged,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (onOrders != null)
                    Badge(
                      isLabelVisible: activeOrdersCount > 0,
                      label: Text('$activeOrdersCount'),
                      child: FilledButton.tonalIcon(
                        onPressed: onOrders,
                        icon: const Icon(Icons.receipt_long_outlined, size: 18),
                        label: const Text('Заказы'),
                      ),
                    ),
                  if (onRefreshFromServer != null)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final count = await onRefreshFromServer!();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Обновлено с сервера: $count товаров',
                              ),
                            ),
                          );
                        } catch (error) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Не удалось обновить товары: $error',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Обновить товары'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => ProductAttentionDialog(
                        products: items
                            .where(
                              (p) =>
                                  selectedDeliveryId.isEmpty ||
                                  p.deliveryId == selectedDeliveryId,
                            )
                            .toList(),
                        canEdit: canEdit,
                        onOpen: (p) => _showDetails(
                          context,
                          p,
                          mediaBaseUrl,
                          canEdit,
                          onEditProduct,
                          deliveries,
                          onDeleteProduct,
                          feedSkus,
                          feedSkusLoaded,
                          items,
                          onStatusChanged: onStatusChanged,
                        ),
                        onEdit: onEditProduct,
                        onReconcile: () => _openReconciliation(context),
                        onAvito: () => onAvitoInventory?.call(),
                      ),
                    ),
                    icon: const Icon(Icons.rule_outlined, size: 18),
                    label: Text(
                      'Требуют внимания (${productIssues(items.where((p) => selectedDeliveryId.isEmpty || p.deliveryId == selectedDeliveryId).toList()).length})',
                    ),
                  ),
                  if (canEdit && onUndoOperation != null)
                    OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => ProductOperationsDialog(
                          products: items,
                          deliveryId: selectedDeliveryId,
                          onUndo: onUndoOperation!,
                        ),
                      ),
                      icon: const Icon(Icons.history, size: 18),
                      label: const Text('Операции и отмена'),
                    ),
                  if (canEdit && onAllocateCost != null)
                    OutlinedButton.icon(
                      onPressed: deliveries.isEmpty
                          ? null
                          : () => showDialog<void>(
                              context: context,
                              builder: (_) => ProductCostDialog(
                                products: items,
                                deliveries: deliveries,
                                deliveryId: selectedDeliveryId,
                                onApply: onAllocateCost!,
                              ),
                            ),
                      icon: const Icon(Icons.calculate_outlined, size: 18),
                      label: const Text('Распределить закупку'),
                    ),
                  if (canEdit && onReconcile != null)
                    OutlinedButton.icon(
                      onPressed: () => _openReconciliation(context),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: const Text('Сверка остатков'),
                    ),
                  OutlinedButton.icon(
                    onPressed: onNewDelivery,
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('Поставка'),
                  ),
                  DashboardGlassMenu<String>(
                    tooltip: 'Авито',
                    onSelected: (value) {
                      if (value == 'sync') {
                        unawaited(
                          (onAvitoSync ??
                              () async => _showAvitoSync(context))(),
                        );
                      } else if (value == 'stats') {
                        final callback = onAvitoStats;
                        if (callback != null) unawaited(callback());
                      } else if (value == 'inventory') {
                        final callback = onAvitoInventory;
                        if (callback != null) unawaited(callback());
                      } else if (value == 'prices') {
                        final callback = onAvitoPrices;
                        if (callback != null) unawaited(callback());
                      } else if (value == 'settings') {
                        final callback = onAvitoSettings;
                        if (callback != null) unawaited(callback());
                      } else if (value == 'catalog') {
                        final callback = onAvitoCatalog;
                        if (callback != null) unawaited(callback());
                      } else if (value == 'import') {
                        final callback = onImportAvito;
                        if (callback != null) unawaited(callback());
                      }
                    },
                    itemBuilder: (_) => [
                      if (onAvitoInventory != null)
                        const PopupMenuItem(
                          value: 'inventory',
                          child: ListTile(
                            leading: Icon(Icons.inventory_2_outlined, size: 20),
                            title: Text('Остатки и расходы'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'sync',
                        child: ListTile(
                          leading: Icon(Icons.sync, size: 20),
                          title: Text('Синхронизировать'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      if (onAvitoStats != null)
                        const PopupMenuItem(
                          value: 'stats',
                          child: ListTile(
                            leading: Icon(Icons.insights_outlined, size: 20),
                            title: Text('Статистика'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (onAvitoPrices != null)
                        const PopupMenuItem(
                          value: 'prices',
                          child: ListTile(
                            leading: Icon(Icons.sell_outlined, size: 20),
                            title: Text('Реальные цены'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (onAvitoSettings != null)
                        const PopupMenuItem(
                          value: 'settings',
                          child: ListTile(
                            leading: Icon(Icons.settings_outlined, size: 20),
                            title: Text('Настройки Авито'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (onAvitoCatalog != null)
                        const PopupMenuItem(
                          value: 'catalog',
                          child: ListTile(
                            leading: Icon(Icons.category_outlined, size: 20),
                            title: Text('Параметры категорий Авито'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (onImportAvito != null)
                        const PopupMenuItem(
                          value: 'import',
                          child: ListTile(
                            leading: Icon(Icons.table_view_outlined, size: 20),
                            title: Text('Импорт выгрузки Авито'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                    ],
                    child: _toolbarMenu(
                      'Авито',
                      Icons.cloud_outlined,
                      const Color(0xFF7C3AED),
                    ),
                  ),
                  if (canEdit &&
                      (onImportExcel != null || onExportExcel != null))
                    DashboardGlassMenu<String>(
                      tooltip: 'Excel',
                      onSelected: (value) {
                        if (value == 'import') onImportExcel?.call();
                        if (value == 'export') onExportExcel?.call();
                      },
                      itemBuilder: (_) => [
                        if (onImportExcel != null)
                          const PopupMenuItem(
                            value: 'import',
                            child: ListTile(
                              leading: Icon(
                                Icons.upload_file_outlined,
                                size: 20,
                              ),
                              title: Text('Импорт товаров'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        if (onExportExcel != null)
                          const PopupMenuItem(
                            value: 'export',
                            child: ListTile(
                              leading: Icon(Icons.download_outlined, size: 20),
                              title: Text('Экспорт товаров'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                      ],
                      child: _toolbarMenu(
                        'Excel',
                        Icons.grid_on_outlined,
                        const Color(0xFF16A34A),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: () => showProductAccounting(
                      context,
                      products: items,
                      deliveries: deliveries,
                    ),
                    icon: const Icon(Icons.account_balance_outlined, size: 18),
                    label: const Text('Бухгалтерия'),
                  ),
                  if (canEdit && delivery != null) ...[
                    IconButton(
                      tooltip: 'Изменить поставку',
                      onPressed: () => onEditDelivery(delivery),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Удалить поставку',
                      onPressed: () => onDeleteDelivery(delivery!),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ],
              ),
              if (delivery != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      'Стоимость поставки: ${_fmtMoney(delivery.totalCost)} ₽',
                      'Выручка: ${_fmtMoney(_revenue(items, delivery))} ₽',
                      'Результат поставки: ${_fmtMoney(_revenue(items, delivery) - delivery.totalCost - _sellingExpenses(items, delivery))} ₽',
                      'Товаров: ${items.where((p) => p.deliveryId == delivery.id).length}',
                      if (delivery.supplier.isNotEmpty) delivery.supplier,
                      if (delivery.date.isNotEmpty) delivery.date,
                      if (delivery.comment.isNotEmpty) delivery.comment,
                    ].join(' · '),
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        _ProductCatalog(
          onSelectDelivery: onSelectDelivery,
          onEditSale: onEditSale,
          items: items,
          deliveries: deliveries,
          selectedDeliveryId: selectedDeliveryId,
          mediaBaseUrl: mediaBaseUrl,
          canEdit: canEdit,
          onStatusChanged: onStatusChanged,
          onEditProduct: onEditProduct,
          onDeleteProduct: onDeleteProduct,
          onBulkUpdate: onBulkUpdate,
          onSale: onSale,
          feedSkus: feedSkus,
          feedSkusLoaded: feedSkusLoaded,
        ),
      ],
    );
  }

  Future<void> _openReconciliation(BuildContext context) async {
    final changes = await showDialog<List<ProductReconciliation>>(
      context: context,
      builder: (_) => _StockReconciliationDialog(
        products: items,
        deliveries: deliveries,
        initialDeliveryId: selectedDeliveryId,
        mediaBaseUrl: mediaBaseUrl,
      ),
    );
    if (changes == null || changes.isEmpty || onReconcile == null) return;
    await onReconcile!(changes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Сверка сохранена: исправлено ${changes.length} поз.'),
      ),
    );
  }

  static String _number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : '$v';
  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

class _StockReconciliationDialog extends StatefulWidget {
  const _StockReconciliationDialog({
    required this.products,
    required this.deliveries,
    required this.initialDeliveryId,
    required this.mediaBaseUrl,
  });

  final List<Product> products;
  final List<Delivery> deliveries;
  final String initialDeliveryId;
  final String mediaBaseUrl;

  @override
  State<_StockReconciliationDialog> createState() =>
      _StockReconciliationDialogState();
}

class _StockReconciliationDialogState
    extends State<_StockReconciliationDialog> {
  late String _deliveryId = widget.initialDeliveryId;
  var _index = 0;
  final Map<String, TextEditingController> _quantities = {};
  final Map<String, String> _statuses = {};

  List<Product> get _products =>
      widget.products
          .where((product) => product.status != 'sold')
          .where(
            (product) =>
                _deliveryId.isEmpty || product.deliveryId == _deliveryId,
          )
          .where((product) => product.sku.trim().isNotEmpty)
          .toList()
        ..sort((a, b) => a.sku.compareTo(b.sku));

  TextEditingController _quantity(Product product) => _quantities.putIfAbsent(
    product.id,
    () => TextEditingController(text: _fmtNumber(product.quantity)),
  );

  String _status(Product product) => _statuses[product.id] ?? product.status;

  @override
  void dispose() {
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = _products;
    if (_index >= products.length && products.isNotEmpty)
      _index = products.length - 1;
    final product = products.isEmpty ? null : products[_index];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? const Color(0xFF9CA8BA) : const Color(0xFF667085);
    return DashboardAlertDialog(
      title: const Row(
        children: [
          Icon(Icons.fact_check_outlined, color: Color(0xFF4F46E5)),
          SizedBox(width: 10),
          Text('Сверка остатков'),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: products.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Text('В выбранной поставке нет товаров для сверки.'),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: _deliveryId,
                    decoration: const InputDecoration(
                      labelText: 'Что сверяем',
                      prefixIcon: Icon(Icons.local_shipping_outlined),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Все товары'),
                      ),
                      for (final delivery in widget.deliveries)
                        DropdownMenuItem(
                          value: delivery.id,
                          child: Text('#${delivery.number} ${delivery.name}'),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _deliveryId = value ?? '';
                      _index = 0;
                    }),
                  ),
                  const SizedBox(height: 18),
                  LinearProgressIndicator(
                    value: (_index + 1) / products.length,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Артикул ${_index + 1} из ${products.length}',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 18),
                  _reconciliationCard(product!, muted),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        if (products.isNotEmpty) ...[
          IconButton(
            tooltip: 'Предыдущий артикул',
            onPressed: _index == 0 ? null : () => setState(() => _index--),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Следующий артикул',
            onPressed: _index >= products.length - 1
                ? null
                : () => setState(() => _index++),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, _changes(products)),
            icon: const Icon(Icons.check),
            label: const Text('Сохранить сверку'),
          ),
        ],
      ],
    );
  }

  Widget _reconciliationCard(Product product, Color muted) {
    final controller = _quantity(product);
    final actual =
        double.tryParse(controller.text.replaceAll(',', '.')) ??
        product.quantity;
    final delta = actual - product.quantity;
    final deltaColor = delta == 0
        ? const Color(0xFF16A34A)
        : delta > 0
        ? const Color(0xFF2563EB)
        : const Color(0xFFDC2626);
    final photo = product.photos.isEmpty ? '' : product.photos.first;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF4F46E5).withValues(alpha: .28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: photo.isEmpty
                      ? const ColoredBox(
                          color: Color(0xFFF1F5F9),
                          child: Icon(Icons.inventory_2_outlined),
                        )
                      : CachedPhoto(
                          url: _mediaPhotoUrl(photo, widget.mediaBaseUrl),
                          fit: BoxFit.cover,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'арт. ${product.sku}',
                      style: const TextStyle(
                        color: Color(0xFF4F46E5),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _fact(
                  'По CRM',
                  '${_fmtNumber(product.quantity)} шт',
                  muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Фактически, шт',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _fact(
                  'Разница',
                  '${delta > 0 ? '+' : ''}${_fmtNumber(delta)} шт',
                  deltaColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: _status(product),
            decoration: const InputDecoration(labelText: 'Статус по факту'),
            items: const [
              DropdownMenuItem(value: 'in_stock', child: Text('В наличии')),
              DropdownMenuItem(value: 'shipped', child: Text('Отправлен')),
              DropdownMenuItem(value: 'returned', child: Text('Возврат')),
              DropdownMenuItem(value: 'sold', child: Text('Продан')),
            ],
            onChanged: (value) =>
                setState(() => _statuses[product.id] = value ?? product.status),
          ),
        ],
      ),
    );
  }

  Widget _fact(String label, String value, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11)),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  List<ProductReconciliation> _changes(List<Product> products) => products
      .map((product) {
        final actual = double.tryParse(
          _quantity(product).text.replaceAll(',', '.'),
        );
        final status = _status(product);
        if (actual == null ||
            actual < 0 ||
            (actual - product.quantity).abs() < .0001 &&
                status == product.status) {
          return null;
        }
        return ProductReconciliation(
          productId: product.id,
          actualQuantity: actual,
          status: status,
        );
      })
      .whereType<ProductReconciliation>()
      .toList();
}

double _revenue(List<Product> items, Delivery delivery) => productSales(items)
    .where((s) => s.deliveryId == delivery.id)
    .fold<double>(0, (sum, s) => sum + s.revenue);

double _sellingExpenses(List<Product> items, Delivery delivery) =>
    productSales(items)
        .where((s) => s.deliveryId == delivery.id)
        .fold<double>(0, (sum, s) => sum + s.expenseTotal);

void _showDetails(
  BuildContext context,
  Product p,
  String mediaBaseUrl,
  bool canEdit,
  ValueChanged<Product> onEditProduct,
  List<Delivery> deliveries,
  Future<void> Function(Product) onDeleteProduct,
  Set<String> feedSkus,
  bool feedSkusLoaded,
  List<Product> products, {
  void Function(Product, String)? onStatusChanged,
}) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Закрыть товар',
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (_, animation, secondaryAnimation, child) =>
        SlideTransition(
          position: Tween(begin: const Offset(.15, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: FadeTransition(opacity: animation, child: child),
        ),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        _ProductDetailsDialog(
          product: p,
          products: products,
          mediaBaseUrl: mediaBaseUrl,
          canEdit: canEdit,
          deliveries: deliveries,
          feedSkus: feedSkus,
          feedSkusLoaded: feedSkusLoaded,
          onEdit: () {
            Navigator.pop(dialogContext);
            onEditProduct(p);
          },
          onDelete: () {
            Navigator.pop(dialogContext);
            onDeleteProduct(p);
          },
          onClose: () => Navigator.pop(dialogContext),
          onSell:
              canEdit &&
                  onStatusChanged != null &&
                  p.status == 'in_stock' &&
                  p.quantity > 0
              ? () {
                  Navigator.pop(dialogContext);
                  onStatusChanged(p, 'sold');
                }
              : null,
        ),
  );
}

Widget _info(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 190,
        child: Text(label, style: const TextStyle(color: Colors.grey)),
      ),
      Expanded(child: SelectableText(value.isEmpty ? '—' : value)),
    ],
  ),
);

String _deliveryTitle(String id, List<Delivery> deliveries) {
  for (final d in deliveries) {
    if (d.id == id) return '#${d.number} ${d.name}';
  }
  return '';
}

class _ProductDetailsDialog extends StatefulWidget {
  const _ProductDetailsDialog({
    required this.product,
    required this.products,
    required this.mediaBaseUrl,
    required this.canEdit,
    required this.deliveries,
    required this.onEdit,
    required this.onDelete,
    required this.onClose,
    this.onSell,
    this.feedSkus = const {},
    this.feedSkusLoaded = false,
  });

  final Product product;
  final List<Product> products;
  final String mediaBaseUrl;
  final bool canEdit;
  final List<Delivery> deliveries;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onClose;
  final VoidCallback? onSell;
  // SKU товаров, которые есть в фиде автозагрузки Авито.
  final Set<String> feedSkus;
  final bool feedSkusLoaded;

  @override
  State<_ProductDetailsDialog> createState() => _ProductDetailsDialogState();
}

class _ProductDetailsDialogState extends State<_ProductDetailsDialog> {
  var _photo = 0;

  Product get p => widget.product;

  String _deliveryTitle() {
    for (final delivery in widget.deliveries) {
      if (delivery.id == p.deliveryId) {
        return '#${delivery.number} ${delivery.name}';
      }
    }
    return '';
  }

  /// Значок «на Авито» в детальном окне товара.
  Widget _feedBadge(BuildContext context) {
    final inFeed = widget.feedSkusLoaded
        ? widget.feedSkus.contains(p.sku)
        : productInAvitoFeed(p);
    final color = inFeed ? const Color(0xFF16A34A) : const Color(0xFF9CA3AF);
    return Tooltip(
      message: inFeed
          ? 'Товар есть в фиде автозагрузки Авито'
          : 'Товара нет в фиде Авито (статус, категория, цена или фото)',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              inFeed ? Icons.check_circle : Icons.remove_circle_outline,
              size: 13,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              inFeed ? 'В фиде Авито' : 'Вне фида Авито',
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? const Color(0xFF10131A) : const Color(0xFFF5F7FB);
    final card = dark ? const Color(0xFF181C25) : Colors.white;
    final border = dark ? const Color(0xFF2A303D) : const Color(0xFFE5E9F2);
    final muted = dark ? const Color(0xFF9AA3B5) : const Color(0xFF667085);
    final size = MediaQuery.sizeOf(context);
    final photos = p.photos;
    final selected = photos.isEmpty
        ? ''
        : photos[_photo.clamp(0, photos.length - 1)];
    return Dialog(
      alignment: Alignment.centerRight,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(22),
      child: Container(
        width: 1040,
        height: (size.height - 60).clamp(520.0, 800.0),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 48,
              offset: Offset(0, 20),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _header(dark, card, border, muted),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _gallery(card, border, photos, selected, muted),
                  Expanded(
                    child: Scrollbar(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(4, 18, 22, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ProductWorkflowSummary(
                              product: p,
                              products: widget.products,
                            ),
                            const SizedBox(height: 16),
                            _metrics(card, border, muted, dark),
                            const SizedBox(height: 16),
                            if (p.avitoItemId.isNotEmpty ||
                                p.marketplace == 'avito' ||
                                p.avitoExpenses != null) ...[
                              ProductSyncBadge(
                                product: p,
                                products: widget.products,
                                expanded: true,
                              ),
                              const SizedBox(height: 16),
                              ProductAvitoExpensesCard(product: p),
                              const SizedBox(height: 16),
                            ],
                            if (p.description.isNotEmpty)
                              _section(
                                'Описание',
                                Text(
                                  p.description,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            if (p.attributes.isNotEmpty)
                              _section(
                                'Характеристики',
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final entry in p.attributes.entries)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: card,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(color: border),
                                        ),
                                        child: RichText(
                                          text: TextSpan(
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: muted,
                                            ),
                                            children: [
                                              TextSpan(
                                                text: '${entry.key}: ',
                                                style: TextStyle(
                                                  color: muted,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              TextSpan(
                                                text: entry.value,
                                                style: TextStyle(
                                                  color: dark
                                                      ? Colors.white
                                                      : const Color(0xFF1D2939),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (p.avitoStatsAt > 0)
                              _section(
                                'Статистика Авито · 30 дней',
                                Row(
                                  children: [
                                    _metricChip(
                                      Icons.visibility_outlined,
                                      '${p.avitoViews}',
                                      'просмотры',
                                      const Color(0xFF2563EB),
                                    ),
                                    const SizedBox(width: 8),
                                    _metricChip(
                                      Icons.chat_bubble_outline,
                                      '${p.avitoContacts}',
                                      'контакты',
                                      const Color(0xFF16A34A),
                                    ),
                                    const SizedBox(width: 8),
                                    _metricChip(
                                      Icons.favorite_border,
                                      '${p.avitoFavorites}',
                                      'избранное',
                                      const Color(0xFFDB2777),
                                    ),
                                  ],
                                ),
                              ),
                            _section(
                              'Подробности',
                              Column(
                                children: [
                                  _infoRow(
                                    'Поставка',
                                    _deliveryTitle(),
                                    muted,
                                    border,
                                  ),
                                  _infoRow('Артикул', p.sku, muted, border),
                                  _infoRow(
                                    'Категория',
                                    p.category,
                                    muted,
                                    border,
                                  ),
                                  _infoRow(
                                    'Размер / особенности',
                                    p.size,
                                    muted,
                                    border,
                                  ),
                                  _infoRow(
                                    'ID объявления Авито',
                                    p.avitoItemId,
                                    muted,
                                    border,
                                  ),
                                  _infoRow(
                                    'Скидка',
                                    '${_fmtNumber(p.discountPercent)}%',
                                    muted,
                                    border,
                                  ),
                                  if (p.sold)
                                    _infoRow(
                                      'Дата продажи',
                                      p.soldTimestamp > 0
                                          ? _fmtDate(p.soldTimestamp)
                                          : '—',
                                      muted,
                                      border,
                                    ),
                                ],
                              ),
                            ),
                            if (p.statusEvents.isNotEmpty)
                              _section(
                                'История статусов',
                                Column(
                                  children: [
                                    for (final event
                                        in p.statusEvents.reversed.take(8))
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF4338CA),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                '${_fmtDateTime(event.at)} · '
                                                '${_eventLabel(event.status)} · '
                                                '${_fmtNumber(event.quantity)} шт',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: muted,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _footer(card, border, muted),
          ],
        ),
      ),
    );
  }

  Widget _header(bool dark, Color card, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 16, 16),
      decoration: BoxDecoration(
        color: card,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name.trim().isEmpty ? 'Без названия' : p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _AvitoPill(product: p),
                    if (p.marketplaceKey.isNotEmpty)
                      _MarketplacePill(product: p),
                    _StatusPill(product: p),
                    _feedBadge(context),
                    if (p.sku.isNotEmpty)
                      Text(
                        'арт. ${p.sku}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close)),
        ],
      ),
    );
  }

  Widget _gallery(
    Color card,
    Color border,
    List<String> photos,
    String selected,
    Color muted,
  ) {
    return Container(
      width: 430,
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: border),
              ),
              clipBehavior: Clip.antiAlias,
              child: selected.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.photo_outlined, size: 44, color: muted),
                          const SizedBox(height: 8),
                          Text(
                            'Нет фотографий',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  : InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(
                          backgroundColor: Colors.black,
                          insetPadding: const EdgeInsets.all(24),
                          child: InteractiveViewer(
                            child: CachedPhoto(
                              url: _mediaPhotoUrl(
                                selected,
                                widget.mediaBaseUrl,
                              ),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                      child: CachedPhoto(
                        url: _mediaPhotoUrl(selected, widget.mediaBaseUrl),
                        fit: BoxFit.contain,
                      ),
                    ),
            ),
          ),
          if (photos.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) => InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _photo = index),
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: index == _photo
                            ? const Color(0xFF4338CA)
                            : border,
                        width: index == _photo ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CachedPhoto(
                      url: _mediaPhotoUrl(photos[index], widget.mediaBaseUrl),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metrics(Color card, Color border, Color muted, bool dark) {
    return Row(
      children: [
        _metricCard(
          'Моя цена',
          '${_fmtMoney(p.onSale ? p.saleNewPrice : p.myPrice)} ₽',
          Icons.sell_outlined,
          const Color(0xFF4338CA),
          card,
          border,
        ),
        const SizedBox(width: 8),
        _metricCard(
          'Сумма',
          '${_fmtMoney(p.amount)} ₽',
          Icons.payments_outlined,
          const Color(0xFF0891B2),
          card,
          border,
        ),
        const SizedBox(width: 8),
        _metricCard(
          'Количество',
          '${_fmtNumber(p.quantity)} шт',
          Icons.inventory_2_outlined,
          const Color(0xFF16A34A),
          card,
          border,
        ),
        const SizedBox(width: 8),
        _metricCard(
          'Закупка / шт.',
          p.unitCost == null ? 'Не указана' : '${_fmtMoney(p.unitCost!)} ₽',
          Icons.shopping_bag_outlined,
          muted,
          card,
          border,
        ),
      ],
    );
  }

  Widget _metricCard(
    String title,
    String value,
    IconData icon,
    Color color,
    Color card,
    Color border,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 8),
            Text(title, style: TextStyle(fontSize: 10, color: color)),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricChip(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _section(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: Color(0xFF98A2B3),
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, Color muted, Color border) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: border.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 180,
            child: Text(label, style: TextStyle(fontSize: 12, color: muted)),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer(Color card, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      decoration: BoxDecoration(
        color: card,
        border: Border(top: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          if (p.marketplaceUrl.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(p.marketplaceUrl)),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Открыть на Авито'),
            ),
          const Spacer(),
          if (widget.onSell != null) ...[
            FilledButton.icon(
              onPressed: widget.onSell,
              icon: const Icon(Icons.point_of_sale, size: 18),
              label: const Text('Продать'),
            ),
            const SizedBox(width: 8),
          ],
          if (widget.canEdit) ...[
            TextButton.icon(
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
              ),
              label: const Text('Удалить'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: widget.onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Изменить'),
            ),
          ] else
            Text(
              'Только просмотр',
              style: TextStyle(color: muted, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _DeliveryDetailsDialog extends StatelessWidget {
  const _DeliveryDetailsDialog({
    required this.delivery,
    required this.goods,
    required this.onShow,
    required this.onEdit,
    required this.onDelete,
    required this.onSalePriceChanged,
    required this.onClose,
  });

  final Delivery delivery;
  final List<Product> goods;
  final VoidCallback onShow;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Future<void> Function(Product product, double price)?
  onSalePriceChanged;
  final VoidCallback onClose;

  double get cost => delivery.totalCost;
  double get revenue => _revenue(goods, delivery);
  double get profit => revenue - cost - _sellingExpenses(goods, delivery);
  double get percent =>
      cost <= 0 ? (revenue > 0 ? 100 : 0) : revenue / cost * 100;
  double get totalQuantity =>
      goods.fold<double>(0, (sum, product) => sum + product.quantity);
  double get soldQuantity => goods
      .where((product) => product.sold)
      .fold<double>(0, (sum, product) => sum + product.quantity);
  double get amount =>
      goods.fold<double>(0, (sum, product) => sum + product.amount);

  Color get accent =>
      percent >= 100 ? const Color(0xFF16A34A) : const Color(0xFFDC2626);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? const Color(0xFF10131A) : const Color(0xFFF5F7FB);
    final card = dark ? const Color(0xFF181C25) : Colors.white;
    final border = dark ? const Color(0xFF2A303D) : const Color(0xFFE5E9F2);
    final muted = dark ? const Color(0xFF9AA3B5) : const Color(0xFF667085);
    final size = MediaQuery.sizeOf(context);
    final sold = goods.where((product) => product.sold).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final topGoods = [...goods]..sort((a, b) => b.amount.compareTo(a.amount));
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(22),
      child: Container(
        width: 980,
        height: (size.height - 60).clamp(520.0, 800.0),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 44,
              offset: Offset(0, 18),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _header(dark, card, border, muted),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _summary(card, border, muted, dark),
                    const SizedBox(height: 16),
                    _productsBlock(
                      context,
                      'Товары поставки',
                      topGoods,
                      card,
                      border,
                      muted,
                      dark,
                      emptyText: 'В поставке пока нет товаров',
                    ),
                    const SizedBox(height: 16),
                    _productsBlock(
                      context,
                      'Продажи',
                      sold,
                      card,
                      border,
                      muted,
                      dark,
                      emptyText: 'Продаж по этой поставке пока нет',
                      sales: true,
                    ),
                  ],
                ),
              ),
            ),
            _footer(card, border),
          ],
        ),
      ),
    );
  }

  Widget _header(bool dark, Color card, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF0E7490), Color(0xFF0891B2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.local_shipping_outlined,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Поставка #${delivery.number}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                Text(
                  [
                    if (delivery.name.isNotEmpty) delivery.name,
                    if (delivery.supplier.isNotEmpty) delivery.supplier,
                    if (delivery.date.isNotEmpty) delivery.date,
                  ].join(' · '),
                  style: const TextStyle(
                    color: Color(0xFFCFFAFE),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _summary(Color card, Color border, Color muted, bool dark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 190,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: CircularProgressIndicator(
                        value: (percent / 100).clamp(0.0, 1.0),
                        strokeWidth: 10,
                        color: accent,
                        backgroundColor: accent.withValues(alpha: 0.12),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${percent.round()}%',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        Text(
                          'окупаемость',
                          style: TextStyle(fontSize: 10, color: muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                percent >= 100 ? 'Поставка окупилась' : 'Не окупилась',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  _statCard(
                    'Стоимость',
                    '${_fmtMoney(cost)} ₽',
                    Icons.shopping_cart_outlined,
                    const Color(0xFF6366F1),
                    card,
                    border,
                  ),
                  const SizedBox(width: 8),
                  _statCard(
                    'Выручка',
                    '${_fmtMoney(revenue)} ₽',
                    Icons.payments_outlined,
                    const Color(0xFF0891B2),
                    card,
                    border,
                  ),
                  const SizedBox(width: 8),
                  _statCard(
                    'Прибыль',
                    '${_fmtMoney(profit)} ₽',
                    Icons.trending_up,
                    profit >= 0
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFDC2626),
                    card,
                    border,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _statCard(
                    'Товаров',
                    '${goods.length}',
                    Icons.inventory_2_outlined,
                    const Color(0xFF7C3AED),
                    card,
                    border,
                  ),
                  const SizedBox(width: 8),
                  _statCard(
                    'Продано',
                    '${_fmtNumber(soldQuantity)} / ${_fmtNumber(totalQuantity)}',
                    Icons.check_circle_outline,
                    const Color(0xFF16A34A),
                    card,
                    border,
                  ),
                  const SizedBox(width: 8),
                  _statCard(
                    'Потенциал',
                    '${_fmtMoney(amount)} ₽',
                    Icons.auto_graph,
                    const Color(0xFFEA580C),
                    card,
                    border,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (percent / 100).clamp(0.0, 1.0),
                  minHeight: 8,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statCard(
    String title,
    String value,
    IconData icon,
    Color color,
    Color card,
    Color border,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 10, color: color)),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editSale(BuildContext context, Product product) async {
    final callback = onSalePriceChanged;
    if (callback == null) return;
    final controller = TextEditingController(
      text: product.salePrice.toStringAsFixed(0),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Цена продажи'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Цена за 1 шт, ₽',
            helperText: '${product.name} · ${product.sku}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final price = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (price != null && price >= 0) {
                Navigator.pop(dialogContext, price);
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !context.mounted) return;
    await callback(product, value);
    if (context.mounted) Navigator.pop(context);
  }

  Widget _productsBlock(
    BuildContext context,
    String title,
    List<Product> list,
    Color card,
    Color border,
    Color muted,
    bool dark, {
    required String emptyText,
    bool sales = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${list.length}',
                  style: TextStyle(fontSize: 10, color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                emptyText,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            )
          else
            for (final product in list.take(50))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: border.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        product.sku.isEmpty ? '—' : product.sku,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9,
                          color: muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: sales && onSalePriceChanged != null
                            ? () => _editSale(context, product)
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.name.isEmpty
                                  ? 'Без названия'
                                  : product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              [
                                '${_fmtNumber(product.quantity)} шт',
                                if (product.size.isNotEmpty) product.size,
                                if (sales)
                                  'продано за ${_fmtMoney(product.salePrice)} ₽'
                                      '${product.soldTimestamp > 0 ? ' · ${_fmtDate(product.soldTimestamp)}' : ''}',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!sales)
                      Text(
                        '${_fmtMoney(product.amount)} ₽',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${_fmtMoney(product.salePrice * product.quantity)} ₽',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (product.costPrice != null)
                            Text(
                              'прибыль ${_fmtMoney((product.salePrice - product.costPrice!) * product.quantity)} ₽',
                              style: TextStyle(fontSize: 10, color: muted),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _footer(Color card, Color border) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      decoration: BoxDecoration(
        color: card,
        border: Border(top: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          FilledButton.icon(
            onPressed: onShow,
            icon: const Icon(Icons.filter_alt_outlined, size: 18),
            label: const Text('Показать товары поставки'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 18),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
            ),
            label: const Text('Удалить'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Изменить'),
          ),
        ],
      ),
    );
  }
}

class _DeliveryBubble extends StatelessWidget {
  const _DeliveryBubble({
    required this.label,
    required this.percent,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final double? percent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = percent;
    final done = value != null && value >= 100;
    final color = value == null
        ? scheme.primary
        : done
        ? Colors.green
        : Colors.red;
    final progress = value == null ? 0.0 : (value / 100).clamp(0.0, 1.0);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 176,
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.16),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                height: 42,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: value == null ? 1 : progress,
                      strokeWidth: 4,
                      color: color,
                      backgroundColor: color.withValues(alpha: 0.14),
                    ),
                    Text(
                      value == null ? 'Все' : '${value.round()}%',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value == null
                          ? 'Все товары'
                          : done
                          ? 'Окупилась'
                          : 'Окупаемость',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: color),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvitoPill extends StatelessWidget {
  const _AvitoPill({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      height: 30,
      child: Material(
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFFF6163), Color(0xFF00AAFF), Color(0xFF97CF26)],
            ),
          ),
          child: InkWell(
            onTap: () {
              final url = product.marketplace == 'avito'
                  ? product.marketplaceUrl
                  : '';
              if (url.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Авито: ссылка ещё не синхронизирована'),
                  ),
                );
                return;
              }
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
            child: const Center(
              child: Text(
                'AVITO',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketplacePill extends StatelessWidget {
  const _MarketplacePill({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final isWb = product.marketplaceKey == 'wb';
    final url = product.marketplaceProductUrl;
    return SizedBox(
      width: 104,
      height: 30,
      child: Material(
        color: isWb ? const Color(0xFFCB11AB) : const Color(0xFF005BFF),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: url.isEmpty
              ? null
              : () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
          child: Center(
            child: Text(
              isWb ? 'WB' : 'OZON',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (product.status) {
      'sold' => ('Продан', Colors.red),
      'shipped' => ('Отправлен', Colors.amber),
      'returned' => ('Возврат', Colors.amber),
      'ready' => ('Готов к продаже', const Color(0xFF007AFF)),
      _ => ('${_fmtNumber(product.quantity)} шт', Colors.green),
    };
    return Container(
      width: 104,
      height: 30,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: color == Colors.amber ? Colors.black87 : Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

String _mediaPhotoUrl(String photo, String mediaBase) {
  if (photo.startsWith('http')) return photo;
  if (photo.startsWith('/media/')) {
    return '$mediaBase/media-thumb/${photo.substring('/media/'.length)}';
  }
  return '$mediaBase$photo';
}

String _fmtDate(int milliseconds) {
  if (milliseconds <= 0) return '';
  final value = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return '${value.day.toString().padLeft(2, '0')}.'
      '${value.month.toString().padLeft(2, '0')}.${value.year}';
}

String _eventLabel(String status) => switch (status) {
  'sold' => 'Продан',
  'shipped' => 'Отправлен',
  'returned' => 'Возврат',
  'ready' => 'Готов к продаже',
  _ => 'В наличии',
};

String _fmtDateTime(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(parsed.day)}.${two(parsed.month)}.${parsed.year} '
      '${two(parsed.hour)}:${two(parsed.minute)}';
}

String _fmtNumber(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : '$v';
String _fmtMoney(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

void _showAvitoSync(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => DashboardAlertDialog(
      title: const Text('Синхронизация с Авито'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Профиль: Vibe Store'),
            SizedBox(height: 8),
            Text(
              'Синхронизация будет сопоставлять объявления Авито с товарами '
              'по артикулу и названию, обновлять статусы, цены и ссылки.',
            ),
            SizedBox(height: 12),
            Text(
              'Подключение Авито к CRM пока не настроено. Кнопка готова — '
              'следующим шагом добавим авторизацию и обмен данными.',
              style: TextStyle(color: Colors.grey),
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

class _ProductCatalog extends StatefulWidget {
  const _ProductCatalog({
    required this.items,
    required this.onSelectDelivery,
    required this.deliveries,
    required this.selectedDeliveryId,
    required this.mediaBaseUrl,
    required this.canEdit,
    required this.onStatusChanged,
    required this.onEditProduct,
    required this.onDeleteProduct,
    this.onBulkUpdate,
    this.onSale,
    this.onEditSale,
    this.feedSkus = const {},
    this.feedSkusLoaded = false,
  });

  final List<Product> items;
  final ValueChanged<String> onSelectDelivery;
  final Future<void> Function(ProductSale)? onEditSale;
  final List<Delivery> deliveries;
  final String selectedDeliveryId;
  final String mediaBaseUrl;
  final bool canEdit;
  final void Function(Product, String)? onStatusChanged;
  final ValueChanged<Product> onEditProduct;
  final Future<void> Function(Product) onDeleteProduct;
  final Future<void> Function(
    List<Product> products, {
    String? status,
    String? deliveryId,
    String? category,
  })?
  onBulkUpdate;
  final Future<void> Function(List<Product> products, double percent)? onSale;
  // SKU товаров, которые есть в фиде автозагрузки Авито.
  final Set<String> feedSkus;
  final bool feedSkusLoaded;

  @override
  State<_ProductCatalog> createState() => _ProductCatalogState();
}

class _ProductCatalogState extends State<_ProductCatalog> {
  bool salesView = false;
  String? focusedProductId;
  String query = '';
  final _searchController = TextEditingController();
  final Set<String> statuses = {};
  String sort = 'updated';
  bool group = false;
  // The catalogue is the daily working surface. Keep it a compact list even
  // when an older installation has a saved preference for the card grid.
  bool grid = false;
  final Set<String> expanded = {};
  bool selectMode = false;
  final Set<String> selected = {};
  String? bulkStatus;
  String? bulkDeliveryId;

  @override
  void initState() {
    super.initState();
    _loadListPreferences();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadListPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        sort = prefs.getString('crm_catalog_sort') ?? sort;
        final savedStatuses =
            prefs.getStringList('crm_catalog_statuses') ?? const [];
        statuses
          ..clear()
          ..addAll(savedStatuses);
        if (savedStatuses.isEmpty) {
          final old = prefs.getString('crm_catalog_status') ?? 'all';
          if (old != 'all') statuses.add(old);
        }
        group = prefs.getBool('crm_catalog_group') ?? group;
        grid = false;
      });
    } catch (_) {}
  }

  void _persistListPreferences() {
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('crm_catalog_sort', sort);
        await prefs.setStringList('crm_catalog_statuses', statuses.toList());
        await prefs.setBool('crm_catalog_group', group);
        await prefs.setBool('crm_catalog_grid', grid);
      } catch (_) {}
    }());
  }

  List<Product> get filtered {
    final q = query.trim().toLowerCase();
    return widget.items
        .where(
          (p) =>
              widget.selectedDeliveryId.isEmpty ||
              p.deliveryId == widget.selectedDeliveryId,
        )
        // Sold units stay in history but do not take space in the default
        // work list. They are available explicitly through the Sold filter.
        .where(
          (p) => statuses.isEmpty
              ? p.status != 'sold'
              : statuses.contains(p.status),
        )
        .where(
          (p) =>
              q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.sku.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q) ||
              p.supplier.toLowerCase().contains(q),
        )
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  List<Product> _sorted(List<Product> source) {
    final list = List<Product>.from(source);
    int compareText(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    switch (sort) {
      case 'sku_asc':
        list.sort((a, b) {
          if (a.sku.isEmpty != b.sku.isEmpty) return a.sku.isEmpty ? 1 : -1;
          return _naturalCompare(a.sku, b.sku);
        });
      case 'sku_desc':
        list.sort((a, b) {
          if (a.sku.isEmpty != b.sku.isEmpty) return a.sku.isEmpty ? 1 : -1;
          return _naturalCompare(b.sku, a.sku);
        });
      case 'name_asc':
        list.sort((a, b) => compareText(a.name, b.name));
      case 'price_asc':
        list.sort((a, b) => a.myPrice.compareTo(b.myPrice));
      case 'price_desc':
        list.sort((a, b) => b.myPrice.compareTo(a.myPrice));
      case 'qty_desc':
        list.sort((a, b) => b.quantity.compareTo(a.quantity));
      default:
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return list;
  }

  static int _naturalCompare(String a, String b) {
    final left = RegExp(
      r'\d+|\D+',
    ).allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
    final right = RegExp(
      r'\d+|\D+',
    ).allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
    final length = left.length < right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = left[i];
      final r = right[i];
      final lNum = int.tryParse(l);
      final rNum = int.tryParse(r);
      if (lNum != null && rNum != null) {
        final compared = lNum.compareTo(rNum);
        if (compared != 0) return compared;
      } else {
        final compared = l.compareTo(r);
        if (compared != 0) return compared;
      }
    }
    return left.length.compareTo(right.length);
  }

  Widget _iosSelect<T>({
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    String? hint,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
          width: 0.6,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: hint == null ? null : Text(hint),
          items: items,
          onChanged: onChanged,
          isDense: true,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
          style: TextStyle(
            fontSize: 13,
            color: dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
          ),
        ),
      ),
    );
  }

  DashboardGlassMenu<String> _sortButton() => DashboardGlassMenu<String>(
    tooltip: 'Сортировка',
    icon: const Icon(Icons.sort),
    initialValue: sort,
    onSelected: (value) {
      setState(() => sort = value);
      _persistListPreferences();
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'updated', child: Text('Сначала новые')),
      PopupMenuItem(value: 'sku_asc', child: Text('Артикул: А–Я')),
      PopupMenuItem(value: 'sku_desc', child: Text('Артикул: Я–А')),
      PopupMenuItem(value: 'name_asc', child: Text('Название: А–Я')),
      PopupMenuItem(value: 'price_asc', child: Text('Цена: по возрастанию')),
      PopupMenuItem(value: 'price_desc', child: Text('Цена: по убыванию')),
      PopupMenuItem(value: 'qty_desc', child: Text('Количество: больше')),
    ],
  );

  Color _statusColor(Product product) => switch (product.status) {
    'in_stock' => const Color(0xFF16A34A),
    'ready' => const Color(0xFF2563EB),
    'shipped' => const Color(0xFFF59E0B),
    'returned' => const Color(0xFF9333EA),
    'sold' => const Color(0xFF64748B),
    _ => const Color(0xFF64748B),
  };

  String _statusLabel(Product product) => switch (product.status) {
    'in_stock' => 'В наличии',
    // "Готов к продаже" is a legacy value. In the new flow it is stock.
    'ready' => 'В наличии',
    'shipped' => 'Отправлен',
    'returned' => 'Возврат',
    'sold' => 'Продан',
    _ => 'Без статуса',
  };

  Widget _statusMenu(Product product) {
    final color = _statusColor(product);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _statusLabel(product),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (widget.onStatusChanged == null) return pill;
    return DashboardGlassMenu<String>(
      tooltip: 'Изменить статус',
      padding: EdgeInsets.zero,
      onSelected: (value) => widget.onStatusChanged!(product, value),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'in_stock', child: Text('В наличии')),
        PopupMenuItem(value: 'shipped', child: Text('Отправлен')),
        PopupMenuItem(value: 'returned', child: Text('Возврат')),
        PopupMenuItem(value: 'sold', child: Text('Продан')),
      ],
      child: pill,
    );
  }

  Widget _inventoryCard(Product product, int index) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border = dark ? const Color(0xFF2B3445) : const Color(0xFFE2E8F0);
    final surface = dark ? const Color(0xFF161C27) : Colors.white;
    final muted = dark ? const Color(0xFF9CA8BA) : const Color(0xFF667085);
    final photo = product.photos.isEmpty ? '' : product.photos.first;
    final name = product.name.trim().isEmpty ? 'Без названия' : product.name;
    final isSelected = selected.contains(product.id);
    final salePrice = product.onSale ? product.saleNewPrice : product.myPrice;
    final available = product.status == 'in_stock' || product.status == 'ready';

    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: 180 + (index.clamp(0, 6) * 35)),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        scale: isSelected ? 0.98 : 1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: selectMode
                ? () => setState(() {
                    if (isSelected) {
                      selected.remove(product.id);
                    } else {
                      selected.add(product.id);
                    }
                  })
                : () => _showDetails(
                    context,
                    product,
                    widget.mediaBaseUrl,
                    widget.canEdit,
                    widget.onEditProduct,
                    widget.deliveries,
                    widget.onDeleteProduct,
                    widget.feedSkus,
                    widget.feedSkusLoaded,
                    widget.items,
                    onStatusChanged: widget.canEdit
                        ? widget.onStatusChanged
                        : null,
                  ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(
                        0xFF2563EB,
                      ).withValues(alpha: dark ? 0.20 : 0.08)
                    : surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? const Color(0xFF2563EB) : border,
                  width: isSelected ? 1.6 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.12 : 0.055),
                    blurRadius: isSelected ? 18 : 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 12,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: dark
                              ? const Color(0xFF10151F)
                              : const Color(0xFFF5F7FA),
                          child: photo.isEmpty
                              ? Icon(
                                  Icons.inventory_2_outlined,
                                  size: 38,
                                  color: muted,
                                )
                              : CachedPhoto(
                                  url: _mediaPhotoUrl(
                                    photo,
                                    widget.mediaBaseUrl,
                                  ),
                                  fit: BoxFit.cover,
                                ),
                        ),
                        Positioned(
                          top: 9,
                          left: 9,
                          child: selectMode
                              ? DecoratedBox(
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Checkbox(
                                    value: isSelected,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (_) => setState(() {
                                      if (isSelected) {
                                        selected.remove(product.id);
                                      } else {
                                        selected.add(product.id);
                                      }
                                    }),
                                  ),
                                )
                              : _statusMenu(product),
                        ),
                        if (product.onSale)
                          Positioned(
                            right: 9,
                            top: 9,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDC2626),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'СКИДКА',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        if (photo.isNotEmpty && product.photos.length > 1)
                          Positioned(
                            right: 9,
                            bottom: 9,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xCC111827),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.photo_library_outlined,
                                    color: Colors.white,
                                    size: 12,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${product.photos.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 13,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (product.sku.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF4338CA,
                                    ).withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    'арт. ${product.sku}',
                                    style: const TextStyle(
                                      color: Color(0xFF4338CA),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              _feedBadge(product),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            [
                                  product.category,
                                  if (product.size.isNotEmpty) product.size,
                                ]
                                .where((text) => text.trim().isNotEmpty)
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                          const Spacer(),
                          Divider(height: 12, color: border),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (product.onSale)
                                      Text(
                                        '${_fmtMoney(product.saleOldPrice)} ₽',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: muted,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                    Text(
                                      '${_fmtMoney(salePrice)} ₽',
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (available
                                              ? const Color(0xFF16A34A)
                                              : const Color(0xFF64748B))
                                          .withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${_fmtNumber(product.quantity)} шт',
                                  style: TextStyle(
                                    color: available
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFF64748B),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openDetails(Product p) {
    setState(() => focusedProductId = p.id);
    _showDetails(
      context,
      p,
      widget.mediaBaseUrl,
      widget.canEdit,
      widget.onEditProduct,
      widget.deliveries,
      widget.onDeleteProduct,
      widget.feedSkus,
      widget.feedSkusLoaded,
      widget.items,
      onStatusChanged: widget.canEdit ? widget.onStatusChanged : null,
    );
  }

  Widget _quickSale(Product p) => SizedBox(
    width: 42,
    child:
        widget.canEdit &&
            widget.onStatusChanged != null &&
            p.status == 'in_stock' &&
            p.quantity > 0
        ? IconButton(
            tooltip: 'Продать · ${p.sku}',
            icon: const Icon(Icons.point_of_sale, size: 20),
            color: Theme.of(context).colorScheme.primary,
            onPressed: () => widget.onStatusChanged!(p, 'sold'),
          )
        : null,
  );

  Widget _tableHeader() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: DefaultTextStyle(
      style: TextStyle(
        color: Theme.of(context).hintColor,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
      child: Row(
        children: [
          const SizedBox(width: 62, child: Text('Фото')),
          const SizedBox(width: 88, child: Text('Артикул')),
          const Expanded(flex: 3, child: Text('Название')),
          const Expanded(flex: 2, child: Text('Поставка')),
          const SizedBox(width: 106, child: Text('Цена')),
          const SizedBox(width: 74, child: Text('Кол-во')),
          const SizedBox(width: 142, child: Text('Статус')),
          const SizedBox(width: 116, child: Text('Авито')),
          const SizedBox(width: 42),
        ],
      ),
    ),
  );

  Widget _tile(Product p) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 1000 || selectMode) return _compactTile(p);
      final photo = p.photos.firstOrNull ?? '';
      return Material(
        color: focusedProductId == p.id
            ? Theme.of(
                context,
              ).colorScheme.primaryContainer.withValues(alpha: .25)
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openDetails(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: photo.isEmpty
                          ? const SizedBox(
                              width: 46,
                              height: 46,
                              child: Icon(Icons.image_outlined),
                            )
                          : CachedPhoto(
                              url: _mediaPhotoUrl(photo, widget.mediaBaseUrl),
                              width: 46,
                              height: 46,
                            ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 88,
                  child: Text(
                    p.sku,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (p.size.isNotEmpty)
                          Text(
                            p.size,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context).hintColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      _deliveryTitle(p.deliveryId, widget.deliveries).isEmpty
                          ? 'Без поставки'
                          : _deliveryTitle(p.deliveryId, widget.deliveries),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                SizedBox(
                  width: 106,
                  child: Text(
                    '${_fmtMoney(p.onSale ? p.saleNewPrice : p.myPrice)} ₽',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: p.onSale ? Colors.red : null,
                    ),
                  ),
                ),
                SizedBox(
                  width: 74,
                  child: Text(
                    '${_fmtNumber(p.quantity)} шт.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  width: 142,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _statusMenu(p),
                  ),
                ),
                SizedBox(
                  width: 116,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AvitoPill(product: p),
                      const SizedBox(height: 4),
                      ProductSyncBadge(product: p, products: widget.items),
                    ],
                  ),
                ),
                _quickSale(p),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _compactTile(Product p) {
    final name = p.name.trim().isEmpty ? 'Без названия' : p.name;
    final title = p.sku.trim().isNotEmpty ? p.sku : name;
    final firstPhoto = p.photos.isEmpty ? '' : p.photos.first;
    final isSelected = selected.contains(p.id);
    return ListTile(
      leading: selectMode
          ? Checkbox(
              value: isSelected,
              onChanged: (_) => setState(() {
                if (isSelected) {
                  selected.remove(p.id);
                } else {
                  selected.add(p.id);
                }
              }),
            )
          : firstPhoto.isEmpty
          ? const CircleAvatar(child: Icon(Icons.shopping_bag_outlined))
          : ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CachedPhoto(
                url: _mediaPhotoUrl(firstPhoto, widget.mediaBaseUrl),
                width: 48,
                height: 48,
              ),
            ),
      title: Text(title),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: [name, if (p.size.isNotEmpty) p.size].join(' · ')),
            const TextSpan(text: ' · '),
            if (p.onSale) ...[
              TextSpan(
                text: '${_fmtMoney(p.saleOldPrice)} ₽',
                style: TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: Theme.of(context).hintColor,
                ),
              ),
              TextSpan(
                text: ' ${_fmtMoney(p.saleNewPrice)} ₽',
                style: const TextStyle(
                  color: Color(0xFFDC2626),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ] else
              TextSpan(
                text: 'Моя цена: ${_fmtMoney(p.myPrice)} ₽',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: selectMode
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _quickSale(p),
                _AvitoPill(product: p),
                const SizedBox(width: 6),
                if (p.marketplaceKey.isNotEmpty)
                  _MarketplacePill(product: p)
                else
                  const SizedBox(width: 104, height: 30),
                const SizedBox(width: 6),
                if (widget.onStatusChanged == null)
                  _StatusPill(product: p)
                else
                  DashboardGlassMenu<String>(
                    tooltip: 'Изменить статус',
                    onSelected: (value) => widget.onStatusChanged!(p, value),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'in_stock',
                        child: Text('В наличии'),
                      ),
                      PopupMenuItem(value: 'shipped', child: Text('Отправлен')),
                      PopupMenuItem(value: 'returned', child: Text('Возврат')),
                      PopupMenuItem(value: 'sold', child: Text('Продан')),
                    ],
                    child: _StatusPill(product: p),
                  ),
              ],
            ),
      onTap: selectMode
          ? () => setState(() {
              if (isSelected) {
                selected.remove(p.id);
              } else {
                selected.add(p.id);
              }
            })
          : () => _openDetails(p),
    );
  }

  Widget _statChip(IconData icon, int value, String tooltip, Color color) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Text(
              '$value',
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Значок «на Авито»: показывает, попал ли товар в фид автозагрузки.
  /// Если список SKU с сервера ещё не пришёл, считаем локально по тем же
  /// правилам, что применяет фид (статус, категория, цена, фото, SKU).
  Widget _feedBadge(Product p) {
    final inFeed = widget.feedSkusLoaded
        ? widget.feedSkus.contains(p.sku)
        : productInAvitoFeed(p);
    final color = inFeed ? const Color(0xFF16A34A) : const Color(0xFF9CA3AF);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            inFeed ? Icons.open_in_new : Icons.remove_circle_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              inFeed ? 'В фиде Авито' : 'Вне фида Авито',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return Tooltip(
      message: inFeed
          ? 'Товар есть в фиде автозагрузки Авито'
          : 'Товара нет в фиде Авито (статус, категория, цена или фото)',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: inFeed && p.marketplaceUrl.trim().startsWith('http')
            ? () => launchUrl(
                Uri.parse(p.marketplaceUrl),
                mode: LaunchMode.externalApplication,
              )
            : null,
        child: badge,
      ),
    );
  }

  String _summary(List<Product> groupItems) {
    double sum(String status) => groupItems
        .where((p) => p.status == status)
        .fold<double>(0, (s, p) => s + p.quantity);
    return [
      '${_fmtNumber(sum('in_stock'))} в наличии',
      if (sum('shipped') > 0) '${_fmtNumber(sum('shipped'))} отправлено',
      if (sum('returned') > 0) '${_fmtNumber(sum('returned'))} возврат',
      if (sum('sold') > 0) '${_fmtNumber(sum('sold'))} продано',
    ].join(' · ');
  }

  Widget _statusFilter({
    required String label,
    required int count,
    required Color color,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active ? color : color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: color.withValues(alpha: active ? 0 : 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : color,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? Colors.white.withValues(alpha: 0.18)
                      : color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: active ? Colors.white : color,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _sorted(filtered);
    final search = query.trim().toLowerCase();
    final countScope = widget.items.where((product) {
      final inDelivery =
          widget.selectedDeliveryId.isEmpty ||
          product.deliveryId == widget.selectedDeliveryId;
      final matchesSearch =
          search.isEmpty ||
          product.name.toLowerCase().contains(search) ||
          product.sku.toLowerCase().contains(search) ||
          product.category.toLowerCase().contains(search) ||
          product.supplier.toLowerCase().contains(search);
      return inDelivery && matchesSearch;
    }).toList();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF161C27) : Colors.white;
    final border = dark ? const Color(0xFF2B3445) : const Color(0xFFE2E8F0);
    final muted = dark ? const Color(0xFF9CA8BA) : const Color(0xFF667085);
    final total = items.fold<double>(0, (sum, item) => sum + item.amount);
    final statusCounts = <String, int>{
      for (final status in const [
        'in_stock',
        'ready',
        'shipped',
        'returned',
        'sold',
      ])
        status: status == 'in_stock'
            ? countScope
                  .where(
                    (product) =>
                        product.status == 'in_stock' ||
                        product.status == 'ready',
                  )
                  .length
            : countScope.where((product) => product.status == status).length,
    };
    return SliverMainAxisGroup(
      slivers: [
        PinnedHeaderSliver(
          key: const Key('products-pinned-toolbar'),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.inventory_2_outlined,
                      size: 19,
                      color: Color(0xFF4F46E5),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Каталог',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${items.length} поз.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const Spacer(),
                    Text(
                      '${_fmtMoney(total)} ₽',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.inventory_2_outlined),
                      label: Text('Остатки'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.receipt_long_outlined),
                      label: Text('Продажи'),
                    ),
                  ],
                  selected: {salesView},
                  onSelectionChanged: (value) => setState(() {
                    salesView = value.first;
                    selectMode = false;
                    selected.clear();
                  }),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 360,
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Очистить поиск',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => query = '');
                                  },
                                ),
                          hintText: 'Артикул, название, категория…',
                        ),
                        onChanged: (value) => setState(() => query = value),
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(widget.selectedDeliveryId),
                        isExpanded: true,
                        initialValue: widget.selectedDeliveryId,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Поставка',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Все поставки'),
                          ),
                          for (final d in widget.deliveries)
                            DropdownMenuItem(
                              value: d.id,
                              child: Text(
                                '#${d.number} ${d.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => widget.onSelectDelivery(v ?? ''),
                      ),
                    ),
                    _sortButton(),
                    FilterChip(
                      avatar: const Icon(Icons.account_tree_outlined, size: 16),
                      label: const Text('По артикулу'),
                      selected: group,
                      onSelected: (value) {
                        setState(() => group = value);
                        _persistListPreferences();
                      },
                    ),
                    if (widget.onBulkUpdate != null)
                      Tooltip(
                        message: selectMode
                            ? 'Завершить выбор'
                            : 'Массовые действия',
                        child: IconButton.filledTonal(
                          isSelected: selectMode,
                          onPressed: () => setState(() {
                            selectMode = !selectMode;
                            selected.clear();
                          }),
                          icon: const Icon(Icons.checklist_outlined),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (!salesView)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _statusFilter(
                          label: 'Все',
                          count: countScope
                              .where((product) => product.status != 'sold')
                              .length,
                          color: const Color(0xFF4F46E5),
                          active: statuses.isEmpty,
                          onTap: () {
                            setState(statuses.clear);
                            _persistListPreferences();
                          },
                        ),
                        for (final entry in const [
                          ('in_stock', 'В наличии', Color(0xFF16A34A)),
                          ('shipped', 'Отправлен', Color(0xFFF59E0B)),
                          ('returned', 'Возврат', Color(0xFF9333EA)),
                          ('sold', 'Продан', Color(0xFF64748B)),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(left: 7),
                            child: _statusFilter(
                              label: entry.$2,
                              count: statusCounts[entry.$1] ?? 0,
                              color: entry.$3,
                              active: statuses.contains(entry.$1),
                              onTap: () {
                                setState(() {
                                  if (statuses.contains(entry.$1)) {
                                    statuses.remove(entry.$1);
                                  } else {
                                    statuses.add(entry.$1);
                                  }
                                });
                                _persistListPreferences();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (salesView)
                ProductSalesView(
                  products: widget.items,
                  deliveryId: widget.selectedDeliveryId,
                  query: query,
                  onEdit: widget.canEdit ? widget.onEditSale : null,
                  onReturn: widget.canEdit && widget.onStatusChanged != null
                      ? (p) => widget.onStatusChanged!(p, 'returned')
                      : null,
                ),
              if (!salesView && selectMode)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF1C1C1E)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF3A3A3C)
                          : const Color(0xFFE5E5EA),
                      width: 0.6,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Выбрано: ${selected.length} из ${filtered.length}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 10),
                          TextButton.icon(
                            onPressed: () => setState(
                              () => selected.addAll(
                                filtered.map((product) => product.id),
                              ),
                            ),
                            icon: const Icon(Icons.select_all, size: 18),
                            label: const Text('Выбрать все'),
                          ),
                          if (selected.isNotEmpty)
                            TextButton(
                              onPressed: () => setState(selected.clear),
                              child: const Text('Снять выбор'),
                            ),
                        ],
                      ),
                      if (selected.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _iosSelect<String>(
                              hint: 'Статус',
                              value: bulkStatus,
                              items: const [
                                DropdownMenuItem(
                                  value: 'in_stock',
                                  child: Text('В наличии'),
                                ),
                                DropdownMenuItem(
                                  value: 'shipped',
                                  child: Text('Отправлен'),
                                ),
                                DropdownMenuItem(
                                  value: 'returned',
                                  child: Text('Возврат'),
                                ),
                                DropdownMenuItem(
                                  value: 'sold',
                                  child: Text('Продан'),
                                ),
                              ],
                              onChanged: (value) =>
                                  setState(() => bulkStatus = value),
                            ),
                            _iosSelect<String>(
                              hint: 'Поставка',
                              value: bulkDeliveryId,
                              items: [
                                for (final d in widget.deliveries)
                                  DropdownMenuItem(
                                    value: d.id,
                                    child: Text('#${d.number} ${d.name}'),
                                  ),
                              ],
                              onChanged: (value) =>
                                  setState(() => bulkDeliveryId = value),
                            ),
                            TextButton.icon(
                              onPressed: _pickCategory,
                              icon: const Icon(
                                Icons.category_outlined,
                                size: 18,
                              ),
                              label: const Text('Категория'),
                            ),
                            if (widget.onSale != null)
                              TextButton.icon(
                                onPressed: _pickSale,
                                icon: const Icon(
                                  Icons.local_offer_outlined,
                                  size: 18,
                                ),
                                label: const Text('Распродажа'),
                              ),
                            FilledButton(
                              onPressed: () {
                                final targets = widget.items
                                    .where((p) => selected.contains(p.id))
                                    .toList();
                                widget.onBulkUpdate!(
                                  targets,
                                  status: bulkStatus,
                                  deliveryId: bulkDeliveryId,
                                  category: null,
                                );
                                setState(() {
                                  selected.clear();
                                  bulkStatus = null;
                                  bulkDeliveryId = null;
                                });
                              },
                              child: const Text('Применить'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              if (salesView)
                const SizedBox.shrink()
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Ничего не найдено',
                      style: TextStyle(color: Theme.of(context).hintColor),
                    ),
                  ),
                )
              else if (!group)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: c.maxWidth < 1040 ? 1040 : c.maxWidth,
                        child: Column(
                          children: [
                            _tableHeader(),
                            SizedBox(
                              height: (items.length * 76.0).clamp(
                                76.0,
                                MediaQuery.sizeOf(context).height * .62,
                              ),
                              child: ListView.separated(
                                key: const PageStorageKey('catalog-table'),
                                itemCount: items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) =>
                                    _tile(items[index]),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                for (final entry in _groups(items).entries)
                  ExpansionTile(
                    key: PageStorageKey(entry.key),
                    initiallyExpanded: expanded.contains(entry.key),
                    onExpansionChanged: (value) => setState(() {
                      if (value) {
                        expanded.add(entry.key);
                      } else {
                        expanded.remove(entry.key);
                      }
                    }),
                    title: Text(entry.key),
                    subtitle: Text(_summary(entry.value)),
                    children: [for (final p in entry.value) _tile(p)],
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickSale() async {
    final targets = widget.items
        .where((product) => selected.contains(product.id))
        .toList();
    if (targets.isEmpty) return;
    final controller = TextEditingController(text: '20');
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Распродажа'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Товаров: ${targets.length}'),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Скидка, %',
                  helperText: 'Старая цена сохранится и будет зачёркнута',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 0.0),
            child: const Text('Снять скидку'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final percent = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (percent != null && percent > 0 && percent < 100) {
                Navigator.pop(dialogContext, percent);
              }
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await widget.onSale!(targets, value);
    if (!mounted) return;
    setState(() => selected.clear());
  }

  Future<void> _pickCategory() async {
    final controller = TextEditingController();
    final value = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Новая категория'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Категория'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (value == null || value.isEmpty || !mounted) return;
    final targets = widget.items.where((p) => selected.contains(p.id)).toList();
    await widget.onBulkUpdate!(targets, category: value);
    if (!mounted) return;
    setState(() => selected.clear());
  }

  Map<String, List<Product>> _groups(List<Product> items) {
    final result = <String, List<Product>>{};
    for (final p in items) {
      final key = p.sku.trim().isNotEmpty
          ? p.sku.trim()
          : (p.name.trim().isEmpty ? 'Без названия' : p.name.trim());
      result.putIfAbsent(key, () => []).add(p);
    }
    return result;
  }
}

void _showDeliveryDetails(
  BuildContext context,
  Delivery delivery,
  List<Product> items,
  ValueChanged<String> onSelectDelivery,
  ValueChanged<Delivery> onEditDelivery,
  Future<void> Function(Delivery) onDeleteDelivery,
  Future<void> Function(Product product, double price)? onSalePriceChanged,
) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => _DeliveryDetailsDialog(
      delivery: delivery,
      goods: items
          .where((product) => product.deliveryId == delivery.id)
          .toList(),
      onShow: () {
        Navigator.pop(dialogContext);
        onSelectDelivery(delivery.id);
      },
      onEdit: () {
        Navigator.pop(dialogContext);
        onEditDelivery(delivery);
      },
      onDelete: () {
        Navigator.pop(dialogContext);
        onDeleteDelivery(delivery);
      },
      onSalePriceChanged: onSalePriceChanged,
      onClose: () => Navigator.pop(dialogContext),
    ),
  );
}

/// Категории, которые поддерживает фид автозагрузки Авито (совпадает с
/// AVITO_CATEGORY_MAP на сервере).
const avitoFeedCategoryIds = <String, int>{
  'Бытовая техника': 21,
  'Одежда': 27,
  'Одежда, обувь, аксессуары': 27,
  'Детская одежда': 29,
  'Детская одежда и обувь': 29,
  'Автотовары': 10,
  'Автотовары и аксессуары': 10,
  'Автоаксессуары': 10,
  'Аксессуары для авто': 10,
  'Запчасти': 10,
  'Запчасти и аксессуары': 10,
  'Запчасти для авто': 10,
  'Товары для дома': 2,
  'Ремонт и строительство': 19,
  'Мебель и интерьер': 20,
  'Кемпинг': 39,
  'Спорт': 39,
  'Спорт и отдых': 39,
  'Товары для компьютера': 101,
  'Телефоны': 84,
  'Игры, приставки и программы': 97,
  'Посуда и товары для кухни': 87,
  'Красота и здоровье': 88,
  'Продукты питания': 82,
  'Охота и рыбалка': 102,
  'Фототехника': 105,
  'Электроника': 6,
  'Автоэлектроника': 6,
  'Другое': 26,
};

/// Локальная проверка «попадёт ли товар в фид автозагрузки», повторяющая
/// правила сервера (build_avito_feed). Используется, пока список SKU с
/// сервера не загружен; после загрузки приоритет у серверного списка.
bool productInAvitoFeed(Product p) {
  final sku = p.sku.trim();
  final name = p.name.trim();
  if (sku.isEmpty || name.isEmpty) return false;
  if (p.sold) return false;
  if (p.status.isNotEmpty && p.status != 'in_stock' && p.status != 'ready') {
    return false;
  }
  final category = p.category.trim();
  if (avitoFeedCategoryIds[category] == null &&
      !name.toLowerCase().contains('детск')) {
    return false;
  }
  final price =
      p.myPriceOverride ??
      p.marketplacePrice * (1 - (p.discountPercent.clamp(0, 100) / 100));
  if (price <= 0) return false;
  if (p.photos.where((photo) => photo.trim().isNotEmpty).isEmpty) return false;
  return true;
}
