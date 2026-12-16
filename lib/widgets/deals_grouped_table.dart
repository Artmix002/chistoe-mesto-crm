import 'package:flutter/material.dart';

import '../deal_logic.dart';
import '../finance.dart' show formatRubles;
import 'deals_design.dart';
import 'dashboard_glass.dart';

/// Постраничная таблица сделок, сгруппированных по дате оказания услуги.
class DealsGroupedTable extends StatelessWidget {
  const DealsGroupedTable({
    super.key,
    required this.headers,
    required this.entries,
    required this.page,
    required this.pageSize,
    required this.visibleColumns,
    required this.columnWidths,
    required this.defaultColumnWidth,
    required this.wrapText,
    required this.canEdit,
    required this.weekdayForDate,
    required this.onPageChanged,
    required this.onOpenDeal,
  });

  final List<String> headers;
  final Iterable<MapEntry<String, List<List<String>>>> entries;
  final int page;
  final int pageSize;
  final Set<int> visibleColumns;
  final Map<int, double> columnWidths;
  final double defaultColumnWidth;
  final bool wrapText;
  final bool canEdit;
  final String Function(String date) weekdayForDate;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<List<String>> onOpenDeal;

  static const _moneyColumns = {5, 6, 7, 9, 11, 12, 13, 14, 15};

  double _sum(List<List<String>> rows, int column) => rows.fold<double>(
    0,
    (sum, row) =>
        sum + parseLocalizedNumber(column < row.length ? row[column] : ''),
  );

  String _cellText(List<String> row, int index) {
    final value = index < row.length ? row[index] : '';
    return _moneyColumns.contains(index)
        ? formatDealNumber(parseLocalizedNumber(value))
        : value;
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = entries.toList(growable: false);
    final pagination = paginateDeals(
      allEntries,
      requestedPage: page,
      pageSize: pageSize,
    );
    final scheme = Theme.of(context).colorScheme;
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFB2B8C2)
        : const Color(0xFF626975);
    return Column(
      children: [
        for (final (index, entry) in pagination.items.indexed)
          DashboardReveal(
            key: ValueKey((entry.key, index, entry.value.length)),
            delay: (index * .04).clamp(0, .35),
            distance: 9,
            child: Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: .035),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: scheme.onSurface.withValues(alpha: .13),
                ),
              ),
              child: ExpansionTile(
                key: PageStorageKey('deals-${entry.key}'),
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 3,
                ),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Text(
                  '${entry.key}  ${weekdayForDate(entry.key)}  •  Услуг: ${entry.value.length}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      for (final (label, column) in const [
                        ('Выручка', 5),
                        ('Бизнес-счёт', 11),
                        ('Работнику', 9),
                        ('Артём', 14),
                        ('Дмитрий', 13),
                      ])
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '$label '),
                              TextSpan(
                                text: formatRubles(_sum(entry.value, column)),
                                style: TextStyle(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                children: [
                  SingleChildScrollView(
                    key: PageStorageKey('deals-table-${entry.key}'),
                    primary: false,
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      border: TableBorder(
                        horizontalInside: BorderSide(
                          color: scheme.outlineVariant,
                        ),
                      ),
                      headingRowHeight: 40,
                      headingRowColor: WidgetStatePropertyAll(
                        scheme.onSurface.withValues(alpha: .05),
                      ),
                      columnSpacing: 20,
                      columns: [
                        for (var index = 0; index < headers.length; index++)
                          if (visibleColumns.contains(index))
                            DataColumn(
                              label: SizedBox(
                                width:
                                    columnWidths[index] ?? defaultColumnWidth,
                                child: Text(
                                  headers[index],
                                  textAlign: _moneyColumns.contains(index)
                                      ? TextAlign.end
                                      : TextAlign.start,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                      ],
                      rows: [
                        for (final row in entry.value)
                          DataRow(
                            cells: [
                              for (
                                var index = 0;
                                index < headers.length;
                                index++
                              )
                                if (visibleColumns.contains(index))
                                  DataCell(
                                    SizedBox(
                                      width:
                                          columnWidths[index] ??
                                          defaultColumnWidth,
                                      child:
                                          index == 16 &&
                                              (row.length > index &&
                                                  row[index].isNotEmpty)
                                          ? Align(
                                              alignment: Alignment.centerLeft,
                                              child: DealStatusBadge(
                                                row[index],
                                              ),
                                            )
                                          : Text(
                                              _cellText(row, index),
                                              textAlign:
                                                  _moneyColumns.contains(index)
                                                  ? TextAlign.end
                                                  : TextAlign.start,
                                              style:
                                                  _moneyColumns.contains(index)
                                                  ? const TextStyle(
                                                      fontFeatures: [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    )
                                                  : null,
                                              softWrap: wrapText,
                                              maxLines: wrapText ? 4 : null,
                                            ),
                                    ),
                                    onTap: canEdit
                                        ? () => onOpenDeal(row)
                                        : null,
                                  ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (allEntries.length > pageSize)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Предыдущая страница',
                onPressed: pagination.hasPrevious
                    ? () => onPageChanged(pagination.page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${pagination.page + 1} из ${pagination.pageCount}'),
              IconButton(
                tooltip: 'Следующая страница',
                onPressed: pagination.hasNext
                    ? () => onPageChanged(pagination.page + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}
