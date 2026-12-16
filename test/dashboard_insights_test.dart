import 'package:crm/widgets/dashboard_insights.dart';
import 'package:crm/widgets/crm_search_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Analytics visibility is saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardInsights(
              current: [],
              previous: [],
              newClients: 0,
              returningClients: 0,
              daysElapsed: 1,
              daysInPeriod: 31,
              isCurrentMonth: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Средний чек'), findsOneWidget);
    await tester.tap(find.byTooltip('Настроить аналитику'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Средний чек').last);
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('Средний чек'), findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'dashboard_insights',
      ),
      isNot(contains('Средний чек')),
    );
  });

  testWidgets('Search normalizes names and opens result', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CrmSearchDialog(
                  results: [
                    CrmSearchResult(
                      'Артём',
                      'Клиент',
                      'Volvo',
                      () => opened = true,
                    ),
                  ],
                ),
              ),
              child: const Text('Поиск'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Поиск'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'артем');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Артём'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });
}
