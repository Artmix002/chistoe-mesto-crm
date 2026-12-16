import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'release_info.dart';

const _definedBuild = int.fromEnvironment('CRM_BUILD_NUMBER');
const _definedVersion = String.fromEnvironment('CRM_BUILD_VERSION');
int _installedBuild = _definedBuild;
String _installedVersion = _definedVersion;

int get currentBuild => _installedBuild;
String get currentVersion => _installedVersion;

/// Release builds supply defines. Locally built or older packages use native metadata.
Future<void> loadInstalledVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (_installedBuild == 0)
      _installedBuild = int.tryParse(info.buildNumber) ?? 0;
    if (_installedVersion.isEmpty) _installedVersion = info.version;
  } catch (_) {
    // Update checks remain available when native metadata is unavailable.
  }
}

const githubManifest =
    'https://github.com/Artmix002/chistoe-mesto-crm/releases/latest/download/crm-update.json';

class UpdateService {
  UpdateService({http.Client? client}) : client = client ?? http.Client();
  final http.Client client;

  Future<ReleaseInfo> check(Uri? server) async {
    Future<ReleaseInfo> fetch(Uri uri) async {
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200)
        throw HttpException('HTTP ${response.statusCode}');
      return ReleaseInfo.parse(utf8.decode(response.bodyBytes));
    }

    ReleaseInfo? mirror;
    if (server != null && server.scheme == 'https') {
      try {
        mirror = await fetch(server.resolve('/updates/latest/crm-update.json'));
      } catch (_) {}
    }
    final official = await fetch(Uri.parse(githubManifest));
    final platform = Platform.isWindows ? 'windows' : 'macos';
    final officialPackage = official.packages[platform];
    if (officialPackage == null ||
        officialPackage.url.host != 'github.com' ||
        !officialPackage.url.path.startsWith(
          '/Artmix002/chistoe-mesto-crm/releases/download/',
        )) {
      throw const FormatException('Некорректная ссылка выпуска GitHub');
    }
    final mirrored = mirror?.packages[platform];
    if (mirror != null &&
        mirror.build == official.build &&
        mirror.version == official.version &&
        mirrored != null &&
        mirrored.sha256 == officialPackage.sha256 &&
        (mirrored.url.host == server?.host ||
            mirrored.url.host == 'github.com'))
      return mirror;
    return official;
  }

  Future<File> download(
    ReleasePackage package,
    void Function(int, int?) progress,
  ) async {
    final dir = await getTemporaryDirectory();
    await dir.create(recursive: true);
    final file = File(
      '${dir.path}${Platform.pathSeparator}crm-update-${DateTime.now().microsecondsSinceEpoch}.zip',
    );
    final response = await client
        .send(http.Request('GET', package.url))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200)
      throw HttpException('HTTP ${response.statusCode}');
    final sink = file.openWrite();
    var sinkClosed = false;
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 45),
      )) {
        received += chunk.length;
        if (received > 1024 * 1024 * 1024)
          throw const FormatException('Архив слишком большой');
        sink.add(chunk);
        progress(received, response.contentLength);
      }
      await sink.close();
      sinkClosed = true;
      final actual = await sha256.bind(file.openRead()).first;
      if (actual.toString() != package.sha256)
        throw const FormatException('Контрольная сумма архива не совпадает');
      return file;
    } catch (_) {
      if (!sinkClosed) await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }
}
