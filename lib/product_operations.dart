import 'dart:convert';
import 'models.dart';

Map<String, dynamic> _snapshot(Product p) => p.toJson()
  ..remove('operations')
  ..remove('updatedAt');
String _signature(Map? row) {
  if (row == null) return 'null';
  final copy = Map<String, dynamic>.from(row)
    ..remove('avitoStatsAt')
    ..remove('avitoViews')
    ..remove('avitoContacts')
    ..remove('avitoFavorites');
  return jsonEncode(copy);
}

List<Map<String, dynamic>> captureProductState(List<Product> products) =>
    jsonDecode(
      jsonEncode(products.map(_snapshot).toList()),
    ).cast<Map<String, dynamic>>();

List<Map<String, dynamic>> productOperations(Iterable<Product> products) {
  final records = <String, Map<String, dynamic>>{};
  for (final p in products) {
    for (final op in p.operations) {
      final id = '${op['id']}';
      if (records[id]?['undoneAt'] == null) records[id] = op;
    }
  }
  return records.values.toList()
    ..sort((a, b) => '${b['at']}'.compareTo('${a['at']}'));
}

/// Persist one transaction on a surviving affected row. Snapshots have no
/// nested journal, so storage grows linearly rather than recursively.
void recordProductOperation(
  List<Product> products,
  List<Map<String, dynamic>> before,
  String label,
) {
  final old = {for (final row in before) '${row['id']}': row};
  final after = {for (final p in products) p.id: _snapshot(p)};
  final ids = {
    ...old.keys,
    ...after.keys,
  }.where((id) => _signature(old[id]) != _signature(after[id])).toSet();
  if (ids.isEmpty) return;
  final owner = products.where((p) => ids.contains(p.id)).firstOrNull;
  if (owner == null) return;
  final at = DateTime.now();
  final entry = <String, dynamic>{
    'id': 'operation-${at.microsecondsSinceEpoch}',
    'at': at.toIso8601String(),
    'label': label,
    'sku': owner.sku,
    'deliveryId': owner.deliveryId,
    'before': [
      for (final id in ids)
        if (old[id] != null) old[id],
    ],
    'after': [
      for (final id in ids)
        if (after[id] != null) after[id],
    ],
  };
  owner.operations = [...owner.operations, entry];
}

String? productUndoBlock(List<Product> products, Map<String, dynamic> op) {
  if (op['undoneAt'] != null) return 'Операция уже отменена';
  if (op['before'] is! List || op['after'] is! List)
    return 'Нет снимка для отмены';
  final before = (op['before'] as List).whereType<Map>();
  final after = (op['after'] as List).whereType<Map>();
  if (before.isEmpty) return 'Нет снимка до операции';
  final ids = {
    ...before.map((r) => '${r['id']}'),
    ...after.map((r) => '${r['id']}'),
  };
  if (ids.isEmpty) return 'Нет снимка для отмены';
  for (final id in ids) {
    final expected = after.where((r) => '${r['id']}' == id).firstOrNull;
    final current = products.where((p) => p.id == id).firstOrNull;
    if (expected == null
        ? current != null
        : current == null ||
              _signature(_snapshot(current)) != _signature(expected)) {
      return 'После операции товар изменился. Сначала отмените более поздние операции или выполните сверку.';
    }
  }
  return null;
}

void undoProductOperation(List<Product> products, Map<String, dynamic> op) {
  final blocked = productUndoBlock(products, op);
  if (blocked != null) throw StateError(blocked);
  final before = (op['before'] as List).whereType<Map>().toList();
  final after = (op['after'] as List).whereType<Map>().toList();
  final ids = {
    ...before.map((r) => '${r['id']}'),
    ...after.map((r) => '${r['id']}'),
  };
  final journal = productOperations(products.where((p) => ids.contains(p.id)));
  final updated = [
    for (final e in journal)
      if (e['id'] == op['id'])
        {...e, 'undoneAt': DateTime.now().toIso8601String()}
      else
        e,
  ];
  final current = {for (final p in products) p.id: p};
  products.removeWhere((p) => ids.contains(p.id));
  final restored = [
    for (final r in before)
      Product.fromJson({
        ...Map<String, dynamic>.from(r),
        if (current['${r['id']}'] case final existing?) ...{
          'avitoStatsAt': existing.avitoStatsAt,
          'avitoViews': existing.avitoViews,
          'avitoContacts': existing.avitoContacts,
          'avitoFavorites': existing.avitoFavorites,
        },
      })..updatedAt = DateTime.now().millisecondsSinceEpoch,
  ];
  if (restored.isEmpty)
    throw StateError('Отмена добавления товара не поддерживается');
  restored.first.operations = updated;
  products.addAll(restored);
}
