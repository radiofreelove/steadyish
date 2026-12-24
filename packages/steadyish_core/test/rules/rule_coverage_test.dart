import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'rule_fixtures.dart';

void main() {
  test('the catalog holds 56 numbered rules', () {
    expect(RuleId.values, hasLength(56));
    expect(RuleId.values.map((r) => r.number), [
      for (var i = 1; i <= 56; i++) i,
    ]);
    expect(RuleId.values.map((r) => r.summary.trim()).toSet(), hasLength(56));
    final perGroup = <RuleGroup, int>{};
    for (final rule in RuleId.values) {
      perGroup.update(rule.group, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(perGroup.values, [12, 10, 18, 9, 7]);
  });

  test('every rule has a passing and a failing fixture', () {
    expect(
      RuleId.values.where((r) => !ruleFixtures.containsKey(r)),
      isEmpty,
      reason: 'add a fixture for each rule listed here',
    );
  });

  for (final MapEntry(key: rule, value: fixture) in ruleFixtures.entries) {
    group('${rule.number}. ${rule.name}', () {
      test('passes good input', () {
        expect(fixture.pass().map((f) => f.toString()), isEmpty);
      });
      test('catches bad input', () {
        expect(fixture.fail().map((f) => f.rule), contains(rule));
      });
    });
  }
}
