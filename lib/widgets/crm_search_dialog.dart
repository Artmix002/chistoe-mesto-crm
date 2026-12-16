import 'package:flutter/material.dart';

import 'dashboard_dialog.dart';

class CrmSearchResult {
  const CrmSearchResult(this.title, this.subtitle, this.keywords, this.onOpen);

  final String title, subtitle, keywords;
  final VoidCallback onOpen;
}

class CrmSearchDialog extends StatefulWidget {
  const CrmSearchDialog({super.key, required this.results});
  final List<CrmSearchResult> results;

  @override
  State<CrmSearchDialog> createState() => _CrmSearchDialogState();
}

class _CrmSearchDialogState extends State<CrmSearchDialog> {
  String query = '';
  String normalize(String s) => s.toLowerCase().replaceAll('ё', 'е').trim();

  @override
  Widget build(BuildContext context) {
    final terms = normalize(
      query,
    ).split(RegExp(r'\s+')).where((s) => s.isNotEmpty);
    final matches = query.trim().isEmpty
        ? <CrmSearchResult>[]
        : widget.results
              .where(
                (r) => terms.every(
                  (term) => normalize(
                    '${r.title} ${r.subtitle} ${r.keywords}',
                  ).contains(term),
                ),
              )
              .take(50)
              .toList();
    return DashboardAlertDialog(
      width: 580,
      title: const Text('Поиск по CRM'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Клиент, телефон, автомобиль или сделка',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => query = value),
          ),
          const SizedBox(height: 12),
          if (query.trim().isNotEmpty && matches.isEmpty)
            const Text('Ничего не найдено'),
          for (final result in matches)
            ListTile(
              title: Text(result.title),
              subtitle: Text(result.subtitle),
              onTap: () {
                Navigator.pop(context);
                result.onOpen();
              },
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
