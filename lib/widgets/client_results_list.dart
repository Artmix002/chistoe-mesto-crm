import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';

/// Карточки результатов поиска клиентов с локальной пагинацией.
class ClientResultsList extends StatelessWidget {
  const ClientResultsList({
    super.key,
    required this.clients,
    required this.totalCount,
    required this.page,
    required this.pageCount,
    required this.canEdit,
    required this.onOpen,
    required this.onDelete,
    required this.onPageChanged,
    this.onResetFilters,
  });

  final List<Client> clients;
  final int totalCount;
  final int page;
  final int pageCount;
  final bool canEdit;
  final ValueChanged<Client> onOpen;
  final Future<void> Function(Client) onDelete;
  final ValueChanged<int> onPageChanged;
  final VoidCallback? onResetFilters;

  String _subtitle(Client client) {
    final contact = client.lastContact.isEmpty
        ? ''
        : ' • контакт ${client.lastContact.length > 10 ? client.lastContact.substring(0, 10) : client.lastContact}';
    return '${client.phone}${client.car.isEmpty ? '' : ' • ${client.car}'} • '
        '${client.status}${client.responsible.isEmpty ? '' : ' • ${client.responsible}'}$contact';
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (totalCount == 0)
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Icon(
                    onResetFilters == null
                        ? Icons.people_outline
                        : Icons.search_off_outlined,
                    size: 24,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    onResetFilters == null
                        ? 'Клиентов пока нет'
                        : 'Нет клиентов по выбранным фильтрам',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (onResetFilters != null)
                    TextButton(
                      onPressed: onResetFilters,
                      child: const Text('Сбросить фильтры'),
                    )
                  else ...[
                    const SizedBox(height: 4),
                    Text(
                      'Добавьте первого клиента, чтобы вести историю обращений.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ...clients.map(
        (client) => Card(
          child: ListTile(
            leading: CircleAvatar(
              child: Text(
                client.name.characters.firstOrNull?.toUpperCase() ?? '·',
              ),
            ),
            title: Text(client.name),
            subtitle: Text(_subtitle(client)),
            onTap: () => onOpen(client),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Удалить клиента',
              onPressed: canEdit ? () => unawaited(onDelete(client)) : null,
            ),
          ),
        ),
      ),
      if (totalCount > clients.length && pageCount > 1)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Предыдущая страница',
              onPressed: page == 0 ? null : () => onPageChanged(page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${page + 1} из $pageCount'),
            IconButton(
              tooltip: 'Следующая страница',
              onPressed: page + 1 >= pageCount
                  ? null
                  : () => onPageChanged(page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
    ],
  );
}
