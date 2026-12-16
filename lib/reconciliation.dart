import 'deal_logic.dart';
import 'finance.dart';
import 'models.dart';

class FinancialReconciliation {
  const FinancialReconciliation({
    required this.dealRevenue,
    required this.dealExpenses,
    required this.dealCount,
    required this.accountingRevenue,
    required this.accountingExpenses,
    required this.accountingRowCount,
    required this.expensesSheetAmount,
    required this.expensesSheetCount,
  });

  final double dealRevenue;
  final double dealExpenses;
  final int dealCount;
  final double? accountingRevenue;
  final double? accountingExpenses;
  final int accountingRowCount;
  final double expensesSheetAmount;
  final int expensesSheetCount;

  bool get hasAccountingComparison =>
      accountingRevenue != null || accountingExpenses != null;

  List<String> get discrepancies {
    const tolerance = .01;
    final result = <String>[];
    if (accountingRevenue != null &&
        (dealRevenue - accountingRevenue!).abs() > tolerance) {
      result.add('Выручка сделок отличается от листа «Основное»');
    }
    if (accountingExpenses != null &&
        (dealExpenses - accountingExpenses!).abs() > tolerance) {
      result.add('Расходы сделок отличаются от листа «Основное»');
    }
    return result;
  }

  bool get isReconciled => hasAccountingComparison && discrepancies.isEmpty;
}

String _normalizeHeader(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'\\s+'), ' ');

int _findHeaderIndex(List<String> headers, Iterable<String> alternatives) {
  final normalized = headers.map(_normalizeHeader).toList();
  for (final alternative in alternatives) {
    final index = normalized.indexOf(_normalizeHeader(alternative));
    if (index >= 0) return index;
  }
  return -1;
}

/// A dated report can only compare source rows that have calendar dates.
List<List<String>> accountingRowsForPeriod(
  List<List<String>> rows, {
  required DateTime? from,
  required DateTime? to,
}) {
  if (rows.isEmpty || from == null || to == null) return rows;
  final header = rows.first;
  final dateColumn = _findHeaderIndex(header, const ['Дата', 'Дата операции']);
  if (dateColumn < 0) return const [];
  return [
    header,
    for (final row in rows.skip(1))
      if (row.length > dateColumn &&
          isDateWithinPeriod(row[dateColumn], from: from, to: to))
        row,
  ];
}

double? _sumNamedColumn(
  List<List<String>> rows,
  Iterable<String> alternatives,
) {
  if (rows.isEmpty) return null;
  final valueIndex = _findHeaderIndex(rows.first, alternatives);
  if (valueIndex < 0) return null;
  return rows.skip(1).fold<double>(0, (sum, row) {
    return sum +
        (valueIndex < row.length ? parseLocalizedNumber(row[valueIndex]) : 0);
  });
}

FinancialReconciliation reconcileFinanceSources({
  required Iterable<Deal> deals,
  required Iterable<List<String>> accountingRows,
  required Iterable<Map<String, dynamic>> transactions,
  DateTime? from,
  DateTime? to,
}) {
  final dealValues = deals.toList(growable: false);
  final accounting = accountingRowsForPeriod(
    accountingRows.toList(growable: false),
    from: from,
    to: to,
  );
  final expenseTransactions = transactions.where(
    (item) => item['source']?.toString() == 'google_sheets',
  );
  var expensesSheetAmount = 0.0;
  var expensesSheetCount = 0;
  for (final item in expenseTransactions) {
    if (from != null &&
        to != null &&
        !isDateWithinPeriod(
          item['date']?.toString() ?? '',
          from: from,
          to: to,
        )) {
      continue;
    }
    final raw = item['amount'];
    final amount = raw is num
        ? raw.toDouble()
        : parseLocalizedNumber(raw?.toString() ?? '');
    expensesSheetAmount += amount.abs();
    expensesSheetCount++;
  }
  return FinancialReconciliation(
    dealRevenue: dealValues.fold(0, (sum, deal) => sum + deal.revenue),
    dealExpenses: dealValues.fold(0, (sum, deal) => sum + deal.expenses),
    dealCount: dealValues.length,
    accountingRevenue: _sumNamedColumn(accounting, const [
      'Выручка',
      'Доходы',
      'Доход',
    ]),
    accountingExpenses: _sumNamedColumn(accounting, const [
      'Расходы',
      'Расход',
    ]),
    accountingRowCount: accounting.length > 1 ? accounting.length - 1 : 0,
    expensesSheetAmount: expensesSheetAmount,
    expensesSheetCount: expensesSheetCount,
  );
}
