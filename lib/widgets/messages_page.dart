import 'package:flutter/material.dart';

class MessagesPage extends StatelessWidget {
  const MessagesPage({
    super.key,
    required this.sections,
    required this.connectionCards,
    required this.pendingCount,
    required this.mainTextColor,
    required this.mutedTextColor,
    required this.canRetry,
    required this.onRetry,
    required this.onDiagnostics,
    this.onRefresh,
  });

  final List<Widget> sections;
  final List<Widget> connectionCards;
  final int pendingCount;
  final Color mainTextColor;
  final Color mutedTextColor;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onDiagnostics;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (onRefresh != null)
            TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Обновить сообщения'),
            ),
          OutlinedButton.icon(
            onPressed: onDiagnostics,
            icon: const Icon(Icons.health_and_safety_outlined, size: 18),
            label: const Text('Диагностика интеграций'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (pendingCount > 0)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final message = Text(
                'В очереди на отправку: $pendingCount',
                style: TextStyle(color: mainTextColor),
              );
              final retry = TextButton(
                onPressed: canRetry ? onRetry : null,
                child: const Text('Повторить сейчас'),
              );
              if (constraints.maxWidth < 380) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [message, retry],
                );
              }
              return Row(
                children: [
                  const Icon(Icons.schedule_send, color: Colors.orange),
                  const SizedBox(width: 8),
                  message,
                  const Spacer(),
                  retry,
                ],
              );
            },
          ),
        ),
      const SizedBox(height: 16),
      ...sections,
      if (connectionCards.isNotEmpty) ...[
        const SizedBox(height: 16),
        Wrap(spacing: 16, runSpacing: 16, children: connectionCards),
      ],
    ],
  );
}
