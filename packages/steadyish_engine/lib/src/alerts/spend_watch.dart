import 'package:steadyish_core/steadyish_core.dart';

import '../data/records.dart';
import '../data/state_store.dart';
import 'github_issues.dart';

/// Tells a person when the month's money runs low.
final class SpendWatch {
  /// Creates a watch.
  SpendWatch({
    required this._store,
    required this._issues,
    required this._caps,
    required this._now,
  });

  final StateStore _store;
  final GitHubIssues _issues;
  final SpendCaps _caps;
  final DateTime Function() _now;

  /// Opens an issue at the warning level, and another at the hard stop.
  Future<SpendTotals> check([SpendStop? stop]) async {
    final totals = await _store.spendTotals();
    final month = formatWireDate(_now()).substring(0, 7);
    final spent =
        'The ledger shows ${formatMicroUsd(totals.month)} for $month. '
        'The hard stop is ${formatMicroUsd(_caps.monthlyHardStopMicroUsd)}.\n\n'
        'Run `dart run steadyish_engine spend-report --month $month` for the '
        'details.';
    if (totals.month >= _caps.monthlyWarnMicroUsd) {
      await _issues.open(
        IssueLabel.spendWarning,
        title:
            'Spending passed ${formatMicroUsd(_caps.monthlyWarnMicroUsd)} in '
            '$month',
        body: '$spent\n\nPaid calls go on until the hard stop.',
      );
    }
    final left = _caps.monthlyHardStopMicroUsd - totals.month;
    if (stop == SpendStop.month || left < _caps.perCallTtsMicroUsd) {
      await _issues.open(
        IssueLabel.spendHalted,
        title:
            'Paid calls stopped near the '
            '${formatMicroUsd(_caps.monthlyHardStopMicroUsd)} cap in $month',
        body:
            '$spent\n\nThe field guide, the resets and every finished card stay '
            'up. New cards and recordings wait for the next month.',
      );
    }
    return totals;
  }
}
