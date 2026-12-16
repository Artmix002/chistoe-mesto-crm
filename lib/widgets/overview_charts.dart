import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../finance.dart';
import '../models.dart';
import 'dashboard_glass.dart';

({DateTime start, DateTime end})? previousDashboardPeriod(
  DateTime? from,
  DateTime? to,
) {
  if (from == null || to == null || to.isBefore(from)) return null;
  final end = DateTime(from.year, from.month, from.day - 1);
  if (from.day == 1 &&
      to.year == from.year &&
      to.month == from.month &&
      to.day == DateTime(from.year, from.month + 1, 0).day) {
    return (start: DateTime(from.year, from.month - 1), end: end);
  }
  final days =
      DateTime.utc(
        to.year,
        to.month,
        to.day,
      ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
      1;
  return (start: DateTime(from.year, from.month, from.day - days), end: end);
}

String? metricChange(double current, double previous) {
  if (!previous.isFinite || !current.isFinite || previous == 0) return null;
  final change = (current - previous) / previous.abs() * 100;
  if (!change.isFinite) return null;
  final amount = change.abs() < .5 && change != 0
      ? '<1'
      : change.abs().round().toString();
  return change == 0
      ? 'Без изменений'
      : '${change > 0 ? '↑' : '↓'} $amount% за период';
}

enum OverviewSeries {
  revenue('Выручка', Icons.payments_outlined),
  profit('Чистая прибыль', Icons.trending_up),
  expenses('Расходы', Icons.receipt_long_outlined),
  payroll('Зарплаты', Icons.groups_outlined);

  const OverviewSeries(this.label, this.icon);
  final String label;
  final IconData icon;

  double value(Deal deal) => switch (this) {
    revenue => deal.revenue,
    profit => deal.ownerProfit,
    expenses => deal.expenses,
    payroll => deal.workerPayout,
  };

  Color color(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return switch (this) {
      revenue => colors.primary,
      profit => dark ? const Color(0xFF80CBB3) : const Color(0xFF207762),
      expenses => dark ? const Color(0xFFA9BDF8) : const Color(0xFF4962A7),
      payroll => dark ? const Color(0xFFDAAED8) : const Color(0xFF8A4F86),
    };
  }
}

class OverviewChart extends StatefulWidget {
  const OverviewChart({
    super.key,
    required this.deals,
    required this.from,
    required this.to,
    required this.today,
    required this.series,
    required this.onToggle,
    required this.surfaceColor,
    required this.borderColor,
  });

  final List<Deal> deals;
  final DateTime? from, to;
  final DateTime today;
  final Set<OverviewSeries> series;
  final ValueChanged<OverviewSeries> onToggle;
  final Color surfaceColor, borderColor;

  @override
  State<OverviewChart> createState() => _OverviewChartState();
}

class _OverviewChartState extends State<OverviewChart>
    with TickerProviderStateMixin {
  final _focus = FocusNode(debugLabel: 'График показателей');
  int? _selected;

  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );
  late final _lineOpacity = {
    for (final metric in OverviewSeries.values)
      metric: AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 280),
        value: widget.series.contains(metric) ? 1 : 0,
      ),
  };
  late final _repaint = Listenable.merge([_reveal, ..._lineOpacity.values]);
  bool? _reduceMotion;
  List<List<double>> _last = const [], _origin = const [];
  double _sample(List<List<double>> values, double fraction, int metric) {
    final x = fraction * (values.length - 1);
    final a = values[x.floor()][metric];
    return a + (values[x.ceil()][metric] - a) * (x - x.floor());
  }

  double _heightAt(double fraction, int metric) {
    final end = _sample(_last, fraction, metric);
    if (_origin.isEmpty || _reveal.isCompleted) return end;
    final start = _sample(_origin, fraction, metric);
    return start + (end - start) * Curves.easeOutCubic.transform(_reveal.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_reduceMotion == reduce) return;
    final firstBuild = _reduceMotion == null;
    _reduceMotion = reduce;
    if (reduce) {
      _reveal.value = 1;
      for (final entry in _lineOpacity.entries) {
        entry.value.value = widget.series.contains(entry.key) ? 1 : 0;
      }
    } else if (firstBuild) {
      _reveal.forward();
    }
  }

  @override
  void didUpdateWidget(covariant OverviewChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.from != oldWidget.from || widget.to != oldWidget.to) {
      _selected = null;
      _origin = [
        for (var i = 0; i < _last.length; i++)
          [
            for (final m in OverviewSeries.values)
              _heightAt(i / math.max(1, _last.length - 1), m.index),
          ],
      ];
      if (_reduceMotion == false) _reveal.forward(from: 0);
    } else if (oldWidget.deals.isEmpty &&
        widget.deals.isNotEmpty &&
        _reduceMotion == false) {
      _reveal.forward(from: 0);
    }
    for (final entry in _lineOpacity.entries) {
      final enabled = widget.series.contains(entry.key);
      if (enabled == oldWidget.series.contains(entry.key)) continue;
      if (_reduceMotion == true) {
        entry.value.value = enabled ? 1 : 0;
      } else {
        entry.value.animateTo(enabled ? 1 : 0, curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _reveal.dispose();
    for (final controller in _lineOpacity.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dates = MaterialLocalizations.of(context);
    final series = OverviewSeries.values.where(widget.series.contains).toList();
    final dated = <(DateTime, Deal)>[
      for (final deal in widget.deals)
        if (parseCrmDate(deal.date) case final date?) (_chartDate(date), deal),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final first = widget.from == null
        ? dated.firstOrNull?.$1
        : _chartDate(widget.from!);
    final last = widget.to == null
        ? dated.lastOrNull?.$1
        : _chartDate(widget.to!);
    final days = first == null || last == null
        ? 0
        : last.difference(first).inDays + 1;
    final step = days <= 62 ? 1 : (days / 420).ceil() * 7;
    final points = [
      for (var start = 0; start < days; start += step)
        _ChartPoint(
          first!.add(Duration(days: start)),
          first.add(Duration(days: math.min(start + step, days) - 1)),
        ),
    ];
    for (final (date, deal) in dated) {
      if (first == null ||
          last == null ||
          date.isBefore(first) ||
          date.isAfter(last)) {
        continue;
      }
      final point = points[date.difference(first).inDays ~/ step];
      for (final metric in OverviewSeries.values) {
        final value = metric.value(deal);
        if (value.isFinite) point.totals[metric.index] += value;
      }
    }

    final lastRecorded = dated.lastOrNull?.$1;
    final today = _chartDate(widget.today);
    final cutoff = lastRecorded != null && lastRecorded.isAfter(today)
        ? lastRecorded
        : today;
    final visible = dated.isEmpty || series.isEmpty
        ? 0
        : points.where((point) => !point.from.isAfter(cutoff)).length;
    final active = visible == 0 ? null : _selected?.clamp(0, visible - 1);
    final preview = active == null ? null : points[active];
    final values = [
      for (final point in points.take(visible))
        for (final metric in series) point.totals[metric.index],
    ];
    final low = values.fold<double>(0, math.min);
    final high = values.fold<double>(0, math.max);
    final magnitude = math.pow(
      10,
      (math.log(math.max(high - low, 1000) / 3) / math.ln10).floor(),
    );
    final tick = ((high - low) / 3 / magnitude).ceil().clamp(1, 10) * magnitude;
    final min = (low / tick).floor() * tick;
    final max = math.max(min + tick, (high / tick).ceil() * tick);
    _last = [
      for (final p in points.take(visible))
        [for (final v in p.totals) ((max - v) / (max - min)).toDouble()],
    ];
    final axis = [for (num value = max; value >= min; value -= tick) value];
    final smallText = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    String range(_ChartPoint point) => point.from == point.to
        ? dates.formatCompactDate(point.from)
        : '${dates.formatCompactDate(point.from)} — ${dates.formatCompactDate(point.to)}';

    void select(int index) {
      if (visible == 0) return;
      final next = index.clamp(0, visible - 1);
      if (_selected != next) setState(() => _selected = next);
    }

    return DashboardGlass(
      padding: const EdgeInsets.all(16),
      surface: widget.surfaceColor,
      border: widget.borderColor,
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  'Динамика показателей',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text('₽', style: smallText),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final metric in OverviewSeries.values)
                FilterChip(
                  label: Text(
                    metric.label,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: widget.series.contains(metric)
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  avatar: Icon(
                    Icons.circle,
                    size: 9,
                    color: metric.color(colors),
                  ),
                  showCheckmark: false,
                  selected: widget.series.contains(metric),
                  selectedColor: metric.color(colors).withValues(alpha: .13),
                  onSelected: (_) => widget.onToggle(metric),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final plotHeight = constraints.maxWidth < 520 ? 160.0 : 232.0;
              final labelCount = constraints.maxWidth < 450 ? 2 : 5;
              String axisAmount(num value) {
                if (value.abs() >= 1000000 && value % 100000 == 0) {
                  final scaled = (value / 1000000).toStringAsFixed(1);
                  return '${scaled.replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',')} млн';
                }
                if (value.abs() >= 10000 && value % 1000 == 0) {
                  return '${dates.formatDecimal((value / 1000).round())} тыс.';
                }
                return dates.formatDecimal(value.round());
              }

              return Row(
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (visible > 0)
                    SizedBox(
                      height: plotHeight,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final value in axis)
                            Text(axisAmount(value), style: smallText),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Column(
                      spacing: 8,
                      children: [
                        Focus(
                          focusNode: _focus,
                          canRequestFocus: visible > 0,
                          onKeyEvent: (_, event) {
                            if (event is KeyUpEvent) {
                              return KeyEventResult.ignored;
                            }
                            final direction = switch (event.logicalKey) {
                              LogicalKeyboardKey.arrowLeft => -1,
                              LogicalKeyboardKey.arrowRight => 1,
                              _ => 0,
                            };
                            if (direction == 0) return KeyEventResult.ignored;
                            select(
                              (active ?? (direction > 0 ? -1 : visible)) +
                                  direction,
                            );
                            return KeyEventResult.handled;
                          },
                          child: SizedBox(
                            height: plotHeight,
                            child: LayoutBuilder(
                              builder: (context, plot) {
                                void selectAt(double x) {
                                  if (points.length <= 1) {
                                    select(0);
                                    return;
                                  }
                                  final index =
                                      (x / plot.maxWidth * (points.length - 1))
                                          .round();
                                  if (index < visible) select(index);
                                }

                                return MouseRegion(
                                  cursor: visible > 0
                                      ? SystemMouseCursors.precise
                                      : MouseCursor.defer,
                                  onHover: visible > 0
                                      ? (event) =>
                                            selectAt(event.localPosition.dx)
                                      : null,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapDown: visible > 0
                                        ? (event) {
                                            _focus.requestFocus();
                                            selectAt(event.localPosition.dx);
                                          }
                                        : null,
                                    onHorizontalDragUpdate: visible > 0
                                        ? (event) =>
                                              selectAt(event.localPosition.dx)
                                        : null,
                                    child: Semantics(
                                      key: const ValueKey(
                                        'dashboard-chart-plot',
                                      ),
                                      label:
                                          'Линейный график. Выберите дату касанием или клавишами со стрелками',
                                      onIncrease:
                                          active == visible - 1 || visible == 0
                                          ? null
                                          : () => select((active ?? -1) + 1),
                                      onDecrease: active == null || active == 0
                                          ? null
                                          : () => select(active - 1),
                                      child: CustomPaint(
                                        painter: _TrendPainter(
                                          heightAt: _origin.isEmpty
                                              ? null
                                              : _heightAt,
                                          points: points,
                                          visible: visible,
                                          active: active,
                                          lineOpacity: _lineOpacity,
                                          reveal: _reveal,
                                          repaint: _repaint,
                                          colors: colors,
                                          min: min.toDouble(),
                                          max: max.toDouble(),
                                          gridRows: axis.length,
                                        ),
                                        child: Center(
                                          child: visible > 0
                                              ? const SizedBox.expand()
                                              : Text(
                                                  series.isEmpty
                                                      ? 'Выберите показатели'
                                                      : widget.deals.isEmpty
                                                      ? 'За период сделок пока нет'
                                                      : 'Нет сделок с датой за период',
                                                  style: TextStyle(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                  textAlign: TextAlign.center,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        if (first != null && last != null)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final offset in {
                                for (var i = 0; i < labelCount; i++)
                                  ((days - 1) * i / (labelCount - 1)).round(),
                              })
                                Flexible(
                                  child: Text(
                                    dates.formatShortMonthDay(
                                      first.add(Duration(days: offset)),
                                    ),
                                    style: smallText,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (visible > 0)
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: .04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Text(
                      preview == null
                          ? 'Выберите дату на графике'
                          : range(preview),
                      style: theme.textTheme.labelMedium,
                    ),
                    if (preview != null)
                      for (final metric in series)
                        Text(
                          '${metric.label} · ${formatRubles(preview.totals[metric.index])}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: metric.color(colors),
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

DateTime _chartDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class _ChartPoint {
  _ChartPoint(this.from, this.to);
  final DateTime from, to;
  final totals = List<double>.filled(OverviewSeries.values.length, 0);
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.heightAt,
    required this.points,
    required this.visible,
    required this.active,
    required this.lineOpacity,
    required this.reveal,
    required Listenable repaint,
    required this.colors,
    required this.min,
    required this.max,
    required this.gridRows,
  }) : super(repaint: repaint);
  final double Function(double, int)? heightAt;
  final List<_ChartPoint> points;
  final int visible, gridRows;
  final int? active;
  final Map<OverviewSeries, Animation<double>> lineOpacity;
  final Animation<double> reveal;
  final ColorScheme colors;
  final double min, max;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = colors.outlineVariant.withValues(alpha: .65);
    for (var row = 0; row < gridRows; row++) {
      final y = (size.height - 2) * row / (gridRows - 1) + 1;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (visible == 0) return;
    if (min < 0 && max > 0) {
      final y = size.height * max / (max - min);
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = colors.outline,
      );
    }
    double x(int index) => points.length == 1
        ? size.width / 2
        : 3 + (size.width - 6) * index / (points.length - 1);
    Offset position(int index, OverviewSeries metric) => Offset(
      x(index),
      3 +
          (size.height - 6) *
              (heightAt?.call(index / math.max(1, visible - 1), metric.index) ??
                  (max - points[index].totals[metric.index]) / (max - min)),
    );
    if (active case final index?) {
      canvas.drawLine(
        Offset(x(index), 0),
        Offset(x(index), size.height),
        Paint()..color = colors.outline,
      );
    }
    canvas.save();
    final progress = heightAt == null
        ? Curves.easeOutCubic.transform(reveal.value)
        : 1.0;
    canvas.clipRect(
      Rect.fromLTWH(0, 0, (x(visible - 1) + 5) * progress, size.height),
    );
    for (final (metric, opacity) in lineOpacity.entries.map(
      (entry) => (entry.key, entry.value.value),
    )) {
      if (opacity <= .001) continue;
      final color = metric.color(colors).withValues(alpha: opacity);
      final start = position(0, metric);
      final path = Path()..moveTo(start.dx, start.dy);
      for (var index = 1; index < visible; index++) {
        final point = position(index, metric);
        final previous = position(index - 1, metric);
        final bend = (point.dx - previous.dx) * .32;
        path.cubicTo(
          previous.dx + bend,
          previous.dy,
          point.dx - bend,
          point.dy,
          point.dx,
          point.dy,
        );
      }
      if (metric == OverviewSeries.revenue && visible > 1) {
        final baseline = 3 + (size.height - 6) * max / (max - min);
        final area = Path.from(path)
          ..lineTo(x(visible - 1), baseline)
          ..lineTo(start.dx, baseline)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: .28 * opacity),
                color.withValues(alpha: .015 * opacity),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      if (visible == 1) canvas.drawCircle(start, 3, Paint()..color = color);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.4,
      );
      if (active case final index?) {
        final point = position(index, metric);
        canvas.drawCircle(
          point,
          11,
          Paint()..color = color.withValues(alpha: .19 * opacity),
        );
        canvas.drawCircle(point, 5, Paint()..color = colors.surface);
        canvas.drawCircle(point, 3, Paint()..color = color);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => true;
}
