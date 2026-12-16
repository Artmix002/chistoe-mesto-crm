import 'dashboard_dialog.dart';
import 'dart:async';
import 'package:flutter/material.dart';

class AvitoInventoryDialog extends StatefulWidget {
  const AvitoInventoryDialog({
    super.key,
    required this.load,
    this.connect,
    required this.profileName,
    required this.userId,
    this.initialTab = 0,
  });
  final Future<Map<String, dynamic>> Function() load;
  final Future<void> Function()? connect;
  final String profileName, userId;
  final int initialTab;
  @override
  State<AvitoInventoryDialog> createState() => _AvitoInventoryDialogState();
}

class _AvitoInventoryDialogState extends State<AvitoInventoryDialog> {
  Map<String, dynamic>? data;
  String? error;
  bool busy = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(refresh()),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh({bool connect = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (connect) await widget.connect?.call();
      final result = await widget.load();
      if (mounted)
        setState(() {
          data = result;
          error = null;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String checked(dynamic raw) {
    if (raw is! num || raw <= 0) return 'ещё не получены';
    final d = DateTime.fromMillisecondsSinceEpoch(
      (raw * 1000).round(),
    ).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  String number(dynamic v, {bool money = false}) => v is num
      ? (money
            ? '${v.toStringAsFixed(2)} ₽'
            : v.toStringAsFixed(v % 1 == 0 ? 0 : 2))
      : '—';

  Widget message(String value, {bool warning = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(value, style: TextStyle(color: warning ? Colors.orange : null)),
  );
  Widget scrollTable(List<DataColumn> columns, List<DataRow> rows) =>
      SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(columns: columns, rows: rows),
        ),
      );

  Widget stocks() {
    final rows = (data?['stockRows'] as List? ?? []).whereType<Map>().toList();
    const labels = {
      'matches': 'Совпадает',
      'different': 'Расхождение',
      'error': 'Ошибка',
      'unlimited': 'Без лимита',
      'confirmed': 'Подтверждено',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        message('Остатки проверены: ${checked(data?['stockCheckedAt'])}'),
        if (data?['stockWritesEnabled'] != true)
          message(
            'Режим сверки. Автозапись остатков ожидает проверки брони Авито.',
            warning: true,
          ),
        if (data?['stockError'] != null)
          message('${data!['stockError']}', warning: true),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('Нет данных об остатках'))
              : scrollTable(
                  const [
                    DataColumn(label: Text('Артикул')),
                    DataColumn(label: Text('ID Авито')),
                    DataColumn(label: Text('В CRM')),
                    DataColumn(label: Text('На Авито')),
                    DataColumn(label: Text('Результат')),
                  ],
                  rows
                      .map(
                        (r) => DataRow(
                          cells: [
                            DataCell(SelectableText('${r['sku']}')),
                            DataCell(SelectableText('${r['itemId'] ?? '—'}')),
                            DataCell(Text(number(r['quantity']))),
                            DataCell(Text(number(r['avitoQuantity']))),
                            DataCell(
                              SizedBox(
                                width: 350,
                                child: Text(
                                  r['error']?.toString() ??
                                      '${labels[r['status']] ?? 'Ожидает'}${r['hasActiveOrders'] == true ? ' · есть активный заказ' : ''}',
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget analytics() {
    final stats = data?['analytics'] is Map
        ? data!['analytics'] as Map
        : const {};
    final period = stats['period'] is Map ? stats['period'] as Map : const {};
    final items = stats['items'] is Map ? stats['items'] as Map : const {};
    final skuById = <String, String>{};
    for (final r in (data?['stockRows'] as List? ?? []).whereType<Map>()) {
      if (r['itemId'] != null) skuById['${r['itemId']}'] = '${r['sku']}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        message(
          'Период: ${period['from'] ?? '—'} — ${period['to'] ?? '—'} · Получено: ${checked(stats['checkedAt'])}',
        ),
        message(
          'Расходы по объявлениям. Денежные списания и бонусы учитываются отдельно.',
        ),
        if (data?['analyticsError'] != null)
          message('${data!['analyticsError']}', warning: true),
        Expanded(
          child: items.isEmpty
              ? const Center(
                  child: Text('Статистика ещё не получена или недоступна'),
                )
              : scrollTable(
                  const [
                    DataColumn(label: Text('Артикул / ID')),
                    DataColumn(label: Text('Просмотры')),
                    DataColumn(label: Text('Контакты')),
                    DataColumn(label: Text('Размещение')),
                    DataColumn(label: Text('Продвижение')),
                    DataColumn(label: Text('Комиссия')),
                    DataColumn(label: Text('Всего денег')),
                    DataColumn(label: Text('Бонусы')),
                  ],
                  items.entries.where((e) => e.value is Map).map((e) {
                    final m = e.value as Map;
                    return DataRow(
                      cells: [
                        DataCell(
                          SelectableText(
                            '${skuById['${e.key}'] ?? 'Без связи'} / ${e.key}',
                          ),
                        ),
                        DataCell(Text(number(m['views']))),
                        DataCell(Text(number(m['contacts']))),
                        ...[
                          'presenceSpending',
                          'promoSpending',
                          'commission',
                          'spending',
                          'spendingBonus',
                        ].map(
                          (key) => DataCell(Text(number(m[key], money: true))),
                        ),
                      ],
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mismatch =
        data?['configured'] == true && '${data?['userId']}' != widget.userId;
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: DashboardAlertDialog(
        title: Text('Авито · ${widget.profileName}'),
        content: SizedBox(
          width: 1120,
          height: 590,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null) message(error!, warning: true),
              if (data?['error'] != null)
                message('${data!['error']}', warning: true),
              if (mismatch)
                message(
                  'Сервер подключён к другому профилю. Выберите «Подключить профиль».',
                  warning: true,
                ),
              if (data?['configured'] != true)
                message(
                  'Подключите выбранный профиль для автоматического обмена с сервером.',
                ),
              if (widget.connect != null)
                TextButton.icon(
                  onPressed: busy ? null : () => refresh(connect: true),
                  icon: const Icon(Icons.link),
                  label: Text(
                    mismatch || data?['configured'] != true
                        ? 'Подключить профиль ${widget.profileName}'
                        : 'Проверить подключение',
                  ),
                ),
              if (data?['stage'] == 'running')
                message('Сервер получает данные Авито…'),
              if (data?['stage'] == 'pending')
                message('Обновление поставлено в очередь…'),
              const TabBar(
                tabs: [
                  Tab(text: 'Остатки'),
                  Tab(text: 'Статистика и расходы'),
                ],
              ),
              Expanded(
                child: mismatch
                    ? const Center(child: Text('Данные другого профиля скрыты'))
                    : TabBarView(children: [stocks(), analytics()]),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : refresh,
            child: const Text('Обновить состояние'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }
}
