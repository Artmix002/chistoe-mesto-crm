import 'package:flutter/material.dart';

import '../finance.dart' show formatRubles;

/// Краткий список финансовых операций за выбранный период.
class LocalOperationsList extends StatelessWidget {
  const LocalOperationsList({super.key, required this.operations});

  final List<Map<String, dynamic>> operations;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFB2B8C2)
        : const Color(0xFF626975);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (operations.isEmpty)
          Text(
            'Операций за выбранный период нет.',
            style: TextStyle(color: muted),
          )
        else
          ...operations.take(50).map((operation) {
            final amount = (operation['amount'] as num?)?.toDouble() ?? 0;
            final source = operation['source'] == 'google_sheets'
                ? 'Импорт из архива'
                : 'CRM';
            final tint = amount >= 0
                ? const Color(0xFF78C9A6)
                : const Color(0xFFE99C9C);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      amount >= 0
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      color: tint,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          operation['comment']?.toString() ?? 'Операция',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${operation['date'] ?? ''} • $source',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${amount > 0 ? '+' : ''}${formatRubles(amount)}',
                    style: TextStyle(color: tint, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
