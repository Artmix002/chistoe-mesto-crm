// The dashboard deliberately uses small inline branches to keep the financial
// mapping next to the visual block it feeds.
// ignore_for_file: curly_braces_in_flow_control_structures

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../finance.dart';
import '../models.dart';
import 'dashboard_glass.dart';
import 'finance_design.dart';
import 'overview_charts.dart';

/// A compact financial cockpit built from the CRM's own source data. It keeps
/// deal and business-account data in the selected reporting period.
class FinanceIntelligenceDashboard extends StatelessWidget {
  const FinanceIntelligenceDashboard({
    super.key,
    required this.deals,
    required this.transactions,
    this.from,
    this.to,
  });

  final List<Deal> deals;
  final List<Map<String, dynamic>> transactions;
  final DateTime? from;
  final DateTime? to;

  @override
  Widget build(BuildContext context) {
    final report = _FinanceReport.build(
      deals: deals,
      transactions: transactions,
      from: from,
      to: to,
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surface = scheme.surface;
    final border = scheme.outlineVariant;
    final muted = scheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(report: report, muted: muted),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1120
                ? 4
                : constraints.maxWidth >= 420
                ? 2
                : 1;
            const gap = 12.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children:
                  [
                        _MetricCard(
                          title: 'Выручка',
                          value: formatRubles(report.snapshot.revenue),
                          caption: '${report.snapshot.dealCount} сделок',
                          icon: Icons.south_west_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          surface: surface,
                          border: border,
                        ),
                        _MetricCard(
                          title: 'Чистый результат',
                          value: formatRubles(report.ownerResult),
                          caption: 'после выплат и отчислений на бизнес-счёт',
                          icon: report.ownerResult >= 0
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: const Color(0xFF78C9A6),
                          surface: surface,
                          border: border,
                        ),
                        _MetricCard(
                          title: 'Бизнес-счёт',
                          value: formatRubles(report.businessBalance),
                          caption: '${report.transactionCount} операций',
                          icon: Icons.account_balance_wallet_outlined,
                          color: const Color(0xFF91B7F5),
                          surface: surface,
                          border: border,
                        ),
                        _MetricCard(
                          title: 'Расходы',
                          value: formatRubles(report.snapshot.expenses),
                          caption: 'по сделкам',
                          icon: Icons.receipt_long_outlined,
                          color: const Color(0xFFB5A0ED),
                          surface: surface,
                          border: border,
                        ),
                      ].indexed
                      .map(
                        (item) => SizedBox(
                          width: width,
                          child: DashboardReveal(
                            delay: item.$1 * .045,
                            distance: 8,
                            child: item.$2,
                          ),
                        ),
                      )
                      .toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        _FinanceTrend(deals: deals, from: from, to: to),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final allocation = _SectionCard(
              title: 'Распределение выручки',
              subtitle: 'Расходы, выплаты и доли по сделкам',
              icon: Icons.donut_large_rounded,
              surface: surface,
              border: border,
              child: _AllocationChart(report: report, muted: muted),
            );
            final expenses = _SectionCard(
              title: 'Расходы по категориям',
              subtitle: 'Списания бизнес-счёта за выбранный период',
              icon: Icons.bar_chart_rounded,
              surface: surface,
              border: border,
              child: _ExpenseCategories(
                transactions: transactions,
                from: from,
                to: to,
              ),
            );
            if (constraints.maxWidth < 850) {
              return Column(
                children: [allocation, const SizedBox(height: 12), expenses],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: allocation),
                const SizedBox(width: 14),
                Expanded(child: expenses),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        FinanceDetailSection(
          title: 'Движение денег',
          icon: Icons.swap_vert_rounded,
          subtitle: 'Сделки и операции бизнес-счёта',
          initiallyExpanded: true,
          child: _MoneyTimeline(items: report.moneyMoves, muted: muted),
        ),
      ],
    );
  }
}

class _FinanceTrend extends StatefulWidget {
  const _FinanceTrend({required this.deals, this.from, this.to});
  final List<Deal> deals;
  final DateTime? from, to;

  @override
  State<_FinanceTrend> createState() => _FinanceTrendState();
}

class _FinanceTrendState extends State<_FinanceTrend> {
  Set<OverviewSeries> series = {
    OverviewSeries.revenue,
    OverviewSeries.expenses,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OverviewChart(
      deals: widget.deals.where((deal) {
        final date = parseCrmDate(deal.date);
        if (date == null) return widget.from == null && widget.to == null;
        return (widget.from == null || !date.isBefore(widget.from!)) &&
            (widget.to == null || !date.isAfter(widget.to!));
      }).toList(),
      from: widget.from,
      to: widget.to,
      today: DateTime.now(),
      series: series,
      surfaceColor: colors.surface,
      borderColor: colors.outlineVariant,
      onToggle: (metric) => setState(() {
        final next = Set<OverviewSeries>.of(series);
        if (!next.remove(metric)) next.add(metric);
        series = next;
      }),
    );
  }
}

class _ExpenseCategories extends StatelessWidget {
  const _ExpenseCategories({required this.transactions, this.from, this.to});
  final List<Map<String, dynamic>> transactions;
  final DateTime? from, to;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sums = <String, double>{};
    for (final item in transactions) {
      final amount = (item['amount'] as num?)?.toDouble() ?? 0;
      final date = parseCrmDate(item['date']?.toString() ?? '');
      if (amount >= 0 || !amount.isFinite) continue;
      if ((from != null || to != null) && date == null) continue;
      if (date != null &&
          ((from != null && date.isBefore(from!)) ||
              (to != null && date.isAfter(to!))))
        continue;
      final category = item['category']?.toString().trim() ?? '';
      final key = category.isEmpty ? 'Без категории' : category;
      sums[key] = (sums[key] ?? 0) - amount;
    }
    final entries = sums.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty)
      return _Empty(
        label: 'Списаний за период нет',
        muted: colors.onSurfaceVariant,
      );
    final max = entries.first.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, entry) in entries.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(entry.key, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatRubles(entry.value),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: ColoredBox(
                    color: colors.onSurface.withValues(alpha: .07),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: entry.value / max),
                      duration: dashboardReduceMotion(context)
                          ? Duration.zero
                          : Duration(
                              milliseconds: 500 + (index * 35).clamp(0, 250),
                            ),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: value,
                        child: SizedBox(
                          height: 7,
                          child: ColoredBox(color: colors.primary),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.report, required this.muted});
  final _FinanceReport report;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasRevenue = report.snapshot.revenue > 0;
    final margin = report.snapshot.margin
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Финансовый обзор', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(report.periodLabel, style: TextStyle(color: muted)),
          ],
        ),
        Tooltip(
          message: hasRevenue
              ? 'Прибыль в процентах от выручки'
              : 'Маржа появится после отражения выручки',
          child: Text(
            hasRevenue ? 'Маржа $margin%' : 'Маржа —',
            style: TextStyle(
              color: hasRevenue && report.snapshot.margin < 0
                  ? theme.colorScheme.error
                  : muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.caption,
    required this.icon,
    required this.color,
    required this.surface,
    required this.border,
  });
  final String title, value, caption;
  final IconData icon;
  final Color color, surface, border;

  @override
  Widget build(BuildContext context) => DashboardGlass(
    surface: surface,
    border: border,
    cornerRadius: 20,
    animateHighlights: false,
    padding: const EdgeInsets.all(15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          caption,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.surface,
    required this.border,
    required this.child,
  });
  final String title, subtitle;
  final IconData icon;
  final Color surface, border;
  final Widget child;
  @override
  Widget build(BuildContext context) => DashboardGlass(
    surface: surface,
    border: border,
    cornerRadius: 22,
    animateHighlights: false,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class _AllocationChart extends StatelessWidget {
  const _AllocationChart({required this.report, required this.muted});
  final _FinanceReport report;
  final Color muted;
  @override
  Widget build(BuildContext context) {
    final values = <_Part>[
      _Part('Расходы', report.snapshot.expenses, const Color(0xFFA9BDF8)),
      _Part(
        'Исполнителям',
        report.snapshot.workerPayout,
        const Color(0xFFDAAED8),
      ),
      _Part(
        'Бизнес-счёт',
        report.snapshot.businessReserve,
        const Color(0xFF80CBB3),
      ),
      _Part(
        'Владельцам',
        math.max(0, report.ownerResult),
        Theme.of(context).colorScheme.primary,
      ),
    ];
    final total = values.fold<double>(0, (sum, part) => sum + part.value);
    if (total == 0)
      return _Empty(label: 'Нет распределённых сумм', muted: muted);
    return Column(
      children: [
        SizedBox(
          height: 112,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: dashboardReduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 850),
            curve: Curves.easeOutCubic,
            builder: (context, progress, child) => CustomPaint(
              painter: _DonutPainter(values, total, progress),
              child: child,
            ),
            child: Center(
              child: Text(
                formatRubles(total),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...values
            .where((p) => p.value > 0)
            .map(
              (p) => Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        p.label,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                    Text(
                      '${formatRubles(p.value)}  ${(p.value / total * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.total, this.progress);
  final List<_Part> parts;
  final double total, progress;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.min(size.width, size.height) - 12,
      height: math.min(size.width, size.height) - 12,
    );
    var start = -math.pi / 2;
    for (final p in parts) {
      if (p.value <= 0) continue;
      final sweep = p.value / total * math.pi * 2 * progress;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = p.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.total != total || old.parts != parts || old.progress != progress;
}

class _MoneyTimeline extends StatefulWidget {
  const _MoneyTimeline({required this.items, required this.muted});
  final List<_MoneyMove> items;
  final Color muted;

  @override
  State<_MoneyTimeline> createState() => _MoneyTimelineState();
}

class _MoneyTimelineState extends State<_MoneyTimeline> {
  var _showAll = false;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return _Empty(
        label: 'За выбранный период движений нет',
        muted: widget.muted,
      );
    }
    final items = _showAll ? widget.items : widget.items.take(7).toList();
    return Column(
      children: [
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: item.amount >= 0
                        ? const Color(0xFF159B6B).withValues(alpha: .12)
                        : const Color(0xFFE05263).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(
                    item.amount >= 0 ? Icons.add : Icons.remove,
                    size: 16,
                    color: item.amount >= 0
                        ? const Color(0xFF159B6B)
                        : const Color(0xFFE05263),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${item.date} · ${item.kind}',
                        style: TextStyle(fontSize: 11, color: widget.muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${item.amount >= 0 ? '+' : ''}${formatRubles(item.amount)}',
                  style: TextStyle(
                    fontSize: 13,
                    color: item.amount >= 0
                        ? const Color(0xFF159B6B)
                        : const Color(0xFFE05263),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.items.length > 7)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _showAll = !_showAll),
              icon: Icon(_showAll ? Icons.expand_less : Icons.expand_more),
              label: Text(
                _showAll
                    ? 'Свернуть ленту'
                    : 'Показать все (${widget.items.length})',
              ),
            ),
          ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.label, required this.muted});
  final String label;
  final Color muted;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 118,
    child: Center(
      child: Text(label, style: TextStyle(color: muted, fontSize: 12)),
    ),
  );
}

class _FinanceReport {
  _FinanceReport({
    required this.snapshot,
    required this.businessBalance,
    required this.ownerResult,
    required this.dayPoints,
    required this.moneyMoves,
    required this.transactionCount,
    required this.periodLabel,
  });
  final FinancialSnapshot snapshot;
  final double businessBalance, ownerResult;
  final int transactionCount;
  final List<_DayPoint> dayPoints;
  final List<_MoneyMove> moneyMoves;
  final String periodLabel;
  factory _FinanceReport.build({
    required List<Deal> deals,
    required List<Map<String, dynamic>> transactions,
    DateTime? from,
    DateTime? to,
  }) {
    bool included(String date) {
      final day = parseCrmDate(date);
      if (day == null) return from == null && to == null;
      return (from == null || !day.isBefore(from)) &&
          (to == null || !day.isAfter(to));
    }

    final periodDeals = deals.where((d) => included(d.date)).toList();
    final snapshot = summarizeDeals(periodDeals);
    final periodTransactions = transactions
        .where((t) => included(t['date']?.toString() ?? ''))
        .toList();
    final pointMap = <String, _DayPoint>{};
    for (final d in periodDeals) {
      final key = d.date;
      final old = pointMap[key] ?? _DayPoint(key, 0, 0);
      pointMap[key] = _DayPoint(
        key,
        old.revenue + d.revenue,
        old.expenses + d.expenses,
      );
    }
    final points = pointMap.values.toList()
      ..sort(
        (a, b) => (parseCrmDate(a.date) ?? DateTime(1900)).compareTo(
          parseCrmDate(b.date) ?? DateTime(1900),
        ),
      );
    final moves = <_MoneyMove>[];
    for (final d in periodDeals) {
      if (d.revenue != 0)
        moves.add(
          _MoneyMove(
            date: d.date,
            title: d.service.isEmpty ? d.clientName : d.service,
            amount: d.revenue,
            kind: 'Сделка',
          ),
        );
      if (d.businessReserve != 0)
        moves.add(
          _MoneyMove(
            date: d.date,
            title: 'Отчисление на бизнес-счёт',
            amount: d.businessReserve,
            kind: 'Бизнес-счёт',
          ),
        );
    }
    for (final t in periodTransactions) {
      final value = (t['amount'] as num?)?.toDouble() ?? 0;
      moves.add(
        _MoneyMove(
          date: t['date']?.toString() ?? '',
          title: t['comment']?.toString() ?? 'Операция',
          amount: value,
          kind: t['source'] == 'google_sheets' ? 'Расходы' : 'Операция',
        ),
      );
    }
    moves.sort(
      (a, b) => (parseCrmDate(b.date) ?? DateTime(1900)).compareTo(
        parseCrmDate(a.date) ?? DateTime(1900),
      ),
    );
    final label = from == null && to == null
        ? 'Все финансовые данные CRM'
        : '${_date(from!)} - ${_date(to ?? DateTime.now())}';
    return _FinanceReport(
      snapshot: snapshot,
      businessBalance: businessAccountBalance(deals, transactions),
      ownerResult: snapshot.effectiveOwnerProfit,
      dayPoints: points,
      moneyMoves: moves,
      transactionCount: periodTransactions.length,
      periodLabel: label,
    );
  }
}

class _DayPoint {
  const _DayPoint(this.date, this.revenue, this.expenses);
  final String date;
  final double revenue, expenses;
}

class _MoneyMove {
  const _MoneyMove({
    required this.date,
    required this.title,
    required this.amount,
    required this.kind,
  });
  final String date, title, kind;
  final double amount;
}

class _Part {
  const _Part(this.label, this.value, this.color);
  final String label;
  final double value;
  final Color color;
}

String _date(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year}';
