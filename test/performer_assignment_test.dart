import 'package:crm/finance.dart';
import 'package:crm/deal_logic.dart';
import 'package:crm/models.dart';
import 'package:crm/performer_assignment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Profile shares preserve identity and total after row and JSON roundtrip',
    () {
      final shares = splitPerformerShares(
        [(id: 'a', name: 'Егор'), (id: 'b', name: 'Егор')],
        1000,
        weights: [10, 30],
      );
      final row = List.filled(22, '', growable: true);
      row[9] = '1000';
      row[4] = 'Егор, Егор';
      writePerformerShares(row, shares);
      final deal = Deal.fromJson(Deal.fromRow(row).toJson());
      final report = summarizeDealPerformance([deal]);
      expect(report.byPerformer['Егор · a']!.workerPayout, 250);
      expect(report.byPerformer['Егор · b']!.workerPayout, 750);
    },
  );

  test('Legacy explicit payout remains with Egor', () {
    final deal = Deal(
      id: '1',
      date: '',
      clientId: '',
      clientName: '',
      performers: 'Егор, Артём',
      workerPayout: 4000,
      historicalEgorPayout: 3000,
    );
    final report = summarizeDealPerformance([deal]);
    expect(report.byPerformer['Егор']!.workerPayout, 3000);
    expect(report.byPerformer['Артём']!.workerPayout, 1000);
  });

  test('Malformed share data falls back to legacy rows', () {
    expect(readPerformerShares([...List.filled(22, ''), '{']), isEmpty);
  });

  test('Payout validation catches overspending and invalid amounts', () {
    expect(
      dealPayoutWarning(revenue: 100, expenses: 20, worker: 50, business: 30),
      isNull,
    );
    expect(
      dealPayoutWarning(revenue: 100, expenses: 20, worker: 60, business: 30),
      isNotNull,
    );
    expect(
      dealPayoutWarning(revenue: 100, expenses: 0, worker: -1, business: 0),
      isNotNull,
    );
  });

  test('Small payouts never create negative shares', () {
    final shares = splitPerformerShares([
      for (var i = 0; i < 4; i++) (id: '$i', name: '$i'),
    ], .02);
    expect(shares.every((share) => share.amount >= 0), isTrue);
    expect(
      shares.fold<double>(0, (sum, share) => sum + share.amount),
      closeTo(.02, .00001),
    );
  });
}
