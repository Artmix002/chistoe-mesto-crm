import 'dart:convert';
import 'package:crm/updater/release_info.dart';
import 'package:crm/updater/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  String manifest({
    String url =
        'https://github.com/Artmix002/chistoe-mesto-crm/releases/download/v42/crm.zip',
    String hash =
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  }) => jsonEncode({
    'version': '1.0.42',
    'build': 42,
    'packages': {
      'macos': {'url': url, 'sha256': hash},
      'windows': {'url': url, 'sha256': hash},
    },
    'notes': 'Исправления',
  });
  test('release parser preserves build and validates URLs and hashes', () {
    final release = ReleaseInfo.parse(manifest());
    expect(release.build, 42);
    expect(release.packages['windows']!.url.scheme, 'https');
    expect(
      () => ReleaseInfo.parse(manifest(url: 'http://example.com/x')),
      throwsFormatException,
    );
    expect(
      () => ReleaseInfo.parse(manifest(hash: 'wrong')),
      throwsFormatException,
    );
  });
  test('falls back to GitHub when CRM server has no manifest', () async {
    final requested = <String>[];
    final service = UpdateService(
      client: MockClient((request) async {
        requested.add(request.url.host);
        return request.url.host == 'crm.example.com'
            ? http.Response('missing', 404)
            : http.Response.bytes(utf8.encode(manifest()), 200);
      }),
    );
    final release = await service.check(
      Uri.parse('https://crm.example.com/sync'),
    );
    expect(release.build, 42);
    expect(requested, ['crm.example.com', 'github.com']);
    service.client.close();
  });
  test('rejects malformed server release and falls back', () async {
    final service = UpdateService(
      client: MockClient(
        (request) async => request.url.host == 'crm.example.com'
            ? http.Response.bytes(utf8.encode(manifest(hash: 'bad')), 200)
            : http.Response.bytes(utf8.encode(manifest()), 200),
      ),
    );
    expect(
      (await service.check(Uri.parse('https://crm.example.com'))).build,
      42,
    );
    service.client.close();
  });
}
