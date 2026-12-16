import 'package:flutter/material.dart';

class UnifiedDialog {
  const UnifiedDialog({
    required this.platform,
    required this.id,
    required this.name,
    required this.preview,
    required this.unread,
    required this.onTap,
    this.onLongPress,
    this.assignee,
    this.tags = const [],
  });

  final String platform;
  final String id;
  final String name;
  final String preview;
  final bool unread;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? assignee;
  final List<String> tags;
}

class UnifiedInboxList extends StatelessWidget {
  const UnifiedInboxList({
    super.key,
    required this.dialogs,
    required this.mainTextColor,
    required this.mutedTextColor,
    required this.cardBorderColor,
    this.searchActive = false,
    this.onClearSearch,
  });

  final List<UnifiedDialog> dialogs;
  final Color mainTextColor;
  final Color mutedTextColor;
  final Color cardBorderColor;
  final bool searchActive;
  final VoidCallback? onClearSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (dialogs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searchActive ? Icons.search_off_outlined : Icons.forum_outlined,
              size: 28,
              color: mutedTextColor.withValues(alpha: .75),
            ),
            const SizedBox(height: 8),
            Text(
              searchActive ? 'Диалоги не найдены' : 'Диалогов пока нет',
              style: TextStyle(color: mutedTextColor),
              textAlign: TextAlign.center,
            ),
            if (searchActive && onClearSearch != null)
              TextButton(
                onPressed: onClearSearch,
                child: const Text('Очистить поиск'),
              )
            else
              Text(
                'Подключите канал или обновите данные',
                style: TextStyle(color: mutedTextColor),
              ),
          ],
        ),
      );
    }
    return ListView.separated(
      itemCount: dialogs.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: cardBorderColor),
      itemBuilder: (_, index) {
        final dialog = dialogs[index];
        return ListTile(
          dense: true,
          minTileHeight: 56,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          leading: CircleAvatar(
            radius: 16,
            backgroundColor: scheme.onSurface.withValues(alpha: .08),
            foregroundColor: mutedTextColor,
            child: Text(
              dialog.name.characters.firstOrNull?.toUpperCase() ?? '·',
            ),
          ),
          title: Text(
            dialog.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: mainTextColor, fontWeight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${dialog.platform} • ${dialog.preview}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: mutedTextColor, fontSize: 11),
              ),
              if ((dialog.assignee ?? '').isNotEmpty || dialog.tags.isNotEmpty)
                Text(
                  [
                    if ((dialog.assignee ?? '').isNotEmpty)
                      '↳ ${dialog.assignee}',
                    if (dialog.tags.isNotEmpty) '#${dialog.tags.join(' #')}',
                  ].join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: mutedTextColor, fontSize: 10),
                ),
            ],
          ),
          onTap: dialog.onTap,
          onLongPress: dialog.onLongPress,
          trailing: dialog.unread
              ? Semantics(
                  label: 'Непрочитанное',
                  child: Icon(Icons.circle, size: 8, color: scheme.primary),
                )
              : null,
        );
      },
    );
  }
}
