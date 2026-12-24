import 'package:steadyish_core/steadyish_core.dart';

import '../ai/budget_guard.dart';
import '../alerts/run_log.dart';
import '../audio/ffmpeg_encoder.dart';
import '../config/setting_problem.dart';
import '../data/d1_client.dart';
import '../data/state_store.dart';
import '../deploy/cf_direct.dart';
import '../publish/edition_publisher.dart';
import 'drop_run.dart';

/// How a job ended.
typedef JobEnd = ({Tally tally, SpendStop? stop, String? note});

/// A job that did its work and still has nothing to show for it.
final class JobProblem implements Exception {
  /// Creates the error.
  const JobProblem(this.reason);

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => reason;
}

/// Runs a job and writes down how it went.
///
/// A cap that stops paid work is a normal end. Anything else that breaks is a
/// failure with a short reason, never with a reply or a draft in it.
final class JobRunner {
  /// Creates a runner for one run of the program.
  JobRunner({required this._store, required this._log, required this.runId});

  final StateStore _store;
  final RunLog _log;

  /// Name of this run.
  final String runId;

  /// Runs [body] and returns the exit code.
  Future<int> run(String type, Future<JobEnd> Function() body) async {
    try {
      await _store.startRun(runId, type);
      final end = await body();
      final status = end.stop == null ? 'succeeded' : 'stopped_budget';
      await _store.finishRun(
        runId,
        status: status,
        counts: end.tally,
        problem: end.note,
      );
      _log.event('job', {'type': type, 'status': status});
      return 0;
    } on Object catch (error, stack) {
      final reason = safeReason(error);
      _log
        ..event('job', {'type': type, 'status': 'failed'})
        ..say(reason);
      if (reason.startsWith(_surprise)) {
        // Frames name files and lines, never values.
        '$stack'.split('\n').take(8).forEach(_log.say);
      }
      try {
        await _store.finishRun(
          runId,
          status: 'failed',
          counts: const {},
          problem: reason,
        );
      } on D1Unavailable {
        // The log already says so.
      }
      return 1;
    }
  }

  static const _surprise = 'Unexpected';

  /// What may be printed about [error]. Only our own errors promise that
  /// their text is safe, so all others show just their type.
  static String safeReason(Object error) => switch (error) {
    D1Unavailable() ||
    PublishProblem() ||
    DeployProblem() ||
    JobProblem() ||
    SettingProblem() ||
    AudioProblem() ||
    AiProblem() ||
    StageAborted() ||
    SpendRefused() => '$error',
    _ => '$_surprise ${error.runtimeType}',
  };
}
