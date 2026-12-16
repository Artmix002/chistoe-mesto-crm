import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

enum ContentChannel {
  vk('ВКонтакте', 'ID сообщества', true),
  instagram('Instagram', 'ID профессионального аккаунта', true),
  yandex('Яндекс Карты', '', false),
  telegram('Telegram', '@канал или ID чата', true),
  max('MAX', 'ID канала', true),
  website('Сайт', '', false);

  const ContentChannel(this.title, this.destinationLabel, this.automatic);
  final String title;
  final String destinationLabel;
  final bool automatic;
}

typedef ContentConnection = ({String destination, String token});

class ContentPublishException implements Exception {
  const ContentPublishException(this.message);
  final String message;
}

class ContentPublisher {
  ContentPublisher(this._http, {required this.exposePhoto});

  final http.Client _http;
  final Future<Uri> Function(File file) exposePhoto;

  Future<String> publish(
    ContentChannel channel,
    ContentConnection connection,
    String text,
    List<File> photos,
  ) async {
    if (text.trim().isEmpty || photos.isEmpty || photos.length > 10) {
      throw const ContentPublishException(
        'Для поста нужен текст и от одного до десяти фото.',
      );
    }
    return switch (channel) {
      ContentChannel.telegram => _telegram(connection, text, photos),
      ContentChannel.vk => _vk(connection, text, photos),
      ContentChannel.max => _max(connection, text, photos),
      ContentChannel.instagram => _instagram(connection, text, photos),
      _ => throw const ContentPublishException(
        'Для этой площадки автоматическая публикация недоступна',
      ),
    };
  }

  Future<Map<String, dynamic>> _read(Future<http.Response> request) async {
    final response = await request.timeout(const Duration(seconds: 45));
    if (response.statusCode >= 500) {
      throw StateError('Publication result not confirmed');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map<String, dynamic> ||
        decoded['ok'] == false ||
        decoded.containsKey('error') ||
        decoded.containsKey('error_code')) {
      throw const ContentPublishException(
        'Площадка отклонила запрос. Проверьте доступ бота или токена и параметры поста.',
      );
    }
    return decoded;
  }

  String _receipt(Object? value) {
    final id = value?.toString();
    if (id == null || id.trim().isEmpty) {
      throw StateError('Missing publication receipt');
    }
    return id;
  }

  Future<Map<String, dynamic>> _json(
    Uri url,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
  }) => _read(
    _http.post(
      url,
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ),
  );

  Future<Map<String, dynamic>> _upload(
    Uri uri,
    String field,
    File file, {
    Map<String, String> fields = const {},
  }) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ContentPublishException(
        'Площадка не вернула защищённый адрес загрузки.',
      );
    }
    final request = http.MultipartRequest('POST', uri)
      ..fields.addAll(fields)
      ..files.add(await http.MultipartFile.fromPath(field, file.path));
    return _read(_http.send(request).then(http.Response.fromStream));
  }

  Future<String> _telegram(
    ContentConnection connection,
    String text,
    List<File> photos,
  ) async {
    if (text.runes.length > 1024) {
      throw const ContentPublishException(
        'Telegram принимает до 1024 символов в подписи к фото.',
      );
    }
    Uri url(String action) =>
        Uri.https('api.telegram.org', '/bot${connection.token}/$action');
    if (photos.length == 1) {
      final result = await _upload(
        url('sendPhoto'),
        'photo',
        photos.single,
        fields: {'chat_id': connection.destination, 'caption': text},
      );
      return _receipt((result['result'] as Map)['message_id']);
    }
    final request = http.MultipartRequest('POST', url('sendMediaGroup'));
    request.fields['chat_id'] = connection.destination;
    request.fields['media'] = jsonEncode([
      for (final (index, _) in photos.indexed)
        {
          'type': 'photo',
          'media': 'attach://photo$index',
          if (index == 0) 'caption': text,
        },
    ]);
    for (final (index, file) in photos.indexed) {
      request.files.add(
        await http.MultipartFile.fromPath('photo$index', file.path),
      );
    }
    final result = await _read(
      _http.send(request).then(http.Response.fromStream),
    );
    return (result['result'] as List)
        .map((item) => _receipt(item['message_id']))
        .join(', ');
  }

  Future<String> _vk(
    ContentConnection connection,
    String caption,
    List<File> photos,
  ) async {
    final id = int.tryParse(connection.destination)?.abs();
    if (id == null || id == 0) {
      throw const ContentPublishException(
        'Для ВКонтакте нужен числовой ID сообщества.',
      );
    }
    Future<dynamic> call(String method, Map<String, String> fields) async =>
        (await _read(
          _http.post(
            Uri.https('api.vk.com', '/method/$method'),
            body: {...fields, 'access_token': connection.token, 'v': '5.199'},
          ),
        ))['response'];
    final attachments = <String>[];
    for (final file in photos) {
      final server =
          await call('photos.getWallUploadServer', {'group_id': '$id'}) as Map;
      final uploaded = await _upload(
        Uri.parse(server['upload_url'] as String),
        'photo',
        file,
      );
      final saved =
          await call('photos.saveWallPhoto', {
                'group_id': '$id',
                for (final key in ['server', 'photo', 'hash'])
                  key: uploaded[key].toString(),
              })
              as List;
      final image = saved.single as Map;
      attachments.add('photo${image['owner_id']}_${image['id']}');
    }
    final result =
        await call('wall.post', {
              'owner_id': '-$id',
              'from_group': '1',
              'message': caption,
              'attachments': attachments.join(','),
            })
            as Map;
    return _receipt(result['post_id']);
  }

  Future<String> _max(
    ContentConnection connection,
    String text,
    List<File> photos,
  ) async {
    if (int.tryParse(connection.destination) == null) {
      throw const ContentPublishException('Для MAX нужен числовой ID канала.');
    }
    if (text.runes.length > 4000) {
      throw const ContentPublishException(
        'MAX принимает до 4000 символов в сообщении.',
      );
    }
    final headers = {'Authorization': connection.token};
    var host = 'platform-api2.max.ru';
    try {
      await _read(_http.get(Uri.https(host, '/me'), headers: headers));
    } on HandshakeException {
      // The current endpoint can require a regional trust root. Probe the
      // fallback before uploading anything and keep normal TLS verification.
      host = 'platform-api.max.ru';
      await _read(_http.get(Uri.https(host, '/me'), headers: headers));
    } on http.ClientException catch (error) {
      // IOClient can wrap a failed TLS handshake rather than forward it.
      if (!error.message.toLowerCase().contains('certificate_verify_failed')) {
        rethrow;
      }
      host = 'platform-api.max.ru';
      await _read(_http.get(Uri.https(host, '/me'), headers: headers));
    }
    Uri api(String path, Map<String, String> query) =>
        Uri.https(host, path, query);
    final attachments = <Map<String, dynamic>>[];
    for (final file in photos) {
      final upload = await _read(
        _http.post(api('/uploads', {'type': 'image'}), headers: headers),
      );
      final result = await _upload(
        Uri.parse(upload['url'] as String),
        'data',
        file,
      );
      final variants = result['photos'] as Map?;
      final tokens =
          variants?.values
              .whereType<Map>()
              .map((item) => item['token'])
              .whereType<String>() ??
          const [];
      final token = tokens.firstOrNull ?? result['token'] ?? upload['token'];
      if (token is! String || token.isEmpty) {
        throw const ContentPublishException(
          'MAX не вернул токен загруженного фото.',
        );
      }
      attachments.add({
        'type': 'image',
        'payload': {'token': token},
      });
    }
    final response = await _json(
      api('/messages', {'chat_id': connection.destination}),
      {'text': text, 'attachments': attachments},
      headers: headers,
    );
    return _receipt((response['message'] as Map)['body']['mid']);
  }

  Future<String> _instagram(
    ContentConnection connection,
    String text,
    List<File> photos,
  ) async {
    if (!RegExp(r'^\d+$').hasMatch(connection.destination) ||
        text.runes.length > 2200) {
      throw const ContentPublishException(
        'Instagram требует числовой ID аккаунта и подпись до 2200 символов.',
      );
    }
    final headers = {'Authorization': 'Bearer ${connection.token}'};
    Future<String> call(String action, Map<String, dynamic> body) async {
      final response = await _json(
        Uri.https(
          'graph.instagram.com',
          '/v24.0/${connection.destination}/$action',
        ),
        body,
        headers: headers,
      );
      final id = response['id']?.toString();
      if (id == null || id.isEmpty) {
        throw const ContentPublishException(
          'Instagram не вернул ID публикации.',
        );
      }
      return id;
    }

    Future<void> waitUntilReady(String id) async {
      for (var attempt = 0; attempt < 8; attempt++) {
        final response = await _read(
          _http.get(
            Uri.https('graph.instagram.com', '/v24.0/$id', {
              'fields': 'status_code',
            }),
            headers: headers,
          ),
        );
        switch (response['status_code']) {
          case 'FINISHED':
            return;
          case 'IN_PROGRESS':
            await Future<void>.delayed(const Duration(seconds: 3));
          default:
            throw const ContentPublishException(
              'Instagram не принял формат фото или подпись.',
            );
        }
      }
      throw const ContentPublishException(
        'Instagram ещё обрабатывает фото. Повторите попытку позже.',
      );
    }

    final children = <String>[];
    for (final file in photos) {
      final uri = await exposePhoto(file);
      if (uri.scheme != 'https') {
        throw const ContentPublishException(
          'Instagram требует публичный HTTPS-адрес фото.',
        );
      }
      final id = await call('media', {
        'image_url': uri.toString(),
        if (photos.length == 1) 'caption': text else 'is_carousel_item': true,
      });
      await waitUntilReady(id);
      children.add(id);
    }
    final id = children.length == 1
        ? children.single
        : await call('media', {
            'media_type': 'CAROUSEL',
            'children': children.join(','),
            'caption': text,
          });
    if (children.length > 1) await waitUntilReady(id);
    return call('media_publish', {'creation_id': id});
  }
}
