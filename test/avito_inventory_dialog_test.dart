import 'package:crm/widgets/avito_inventory_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Missing stock remains unknown and comparison mode is explicit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AvitoInventoryDialog(
            profileName: 'Vibe Store',
            userId: '1',
            load: () async => {
              'configured': true,
              'userId': '1',
              'stockWritesEnabled': false,
              'stockRows': [
                {
                  'sku': '0042',
                  'itemId': 8459493478,
                  'quantity': 4,
                  'avitoQuantity': null,
                  'error': 'Авито не вернул остаток',
                  'status': 'error',
                },
              ],
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Авито не вернул остаток'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('Режим сверки'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Another account data is hidden', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AvitoInventoryDialog(
            profileName: 'Vibe Store',
            userId: '1',
            load: () async => {
              'configured': true,
              'userId': '2',
              'stockRows': [
                {'sku': 'PRIVATE-OTHER-ACCOUNT', 'quantity': 4},
              ],
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Данные другого профиля скрыты'), findsOneWidget);
    expect(find.text('PRIVATE-OTHER-ACCOUNT'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
