// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardStock on _DashboardState {
  Widget _stock() => StockPage(
    items: stockItems,
    movementCount: (item) =>
        stockMovements.where((movement) => movement.itemId == item.id).length,
    query: stockSearch,
    page: stockPage,
    pageSize: _DashboardState.stockPageSize,
    canEdit: _canEdit('stock'),
    movements: stockMovements,
    onAdd: () => _editStock(
      StockItem(id: DateTime.now().microsecondsSinceEpoch.toString(), name: ''),
      isNew: true,
    ),
    onSearchChanged: (value) {
      stockSearchDebounce?.cancel();
      stockSearchDebounce = Timer(AppConstants.searchDebounce, () {
        if (mounted) {
          setState(() {
            stockSearch = value;
            stockPage = 0;
          });
        }
      });
    },
    onPageChanged: (page) => setState(() => stockPage = page),
    onEdit: _editStock,
    onMovement: _stockMovement,
    onShowMovements: _showStockMovements,
    onDelete: _deleteStockItem,
    categories:
        stockItems
            .map((item) => item.category.trim())
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort(),
    categoryFilter: stockCategoryFilter,
    onCategoryChanged: (value) => setState(() {
      stockCategoryFilter = value;
      stockPage = 0;
    }),
    totalValue: stockItems.fold(
      0,
      (sum, item) => sum + item.quantity * item.purchasePrice,
    ),
    lowStockCount: stockItems
        .where((item) => item.quantity <= item.minQuantity)
        .length,
  );

  Future<void> _deleteStockItem(StockItem item) async {
    if (!_canEdit('stock')) return;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (dialogContext) => DashboardAlertDialog(
        title: const Text('Удалить позицию?'),
        content: Text('«${item.name}» и его карточка будут удалены.'),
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
    setState(() => stockItems.remove(item));
    await _saveCrmData();
    _audit('Удалён', 'Склад', item.name);
    _enqueueCloudSnapshot('Склад', 'Удалена позиция ${item.name}');
  }

  Future<void> _editStock(StockItem item, {bool isNew = false}) async {
    if (!_canEdit('stock')) return;
    final result = await showDialog<StockItem>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => StockItemDialog(item: item, isNew: isNew),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (isNew) {
        stockItems.add(result);
        stockPage = 0;
        if (result.quantity > 0) {
          stockMovements.add(
            StockMovement(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              itemId: result.id,
              type: 'Приход',
              quantity: result.quantity,
              date: DateTime.now().toIso8601String(),
              unitPrice: result.purchasePrice,
              note: 'Начальный остаток',
            ),
          );
        }
      } else {
        item.name = result.name;
        item.category = result.category;
        item.unit = result.unit;
        item.minQuantity = result.minQuantity;
        item.purchasePrice = result.purchasePrice;
        item.supplier = result.supplier;
      }
    });
    await _saveCrmData();
    _audit(isNew ? 'Создан' : 'Изменён', 'Склад', result.name);
    _enqueueCloudSnapshot('Склад', result.name);
  }

  Future<void> _stockMovement(StockItem item) async {
    if (!_canEdit('stock')) return;
    final input = await showDialog<StockMovementInput>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => StockMovementDialog(item: item),
    );
    if (input == null || !mounted) return;
    final adjustment = calculateStockAdjustment(
      type: input.type,
      currentQuantity: item.quantity,
      enteredQuantity: input.quantity,
    );
    if (!adjustment.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(adjustment.error ?? 'Не удалось изменить остаток'),
        ),
      );
      return;
    }
    setState(() {
      if (input.type == 'Приход') {
        item.purchasePrice = weightedAveragePrice(
          currentQuantity: item.quantity,
          currentPrice: item.purchasePrice,
          receivedQuantity: input.quantity,
          receivedPrice: input.price,
        );
      }
      item.quantity = adjustment.resultingQuantity;
      stockMovements.add(
        StockMovement(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          itemId: item.id,
          type: input.type,
          quantity: input.quantity,
          date: DateTime.now().toIso8601String(),
          note: input.note,
          unitPrice: item.purchasePrice,
        ),
      );
    });
    _enqueueCloudSnapshot('Склад', '${input.type}: ${item.name}');
    _audit(input.type, 'Склад', '${item.name}: ${input.quantity} ${item.unit}');
    await _saveCrmData();
  }

  Future<void> _showStockMovements(StockItem item) async {
    final movements = stockMovements.where((m) => m.itemId == item.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (_) => StockHistoryDialog(item: item, movements: movements),
    );
  }

  double _num(String v) =>
      double.tryParse(v.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

  RequestCancellation _beginDealsRequest() {
    _dealsCancellation?.cancel();
    final cancellation = RequestCancellation();
    _dealsCancellation = cancellation;
    return cancellation;
  }

  RequestCancellation _beginAccountingRequest() {
    _accountingCancellation?.cancel();
    final cancellation = RequestCancellation();
    _accountingCancellation = cancellation;
    return cancellation;
  }
}
