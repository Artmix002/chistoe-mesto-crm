import 'dart:convert';

/// A snapshot of a profile's identity and share when a deal was saved.
class PerformerShare {
  const PerformerShare(this.id, this.name, this.amount);
  final String id;
  final String name;
  final double amount;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'amount': amount};
}

List<PerformerShare> readPerformerShares(List<String> row) {
  if (row.length <= 22 || row[22].isEmpty) return const [];
  try {
    final data = jsonDecode(row[22]);
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map &&
            item['id'] is String &&
            item['name'] is String &&
            item['amount'] is num)
          PerformerShare(
            item['id'] as String,
            item['name'] as String,
            (item['amount'] as num).toDouble(),
          ),
    ];
  } on FormatException {
    return const [];
  }
}

List<PerformerShare> splitPerformerShares(
  List<({String id, String name})> profiles,
  double payout, {
  List<double>? weights,
}) {
  if (profiles.isEmpty) return const [];
  if (!payout.isFinite || payout < 0) {
    throw ArgumentError.value(payout, 'payout');
  }
  final validWeights =
      weights != null &&
      weights.length == profiles.length &&
      weights.every((weight) => weight.isFinite && weight >= 0) &&
      weights.any((weight) => weight > 0);
  final totalWeight = validWeights
      ? weights.fold<double>(0, (sum, weight) => sum + weight)
      : profiles.length.toDouble();
  final shares = <PerformerShare>[];
  var cumulativeWeight = 0.0;
  var allocated = 0.0;
  for (var i = 0; i < profiles.length; i++) {
    cumulativeWeight += validWeights ? weights[i] : 1;
    final target = i == profiles.length - 1
        ? payout
        : (payout * cumulativeWeight / totalWeight * 100).round() / 100;
    final amount = target - allocated;
    shares.add(PerformerShare(profiles[i].id, profiles[i].name, amount));
    allocated = target;
  }
  return shares;
}

void writePerformerShares(List<String> row, List<PerformerShare> shares) {
  if (row.length < 23) row.addAll(List.filled(23 - row.length, ''));
  row[22] = jsonEncode(shares.map((share) => share.toJson()).toList());
}
