import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dashboard_dialog.dart';

class PinChangeDialog extends StatefulWidget {
  const PinChangeDialog({super.key, required this.onSave});

  final Future<void> Function(String current, String next) onSave;

  @override
  State<PinChangeDialog> createState() => _PinChangeDialogState();
}

class _PinChangeDialogState extends State<PinChangeDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    if ([_current, _next, _confirm].any((field) => field.text.length != 4)) {
      setState(() => _error = 'Введите четыре цифры в каждом поле.');
      return;
    }
    if (_next.text != _confirm.text || _current.text == _next.text) {
      setState(() => _error = 'Проверьте новый PIN и его подтверждение.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_current.text, _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool first = false,
    bool last = false,
  }) => TextField(
    controller: controller,
    autofocus: first,
    enabled: !_saving,
    obscureText: true,
    enableSuggestions: false,
    autocorrect: false,
    keyboardType: TextInputType.number,
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ],
    onSubmitted: last ? (_) => _save() : null,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: DashboardAlertDialog(
      title: const Text('Изменить PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(_current, 'Текущий PIN', first: true),
          const SizedBox(height: 12),
          _field(_next, 'Новый PIN'),
          const SizedBox(height: 12),
          _field(_confirm, 'Повторите новый PIN', last: true),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Сохраняем…' : 'Сохранить'),
        ),
      ],
    ),
  );
}
