/// Listing IDs identify imports; URL spelling and tracking parameters do not.
String avitoListingId(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      !(uri.host == 'avito.ru' || uri.host.endsWith('.avito.ru')))
    return '';
  return RegExp(r'(?:_|/)(\d{6,})/?$').firstMatch(uri.path)?.group(1) ?? '';
}

({List<String> urls, int repeated, int existing, int invalid})
prepareAvitoImports(String text, Iterable<String> existingIds) {
  final known = existingIds.where((id) => id.isNotEmpty).toSet();
  final seen = <String>{};
  final urls = <String>[];
  var repeated = 0, existing = 0, invalid = 0;
  for (final match in RegExp(r'https?://[^\s,;<>]+').allMatches(text)) {
    final value = match.group(0)!.replaceFirst(RegExp(r'[)\].]+$'), '');
    final id = avitoListingId(value);
    if (id.isEmpty) {
      invalid++;
      continue;
    }
    if (!seen.add(id)) {
      repeated++;
      continue;
    }
    if (known.contains(id)) {
      existing++;
      continue;
    }
    urls.add(value);
  }
  return (urls: urls, repeated: repeated, existing: existing, invalid: invalid);
}
