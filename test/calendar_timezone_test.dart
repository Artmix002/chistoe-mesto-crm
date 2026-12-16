import 'package:crm/calendar_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Moscow wall time survives serialization on any host timezone', () {
    final wallTime = DateTime(2026, 12, 16, 10, 15);
    final encoded = moscowIso(wallTime);
    expect(encoded, endsWith('+03:00'));
    expect(googleToMoscow(encoded, DateTime(2000)), wallTime);
    expect(googleToMoscow('2026-12-16T07:15:00Z', DateTime(2000)), wallTime);
    expect(googleToMoscow('2026-12-16T10:15:00', DateTime(2000)), wallTime);
  });
}
