import 'package:crm/deal_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Archive corrections replace the original without duplicating revenue',
    () {
      final original = List.filled(22, '')
        ..[21] = 'archive-1'
        ..[5] = '100';
      final correction = List<String>.from(original)..[5] = '150';
      final independent = List.filled(22, '')..[21] = 'manual-1';
      final merged = mergeDealRows([original], [correction, independent]);
      expect(merged, [correction, independent]);
      expect(original[5], '100');
    },
  );
}
