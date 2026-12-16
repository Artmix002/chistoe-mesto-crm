import 'package:flutter/material.dart';
import '../models.dart';

class ProductAvitoExpensesCard extends StatelessWidget {
  const ProductAvitoExpensesCard({super.key, required this.product});
  final Product product;
  String money(num? n) => n == null ? '—' : '${n.toStringAsFixed(2)} ₽';
  @override
  Widget build(BuildContext context) {
    final expense = product.avitoExpenses;
    final units = product.avitoSoldUnits;
    return Container(
      key: const Key('product-avito-expenses'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.primaryContainer.withValues(alpha: .22),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Расходы Авито · арт. ${product.sku}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (expense == null)
            Text(
              product.avitoExpenseError ??
                  'Расходы ещё не получены. Это не нулевые расходы.',
            )
          else ...[
            Text(
              'Всего: ${money(expense.total)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Деньгами: ${money(expense.money)} · Бонусами: ${money(expense.bonus)}',
            ),
            const SizedBox(height: 8),
            Text(
              'Продано: ${units.toStringAsFixed(units % 1 == 0 ? 0 : 2)} шт.',
            ),
            Text(
              units <= 0
                  ? 'После первой продажи расходы распределятся автоматически.'
                  : 'На одну проданную единицу: ${money(expense.total / units)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Период Авито: ${expense.from} — ${expense.to}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              'Доли пересчитываются при продаже и возврате. Округление до копеек учитывается в продажах.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
