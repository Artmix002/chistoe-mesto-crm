import 'dart:convert';
import 'dart:io';

import 'package:crm/content_publish.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'publishes the same text and photo through each supported adapter',
    () async {
      final folder = Directory.systemTemp.createTempSync(
        'crm-content-publish-',
      );
      addTearDown(() => folder.deleteSync(recursive: true));
      final photo = File('${folder.path}/work.jpg')
        ..writeAsBytesSync([255, 216, 255]);
      const caption = 'Готовая работа';
      final seen = <String>[];
      http.Response payload(Map<String, dynamic> body) =>
          http.Response(jsonEncode(body), 200);
      final client = MockClient((req) async {
        final path = req.url.path;
        seen.add(path);
        if (path.endsWith('sendPhoto')) {
          expect(
            utf8.decode(req.bodyBytes, allowMalformed: true),
            contains(caption),
          );
          return payload({
            'ok': true,
            'result': {'message_id': 11},
          });
        }
        if (path.endsWith('sendMediaGroup')) {
          expect(
            utf8.decode(req.bodyBytes, allowMalformed: true),
            contains('attach://photo1'),
          );
          expect(
            utf8.decode(req.bodyBytes, allowMalformed: true),
            contains(caption),
          );
          return payload({
            'ok': true,
            'result': [
              {'message_id': 11},
              {'message_id': 12},
            ],
          });
        }
        if (path.endsWith('wall.post')) {
          expect(req.bodyFields['message'], caption);
          expect(req.bodyFields['attachments'], 'photo-10_42');
          return payload({
            'response': {'post_id': 13},
          });
        }
        if (path.endsWith('photos.getWallUploadServer')) {
          return payload({
            'response': {'upload_url': 'https://upload.example.test/vk-photo'},
          });
        }
        if (path.endsWith('vk-photo')) {
          return payload({'server': 10, 'hash': 'fixture', 'photo': '[]'});
        }
        if (path.endsWith('photos.saveWallPhoto')) {
          return payload({
            'response': [
              {'owner_id': -10, 'id': 42},
            ],
          });
        }
        if (path == '/me') {
          if (req.url.host == 'platform-api2.max.ru') {
            throw const HandshakeException(
              'Certificate unavailable in fixture',
            );
          }
          return payload({'name': 'Mock bot'});
        }
        if (path.endsWith('/uploads')) {
          expect(req.url.host, 'platform-api.max.ru');
          return payload({'url': 'https://upload.example.test/max-photo'});
        }
        if (path.endsWith('max-photo')) {
          return payload({
            'photos': {
              'photo': {'token': 'image-fixture'},
            },
          });
        }
        if (path.endsWith('/messages')) {
          final body = jsonDecode(req.body);
          expect(body['text'], caption);
          expect(body['attachments'][0]['payload']['token'], 'image-fixture');
          return payload({
            'message': {
              'body': {'mid': '15'},
            },
          });
        }
        if (path.endsWith('/media')) {
          final body = jsonDecode(req.body);
          expect(body['caption'], caption);
          expect(body['image_url'], 'https://media.example.test/photo.jpg');
          return payload({'id': 'container'});
        }
        if (path.endsWith('/container')) {
          return payload({'status_code': 'FINISHED'});
        }
        if (path.endsWith('/media_publish')) {
          expect(jsonDecode(req.body)['creation_id'], 'container');
          return payload({'id': '16'});
        }
        fail('Unexpected API request: $path');
      });
      final publisher = ContentPublisher(
        client,
        exposePhoto: (_) async =>
            Uri.parse('https://media.example.test/photo.jpg'),
      );
      const connection = (destination: '10', token: 'test-token');

      expect(
        await publisher.publish(ContentChannel.telegram, connection, caption, [
          photo,
        ]),
        '11',
      );
      expect(
        await publisher.publish(ContentChannel.telegram, connection, caption, [
          photo,
          photo,
        ]),
        '11, 12',
      );
      expect(
        await publisher.publish(ContentChannel.vk, connection, caption, [
          photo,
        ]),
        '13',
      );
      expect(
        await publisher.publish(ContentChannel.max, connection, caption, [
          photo,
        ]),
        '15',
      );
      expect(
        await publisher.publish(ContentChannel.instagram, connection, caption, [
          photo,
        ]),
        '16',
      );
      expect(seen, hasLength(14));
    },
  );

  test('website placeholder and Yandex never send an API request', () async {
    final client = MockClient((_) async => fail('Unexpected API request'));
    final publisher = ContentPublisher(
      client,
      exposePhoto: (_) async => fail('Unexpected upload'),
    );
    for (final channel in [ContentChannel.yandex, ContentChannel.website]) {
      await expectLater(
        publisher.publish(
          channel,
          (destination: '', token: ''),
          'Post',
          [File('unused.jpg')],
        ),
        throwsA(isA<ContentPublishException>()),
      );
    }
  });
}
