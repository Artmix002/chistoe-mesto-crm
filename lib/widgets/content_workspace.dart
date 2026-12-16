import 'dashboard_dialog.dart';
import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../content_draft.dart';
import '../content_publish.dart';

class ContentWorkspace extends StatefulWidget {
  const ContentWorkspace({
    super.key,
    required this.drafts,
    required this.canEdit,
    required this.canConfigure,
    required this.onSave,
    required this.onPickPhotos,
    required this.onReadConnection,
    required this.onSaveConnection,
    required this.onPublish,
  });

  final List<ContentDraft> drafts;
  final bool canEdit;
  final bool canConfigure;
  final Future<void> Function(ContentDraft) onSave;
  final Future<List<String>> Function(int) onPickPhotos;
  final Future<ContentConnection> Function(ContentChannel) onReadConnection;
  final Future<void> Function(ContentChannel, ContentConnection)
  onSaveConnection;
  final Future<String> Function(ContentChannel, ContentDraft) onPublish;

  @override
  State<ContentWorkspace> createState() => _ContentWorkspaceState();
}

class _ContentWorkspaceState extends State<ContentWorkspace> {
  var _channels = false;
  final _configured = <ContentChannel>{};

  @override
  void initState() {
    super.initState();
    unawaited(_readChannels());
  }

  Future<void> _readChannels() async {
    final active = <ContentChannel>{};
    for (final channel in ContentChannel.values.where(
      (item) => item.automatic,
    )) {
      try {
        final saved = await widget.onReadConnection(channel);
        if (saved.destination.isNotEmpty && saved.token.isNotEmpty) {
          active.add(channel);
        }
      } catch (_) {
        continue;
      }
    }
    if (mounted) {
      setState(() {
        _configured
          ..clear()
          ..addAll(active);
      });
    }
  }

  Future<void> _configure(ContentChannel channel) async {
    final connection = await widget.onReadConnection(channel);
    if (!mounted) return;
    final destination = TextEditingController(text: connection.destination);
    final token = TextEditingController(text: connection.token);
    Future<void>? transition;
    final updated = await showDialog<ContentConnection>(
      context: context,
      builder: (context) {
        transition ??= ModalRoute.of(context)?.completed;
        return StatefulBuilder(
          builder: (context, update) => DashboardAlertDialog(
            title: Text(channel.title),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    Text(switch (channel) {
                      ContentChannel.vk =>
                        'Укажите числовой ID сообщества и токен с доступом к стене и фотографиям.',
                      ContentChannel.instagram =>
                        'Нужен профессиональный аккаунт и токен Instagram с правом публикации контента.',
                      ContentChannel.telegram || ContentChannel.max =>
                        'Добавьте бота администратором канала с правом отправлять посты, затем укажите его токен.',
                      _ => '',
                    }),
                    TextField(
                      controller: destination,
                      decoration: InputDecoration(
                        labelText: channel.destinationLabel,
                      ),
                      onChanged: (_) => update(() {}),
                    ),
                    TextField(
                      controller: token,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Токен доступа',
                      ),
                      onChanged: (_) => update(() {}),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (connection.token.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, (destination: '', token: '')),
                  child: const Text('Отключить'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed:
                    destination.text.trim().isEmpty || token.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, (
                        destination: destination.text.trim(),
                        token: token.text.trim(),
                      )),
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    );
    await transition;
    destination.dispose();
    token.dispose();
    if (updated != null) {
      try {
        await widget.onSaveConnection(channel, updated);
        await _readChannels();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить подключение.')),
          );
        }
      }
    }
  }

  void _edit([ContentDraft? draft]) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ContentComposer(
        workspace: widget,
        configured: Set.of(_configured),
        draft:
            draft ??
            ContentDraft(
              id: 'post-${DateTime.now().microsecondsSinceEpoch}',
              title: '',
              updatedAt: DateTime.now(),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.article_outlined),
                  label: Text('Публикации'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.hub_outlined),
                  label: Text('Каналы'),
                ),
              ],
              showSelectedIcon: false,
              selected: {_channels},
              onSelectionChanged: (value) =>
                  setState(() => _channels = value.single),
            ),
            if (!_channels && widget.canEdit)
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Новый пост'),
              ),
          ],
        ),
        Expanded(
          child: _channels
              ? ListView(
                  children: [
                    for (final channel in ContentChannel.values)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            channel.automatic
                                ? Icons.campaign_outlined
                                : Icons.link,
                          ),
                          title: Text(channel.title),
                          subtitle: Text(switch (channel) {
                            ContentChannel.website =>
                              'Заглушка до запуска сайта',
                            ContentChannel.yandex =>
                              'Публикация через кабинет Яндекс Бизнеса',
                            _ =>
                              _configured.contains(channel)
                                  ? 'Токен и канал сохранены'
                                  : 'Подключение не настроено',
                          }),
                          trailing: channel.automatic && widget.canConfigure
                              ? IconButton(
                                  onPressed: () => _configure(channel),
                                  tooltip: 'Настроить ${channel.title}',
                                  icon: const Icon(Icons.settings_outlined),
                                )
                              : null,
                        ),
                      ),
                  ],
                )
              : widget.drafts.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          size: 32,
                          color: theme.colorScheme.primary,
                        ),
                        Text(
                          'Публикаций пока нет',
                          style: theme.textTheme.titleLarge,
                        ),
                        const Text(
                          'Фото с закрытой сделки появятся здесь в черновике.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  children: [
                    for (final draft in widget.drafts)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () => _edit(draft),
                          leading: draft.photos.isEmpty
                              ? const Icon(Icons.notes_rounded)
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.file(
                                    File(draft.photos.first),
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    cacheWidth: 176,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.hide_image_outlined),
                                  ),
                                ),
                          title: Text(
                            draft.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            draft.results.values.any(
                                  (value) => value == 'sending',
                                )
                                ? 'Нужна проверка публикации'
                                : draft.results.values.any(
                                    (value) => value.startsWith('sent:'),
                                  )
                                ? 'Есть публикации'
                                : 'Черновик',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class WorkPhotos extends StatelessWidget {
  const WorkPhotos({
    super.key,
    required this.photos,
    this.showTitle = true,
    this.onAdd,
    this.onRemove,
  });

  final List<String> photos;
  final bool showTitle;
  final VoidCallback? onAdd;
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      if (showTitle)
        Text('Фото работы', style: Theme.of(context).textTheme.titleSmall),
      if (photos.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in photos)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(path),
                      width: 88,
                      height: 74,
                      fit: BoxFit.cover,
                      cacheWidth: 176,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 88,
                        height: 74,
                        child: Icon(Icons.hide_image_outlined),
                      ),
                    ),
                  ),
                  if (onRemove case final remove?)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        onPressed: () => remove(path),
                        tooltip: 'Убрать фото',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.close, size: 15),
                      ),
                    ),
                ],
              ),
          ],
        ),
      if (onAdd != null && photos.length < 10)
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: const Text('Добавить фото'),
        ),
    ],
  );
}

class _ContentComposer extends StatefulWidget {
  const _ContentComposer({
    required this.workspace,
    required this.draft,
    required this.configured,
  });

  final ContentWorkspace workspace;
  final ContentDraft draft;
  final Set<ContentChannel> configured;

  @override
  State<_ContentComposer> createState() => _ContentComposerState();
}

class _ContentComposerState extends State<_ContentComposer> {
  late ContentDraft _draft = widget.draft;
  late final _title = TextEditingController(text: _draft.title);
  late final _text = TextEditingController(text: _draft.text);
  late final _selected = widget.configured
      .where((channel) => !_blocked(channel))
      .toSet();
  bool _busy = false;
  String? _error;

  bool _blocked(ContentChannel channel) {
    final status = _draft.results[channel.name] ?? '';
    return status.startsWith('sent:') || status == 'sending';
  }

  bool get _editable => widget.workspace.canEdit && !_draft.locked && !_busy;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ContentPublishException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Не удалось выполнить действие. Проверьте соединение и попробуйте снова.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      throw const ContentPublishException('Введите название поста.');
    }
    final updated = _draft.copyWith(
      title: _title.text.trim(),
      text: _text.text.trim(),
    );
    await widget.workspace.onSave(updated);
    if (mounted) setState(() => _draft = updated);
  }

  Future<void> _status(ContentChannel channel, String result) async {
    final updated = _draft.copyWith(
      results: {..._draft.results, channel.name: result},
    );
    await widget.workspace.onSave(updated);
    if (mounted) setState(() => _draft = updated);
  }

  Future<void> _publish() async {
    if (_text.text.trim().isEmpty || _draft.photos.isEmpty) {
      throw const ContentPublishException(
        'Добавьте текст поста и хотя бы одно фото.',
      );
    }
    if (!await Future.wait(
      _draft.photos.map((path) => File(path).exists()),
    ).then((files) => files.every((exists) => exists))) {
      throw const ContentPublishException(
        'Одно из фото недоступно на этом устройстве.',
      );
    }
    await _save();
    if (!mounted) return;
    final channels = _selected.where((channel) => !_blocked(channel)).toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('Опубликовать пост?'),
        content: Text(channels.map((channel) => channel.title).join(', ')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Опубликовать'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final channel in channels) {
      await _status(channel, 'sending');
      String result;
      try {
        result = 'sent:${await widget.workspace.onPublish(channel, _draft)}';
      } on ContentPublishException catch (error) {
        result = 'error:${error.message}';
      } catch (_) {
        // A timeout can occur after acceptance. Keep the pending marker to
        // avoid resubmitting until someone checks the channel.
        continue;
      }
      await _status(channel, result);
      if (mounted) setState(() => _selected.remove(channel));
    }
  }

  Future<void> _manualYandex() async {
    await _save();
    await Clipboard.setData(ClipboardData(text: _draft.text));
    if (!mounted) return;
    final status = await showDialog<String>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: const Text('Публикация в Яндекс Бизнесе'),
        content: const Text(
          'Текст скопирован. Откройте кабинет, вставьте его и добавьте фото работы.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Назад'),
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.https('business.yandex.ru'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Открыть кабинет'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'sent:manual'),
            child: const Text('Уже опубликовано'),
          ),
        ],
      ),
    );
    if (status != null) await _status(ContentChannel.yandex, status);
  }

  Future<void> _exportPhotos() async {
    final directory = await getDirectoryPath();
    if (directory == null) return;
    for (final path in _draft.photos) {
      final file = File(path);
      final name = file.uri.pathSegments.last;
      await file.copy('$directory${Platform.pathSeparator}$name');
    }
  }

  Future<void> _resolve(ContentChannel channel) async {
    final status = await showDialog<String>(
      context: context,
      builder: (context) => DashboardAlertDialog(
        title: Text('Проверьте пост в ${channel.title}'),
        content: const Text(
          'Во время отправки результат не подтвердился. Проверьте канал перед повторной публикацией.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Назад'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Поста нет'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'sent:manual'),
            child: const Text('Пост опубликован'),
          ),
        ],
      ),
    );
    if (status != null) await _status(channel, status);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: DashboardAlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        title: const Text('Пост о работе'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                TextField(
                  controller: _title,
                  readOnly: !_editable,
                  decoration: const InputDecoration(
                    labelText: 'Название черновика',
                  ),
                ),
                TextField(
                  controller: _text,
                  readOnly: !_editable,
                  minLines: 3,
                  maxLines: 9,
                  decoration: const InputDecoration(labelText: 'Текст поста'),
                ),
                WorkPhotos(
                  photos: _draft.photos,
                  onAdd: !_editable
                      ? null
                      : () => _run(() async {
                          final photos = await widget.workspace.onPickPhotos(
                            10 - _draft.photos.length,
                          );
                          if (mounted) {
                            setState(
                              () => _draft = _draft.copyWith(
                                photos: [..._draft.photos, ...photos],
                              ),
                            );
                          }
                        }),
                  onRemove: !_editable
                      ? null
                      : (path) => setState(
                          () => _draft = _draft.copyWith(
                            photos: _draft.photos
                                .where((photo) => photo != path)
                                .toList(),
                          ),
                        ),
                ),
                if (_draft.photos.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy ? null : () => _run(_exportPhotos),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Сохранить фото в папку'),
                    ),
                  ),
                const Divider(height: 1),
                Text('Площадки', style: Theme.of(context).textTheme.titleSmall),
                for (final channel in ContentChannel.values)
                  _channelRow(channel),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(error, style: TextStyle(color: colors.error)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          if (_busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
          if (_editable)
            OutlinedButton(
              onPressed: () => _run(() async {
                await _save();
                if (context.mounted) Navigator.pop(context);
              }),
              child: const Text('Сохранить черновик'),
            ),
          if (widget.workspace.canEdit)
            FilledButton(
              onPressed:
                  _busy || !_selected.any((channel) => !_blocked(channel))
                  ? null
                  : () => _run(_publish),
              child: const Text('Опубликовать'),
            ),
        ],
      ),
    );
  }

  Widget _channelRow(ContentChannel channel) {
    final status = _draft.results[channel.name] ?? '';
    final sent = status.startsWith('sent:');
    if (!channel.automatic ||
        sent ||
        status == 'sending' ||
        !widget.configured.contains(channel)) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(sent ? Icons.check_circle_outline : Icons.link, size: 19),
        title: Text(channel.title),
        subtitle: Text(
          sent
              ? 'Опубликовано'
              : status == 'sending'
              ? 'Проверьте результат перед повтором'
              : channel == ContentChannel.website
              ? 'Сайт ещё не подключён'
              : channel == ContentChannel.yandex
              ? 'Ручная публикация'
              : 'Требуется подключение',
        ),
        trailing: !widget.workspace.canEdit || _busy || sent
            ? null
            : status == 'sending'
            ? IconButton(
                tooltip: 'Проверить публикацию',
                onPressed: () => _run(() => _resolve(channel)),
                icon: const Icon(Icons.fact_check_outlined),
              )
            : channel == ContentChannel.yandex
            ? TextButton(
                onPressed: () => _run(_manualYandex),
                child: const Text('Подготовить'),
              )
            : null,
      );
    }
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(channel.title),
      subtitle: status.startsWith('error:') ? Text(status.substring(6)) : null,
      value: _selected.contains(channel),
      onChanged: !widget.workspace.canEdit || _busy
          ? null
          : (selected) => setState(() {
              if (selected == true) {
                _selected.add(channel);
              } else {
                _selected.remove(channel);
              }
            }),
    );
  }
}
