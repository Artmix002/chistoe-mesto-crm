import 'package:crm/widgets/glass_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Glass action menu selects an item', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardGlassMenu<String>(
            tooltip: 'Действия',
            onSelected: (value) => selected = value,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Изменить')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Действия'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить'));
    await tester.pumpAndSettle();
    expect(selected, 'edit');
  });
}
