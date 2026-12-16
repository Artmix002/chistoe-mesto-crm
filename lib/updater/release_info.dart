import 'dart:convert';

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.build,
    required this.packages,
    required this.notes,
  });
  final String version;
  final int build;
  final Map<String, ReleasePackage> packages;
  final String notes;

  factory ReleaseInfo.parse(String source) {
    final data = jsonDecode(source);
    if (data is! Map ||
        data['version'] is! String ||
        data['build'] is! int ||
        (data['build'] as int) < 1 ||
        data['packages'] is! Map) {
      throw const FormatException('Некорректное описание версии');
    }
    final packages = <String, ReleasePackage>{};
    for (final entry in (data['packages'] as Map).entries) {
      if (entry.key is! String || entry.value is! Map)
        throw const FormatException('Некорректный пакет');
      final value = entry.value as Map;
      final uri = Uri.tryParse('${value['url'] ?? ''}');
      final hash = '${value['sha256'] ?? ''}'.toLowerCase();
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
        throw const FormatException(
          'Некорректная ссылка или контрольная сумма',
        );
      }
      packages[entry.key as String] = ReleasePackage(uri, hash);
    }
    return ReleaseInfo(
      version: data['version'] as String,
      build: data['build'] as int,
      packages: packages,
      notes: '${data['notes'] ?? ''}',
    );
  }
}

class ReleasePackage {
  const ReleasePackage(this.url, this.sha256);
  final Uri url;
  final String sha256;
}
