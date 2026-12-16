import 'package:flutter/material.dart';

import 'dashboard_dialog.dart';

class BookingCatalogEntry {
  const BookingCatalogEntry({
    required this.name,
    required this.category,
    required this.isService,
    this.detail,
  });

  final String name;
  final String category;
  final bool isService;
  final String? detail;

  String get group =>
      category.trim().isEmpty ? 'Без категории' : category.trim();
}

class BookingCatalogDialog extends StatefulWidget {
  const BookingCatalogDialog({
    super.key,
    required this.entries,
    required this.initialService,
    required this.selectedName,
    this.servicesOnly = false,
  });

  final List<BookingCatalogEntry> entries;
  final bool initialService;
  final String selectedName;
  final bool servicesOnly;

  @override
  State<BookingCatalogDialog> createState() => _BookingCatalogDialogState();
}

class _BookingCatalogDialogState extends State<BookingCatalogDialog> {
  late bool _isService = widget.initialService;
  final _search = TextEditingController();
  String? _category;

  String _normalized(String value) =>
      value.trim().toLowerCase().replaceAll('ё', 'е');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final options = widget.entries.where(
      (item) => item.isService == _isService,
    );
    final categories = options.map((item) => item.group).toSet().toList()
      ..sort((a, b) => _normalized(a).compareTo(_normalized(b)));
    final query = _normalized(_search.text);
    final groups = <String, List<BookingCatalogEntry>>{
      for (final category in categories)
        if (_category == null || _category == category) category: [],
    };
    for (final item in options) {
      if (_normalized('${item.name} ${item.group}').contains(query)) {
        groups[item.group]?.add(item);
      }
    }
    final rows = <Widget>[
      for (final MapEntry(key: category, value: items) in groups.entries)
        if (items.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Text(
              category,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          for (final item in items)
            ListTile(
              key: ValueKey(item),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              dense: true,
              selected:
                  item.name == widget.selectedName &&
                  item.isService == widget.initialService,
              leading: Icon(
                item.isService
                    ? Icons.handyman_outlined
                    : Icons.inventory_2_outlined,
                size: 18,
              ),
              title: Text(item.name),
              subtitle: item.detail == null ? null : Text(item.detail!),
              trailing:
                  item.name == widget.selectedName &&
                      item.isService == widget.initialService
                  ? const Icon(Icons.check_rounded, size: 18)
                  : const Icon(Icons.chevron_right, size: 18),
              onTap: () => Navigator.pop(context, item),
            ),
        ],
    ];
    return DashboardDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
      child: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.servicesOnly ? 'Подбор услуг' : 'Подбор позиций',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Закрыть подбор',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.servicesOnly)
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: true, label: Text('Услуги')),
                        ButtonSegment(value: false, label: Text('Товары')),
                      ],
                      selected: {_isService},
                      onSelectionChanged: (value) => setState(() {
                        _isService = value.single;
                        _category = null;
                      }),
                    ),
                  TextField(
                    controller: _search,
                    autofocus: MediaQuery.sizeOf(context).width >= 620,
                    onChanged: (_) => setState(() => _category = null),
                    onSubmitted: (_) {
                      final matches = groups.values.expand((items) => items);
                      if (matches.length == 1) {
                        Navigator.pop(context, matches.single);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Поиск по названию или категории',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Очистить поиск',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setState(() {
                                _search.clear();
                                _category = null;
                              }),
                            ),
                    ),
                  ),
                  if (categories.length > 1)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: 8,
                        children: [
                          for (final category in [null, ...categories])
                            ChoiceChip(
                              label: Text(category ?? 'Все категории'),
                              selected: category == _category,
                              onSelected: (_) =>
                                  setState(() => _category = category),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          options.isEmpty
                              ? (_isService
                                    ? 'В справочнике пока нет услуг'
                                    : 'На складе пока нет товаров')
                              : 'Ничего не найдено',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      key: ValueKey((_isService, _category, query)),
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      children: rows,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
