// ignore_for_file: invalid_use_of_protected_member
part of 'main.dart';

extension _DashboardContent on _DashboardState {
  void _loadContentDrafts() {
    try {
      final stored =
          jsonDecode(prefs.getString('crm_content_drafts') ?? '[]') as List;
      contentDrafts
        ..clear()
        ..addAll(
          stored.whereType<Map<String, dynamic>>().map(ContentDraft.fromJson),
        );
    } catch (_) {
      contentDrafts.clear();
    }
  }

  Future<void> _saveContentDraft(ContentDraft draft) async {
    final updated = [
      draft,
      ...contentDrafts.where((item) => item.id != draft.id),
    ];
    if (!await prefs.setString(
      'crm_content_drafts',
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    )) {
      throw const ContentPublishException(
        'Не удалось сохранить черновик на устройстве.',
      );
    }
    contentDrafts
      ..clear()
      ..addAll(updated);
    if (mounted) setState(() {});
  }

  Future<void> _removeNewWorkDraft(String id) async {
    final updated = contentDrafts.where((draft) => draft.id != id).toList();
    if (await prefs.setString(
      'crm_content_drafts',
      jsonEncode(updated.map((draft) => draft.toJson()).toList()),
    )) {
      contentDrafts
        ..clear()
        ..addAll(updated);
      if (mounted) setState(() {});
    }
  }

  Future<List<String>> _selectContentPhotos(int remaining) async {
    if (remaining <= 0) return const [];
    final files = await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Фото',
          extensions: ['jpg', 'jpeg', 'png'],
          uniformTypeIdentifiers: ['public.jpeg', 'public.png'],
        ),
      ],
    );
    if (files.isEmpty) return const [];
    final selected = <String>[];
    final directory = Directory(
      '${(await getApplicationSupportDirectory()).path}/content-photos',
    );
    await directory.create(recursive: true);
    for (final (index, file) in files.take(remaining).indexed) {
      final extension = file.name.split('.').last.toLowerCase();
      if (!{'jpg', 'jpeg', 'png'}.contains(extension) ||
          await file.length() > 8 * 1024 * 1024) {
        throw const ContentPublishException(
          'Выберите фотографии JPEG или PNG размером до 8 МБ.',
        );
      }
      final bytes = await file.readAsBytes();
      final jpeg =
          bytes.length >= 3 &&
          bytes[0] == 255 &&
          bytes[1] == 216 &&
          bytes[2] == 255;
      const pngHeader = [137, 80, 78, 71, 13, 10, 26, 10];
      final png =
          bytes.length >= 8 &&
          List.generate(8, (i) => bytes[i]).join(',') == pngHeader.join(',');
      if (!jpeg && !png) {
        throw const ContentPublishException('Не удалось прочитать фотографию.');
      }
      final target =
          '${directory.path}/work-${DateTime.now().microsecondsSinceEpoch}-$index.${jpeg ? 'jpg' : 'png'}';
      await File(target).writeAsBytes(bytes, flush: true);
      selected.add(target);
    }
    return selected;
  }

  Future<void> _createWorkContent(
    String id,
    String work,
    String vehicle,
    List<String> photos,
  ) async {
    if (contentDrafts.any((draft) => draft.id == id)) return;
    await _saveContentDraft(
      ContentDraft(
        id: id,
        title: [
          work,
          vehicle,
        ].where((value) => value.trim().isNotEmpty).join(' · '),
        photos: photos,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<ContentConnection> _contentConnection(ContentChannel channel) async {
    final encoded = await const SecretStore().read(
      'content_channel_${channel.name}',
    );
    if (encoded == null || encoded.isEmpty) return (destination: '', token: '');
    final data = jsonDecode(encoded) as Map;
    return (
      destination: data['destination'] as String,
      token: data['token'] as String,
    );
  }

  Future<void> _saveContentConnection(
    ContentChannel channel,
    ContentConnection connection,
  ) async {
    if (!canManageIntegrations) return;
    await const SecretStore().write(
      'content_channel_${channel.name}',
      jsonEncode({
        'destination': connection.destination,
        'token': connection.token,
      }),
    );
  }

  Future<String> _publishContent(
    ContentChannel channel,
    ContentDraft draft,
  ) async {
    if (!_canEdit('deals')) {
      throw const ContentPublishException('Нет права публиковать контент.');
    }
    final connection = await _contentConnection(channel);
    if (connection.destination.isEmpty || connection.token.isEmpty) {
      throw const ContentPublishException(
        'Сначала настройте подключение в разделе «Каналы».',
      );
    }
    final client = http.Client();
    try {
      return await ContentPublisher(
        client,
        exposePhoto: (file) async {
          final session = _session;
          final service = _authService;
          if (service == null || session == null) {
            throw const ContentPublishException(
              'Для загрузки фото требуется подключение к серверу CRM.',
            );
          }
          try {
            return await service.uploadContentPhoto(
              session.token,
              await file.readAsBytes(),
            );
          } on CrmAuthException {
            throw const ContentPublishException(
              'Сервер CRM пока не выдаёт ссылки на фото для Instagram.',
            );
          }
        },
      ).publish(
        channel,
        connection,
        draft.text,
        draft.photos.map(File.new).toList(),
      );
    } finally {
      client.close();
    }
  }

  Widget _contentWorkspace() => ContentWorkspace(
    drafts: contentDrafts.toList(),
    canEdit: _canEdit('deals'),
    canConfigure: canManageIntegrations,
    onSave: _saveContentDraft,
    onPickPhotos: _selectContentPhotos,
    onReadConnection: _contentConnection,
    onSaveConnection: _saveContentConnection,
    onPublish: _publishContent,
  );
}
