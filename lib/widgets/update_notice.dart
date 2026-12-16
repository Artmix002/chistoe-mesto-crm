import 'package:flutter/material.dart';

class UpdateNotice extends StatelessWidget {
  const UpdateNotice({
    super.key,
    required this.version,
    required this.busy,
    required this.onUpdate,
  });

  final String version;
  final bool busy;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Icon(
              Icons.system_update_alt,
              color: colors.onPrimaryContainer,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Доступна версия $version',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: busy ? null : onUpdate,
              child: Text(busy ? 'Загрузка…' : 'Обновить'),
            ),
          ],
        ),
      ),
    );
  }
}
