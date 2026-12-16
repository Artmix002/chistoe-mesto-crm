import 'package:crm/models.dart' show Deal;
import 'package:crm/widgets/dashboard_dialog.dart';
import 'package:crm/widgets/overview_charts.dart';
import 'package:crm/widgets/dashboard_background.dart';
import 'package:crm/widgets/dashboard_glass.dart';
import 'package:crm/widgets/overview_dashboard.dart';
import 'package:crm/widgets/deals_kanban_board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('metric comparisons use the preceding month or equal-length range', () {
    expect(previousDashboardPeriod(DateTime(2024, 3), DateTime(2024, 3, 31)), (
      start: DateTime(2024, 2),
      end: DateTime(2024, 2, 29),
    ));
    expect(
      previousDashboardPeriod(DateTime(2026, 1, 2), DateTime(2026, 1, 5)),
      (start: DateTime(2025, 12, 29), end: DateTime(2026, 1, 1)),
    );
    expect(previousDashboardPeriod(null, null), isNull);
    expect(metricChange(0, 0), isNull);
    expect(metricChange(-50, -100), startsWith('↑ 50%'));
    expect(metricChange(50, 100), startsWith('↓ 50%'));
  });
  testWidgets('chart interpolates through interrupted changes of range', (
    tester,
  ) async {
    Widget chart(int days) => MaterialApp(
      home: Scaffold(
        body: OverviewChart(
          deals: [
            Deal.fromJson({'date': '01.03.2026', 'revenue': 100}),
            Deal.fromJson({'date': '12.03.2026', 'revenue': 400}),
          ],
          from: DateTime(2026, 3),
          to: DateTime(2026, 3, days),
          today: DateTime(2026, 4),
          series: const {OverviewSeries.revenue},
          onToggle: (_) {},
          surfaceColor: Colors.white,
          borderColor: Colors.grey,
        ),
      ),
    );
    await tester.pumpWidget(chart(31));
    await tester.pumpAndSettle();
    for (final days in [7, 1, 15, 31]) {
      await tester.pumpWidget(chart(days));
      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dashboard-chart-plot')), findsOneWidget);
  });
  testWidgets('deal opens from source and returns to it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDealWindow<void>(
                context: context,
                origin: const Rect.fromLTWH(10, 30, 140, 80),
                builder: (_) =>
                    const DashboardAlertDialog(title: Text('Карточка')),
              ),
              child: const Text('Сделка'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Сделка'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final start = tester.getCenter(find.text('Карточка'));
    await tester.pumpAndSettle();
    final end = tester.getCenter(find.text('Карточка'));
    expect(start.dx, lessThan(end.dx));
    Navigator.pop(tester.element(find.text('Карточка')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 270));
    expect(tester.getCenter(find.text('Карточка')).dx, lessThan(end.dx));
    await tester.pumpAndSettle();
    expect(find.text('Карточка'), findsNothing);
  });
  testWidgets('live wallpaper stops for reduced motion', (tester) async {
    Widget frame(CrmMotion level) => MaterialApp(
      home: MotionScope(
        level: level,
        live: true,
        child: const DashboardAmbientBackdrop(),
      ),
    );
    await tester.pumpWidget(frame(CrmMotion.full));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(frame(CrmMotion.minimal));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
  testWidgets('dashboard blocks resize and reorder', (tester) async {
    var order = ['metrics', 'chart', 'services', 'insights'];
    var compact = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, refresh) => OverviewDashboard(
              metrics: const [],
              loading: false,
              surfaceColor: Colors.white,
              borderColor: Colors.grey,
              mainTextColor: Colors.black,
              mutedTextColor: Colors.black54,
              chart: const SizedBox(height: 100, child: Text('Chart')),
              services: const SizedBox(height: 80, child: Text('Services')),
              compact: compact,
              order: order,
              onLayout: (o, c) => refresh(() {
                order = o;
                compact = c;
              }),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Настроить дашборд'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('На половину ширины').at(1));
    await tester.pumpAndSettle();
    expect(compact, contains('chart'));
    expect(tester.getSize(find.text('Chart')).width, lessThan(400));
    await tester.dragFrom(
      tester.getCenter(find.text('Услуги')),
      tester.getCenter(find.text('Chart')) -
          tester.getCenter(find.text('Услуги')),
    );
    await tester.pumpAndSettle();
    expect(order.indexOf('services'), lessThan(order.indexOf('chart')));
  });
  testWidgets(
    'dragging a deal proposes a stage and preserves the original row',
    (tester) async {
      final row = List.filled(22, '')
        ..[16] = 'Новый лид'
        ..[17] = 'Тестовый клиент';
      String? proposed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DealsKanbanBoard(
              rows: [row],
              canEdit: true,
              onShowTable: () {},
              onAddDeal: () {},
              onOpenDeal: (_) {},
              onStage: (r, s, rect) {
                expect(r, same(row));
                proposed = s;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Тестовый клиент')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveTo(tester.getCenter(find.text('Написал')));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(proposed, 'Написал');
      expect(row[16], 'Новый лид');
    },
  );
}
