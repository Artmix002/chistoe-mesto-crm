import 'package:crm/models.dart';
import 'package:crm/widgets/finance_intelligence_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows financial analytics without inventory', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FinanceIntelligenceDashboard(
              deals: [
                Deal(
                  id: 'd-1',
                  date: '17.11.2026',
                  clientId: 'c-1',
                  clientName: 'Иван',
                  service: 'Химчистка',
                  revenue: 5000,
                  expenses: 1000,
                  workerPayout: 1200,
                  businessReserve: 500,
                  ownerProfit: 2300,
                ),
              ],
              transactions: const [
                {'date': '17.11.2026', 'amount': -300, 'comment': 'Упаковка'},
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Финансовый обзор'), findsOneWidget);
    expect(find.text('Движение денег'), findsOneWidget);
    expect(find.text('Журнал движения товара'), findsNothing);
    expect(find.text('Товары и поставки'), findsNothing);
    expect(find.text('Бизнес-счёт'), findsWidgets);
    expect(find.textContaining('5 000'), findsWidgets);
    expect(find.text('Расходы по категориям'), findsOneWidget);
    expect(find.text('Без категории'), findsOneWidget);
  });
}
