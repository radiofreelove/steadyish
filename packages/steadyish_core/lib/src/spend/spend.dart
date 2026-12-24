/// Micro-dollar cost of `gemini-helium` text calls.
///
/// One dollar is 1,000,000 micro-dollars. Everything here is an integer, and
/// every division rounds up.
abstract final class HeliumCost {
  /// Micro-dollars per million tokens in.
  static const inputPerMillion = 1500000;

  /// Micro-dollars per million tokens out, thinking included.
  static const outputPerMillion = 7500000;

  /// Tokens billed at the output rate.
  ///
  /// The provider reports a total. If it is larger than the parts, the
  /// difference is billed too, so the larger figure wins.
  static int billableOutputTokens({
    required int inputTokens,
    required int outputTokens,
    required int thoughtTokens,
    required int totalTokens,
  }) {
    _requireCounts([inputTokens, outputTokens, thoughtTokens, totalTokens]);
    final parts = outputTokens + thoughtTokens;
    final fromTotal = totalTokens - inputTokens;
    return parts > fromTotal ? parts : fromTotal;
  }

  /// Exact cost at $1.50 per million in and $7.50 per million out.
  static int microUsd({
    required int inputTokens,
    required int outputTokens,
    required int thoughtTokens,
    required int totalTokens,
  }) {
    final billable = billableOutputTokens(
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      thoughtTokens: thoughtTokens,
      totalTokens: totalTokens,
    );
    return _cost(inputTokens, billable);
  }

  /// Worst case before a call: two bytes per token, and every output token used.
  static int preflightMicroUsd({
    required int promptUtf8Bytes,
    required int maxOutputTokens,
  }) {
    _requireCounts([promptUtf8Bytes, maxOutputTokens]);
    final inputTokens = (promptUtf8Bytes + 1) ~/ 2;
    return _cost(inputTokens, maxOutputTokens);
  }

  static int _cost(int inputTokens, int outputTokens) =>
      (inputTokens * inputPerMillion +
          outputTokens * outputPerMillion +
          999999) ~/
      1000000;
}

/// Micro-dollar cost of `gemini-3.8-flash-tts` at the rates that start on
/// January 1, 2027: $1.00 per million text tokens, $18.00 per million audio.
abstract final class TtsCost {
  /// Micro-dollars per million text tokens in.
  static const textPerMillion = 1000000;

  /// Micro-dollars per million audio tokens out.
  static const audioPerMillion = 18000000;

  /// Audio tokens in one second of speech.
  static const audioTokensPerSecond = 25;

  /// Micro-dollars per audio token.
  static const microUsdPerAudioToken = audioPerMillion ~/ 1000000;

  /// Exact cost of a finished clip.
  static int microUsd({
    required int inputTextTokens,
    required int audioOutputTokens,
  }) {
    _requireCounts([inputTextTokens, audioOutputTokens]);
    return inputTextTokens + audioOutputTokens * microUsdPerAudioToken;
  }

  /// Audio tokens for a clip of [seconds].
  static int audioTokensForSeconds(int seconds) =>
      seconds * audioTokensPerSecond;

  /// Worst case before a call.
  static int preflightMicroUsd({
    required int transcriptUtf8Bytes,
    required int maxSeconds,
  }) {
    _requireCounts([transcriptUtf8Bytes, maxSeconds]);
    return microUsd(
      inputTextTokens: (transcriptUtf8Bytes + 1) ~/ 2,
      audioOutputTokens: audioTokensForSeconds(maxSeconds),
    );
  }
}

/// Workers AI usage, in whole neurons.
abstract final class NeuronCost {
  /// Neurons for one call, rounded up.
  static int neurons({
    required int inputTokens,
    required int outputTokens,
    required int neuronsPerMInput,
    required int neuronsPerMOutput,
  }) {
    _requireCounts([
      inputTokens,
      outputTokens,
      neuronsPerMInput,
      neuronsPerMOutput,
    ]);
    return (inputTokens * neuronsPerMInput +
            outputTokens * neuronsPerMOutput +
            999999) ~/
        1000000;
  }
}

void _requireCounts(List<int> values) {
  for (final value in values) {
    if (value < 0) throw ArgumentError.value(value, 'count', 'is negative');
  }
}

/// Which paid model a call uses.
enum SpendKind {
  /// Text drafting and triage.
  helium,

  /// Speech.
  tts,
}

/// Why a call was refused.
enum SpendStop {
  /// The estimate was zero or negative, so something is wrong.
  invalidEstimate,

  /// The ledger could not be read.
  ledgerUnavailable,

  /// One call would cost too much.
  perCall,

  /// Three clips already rendered in this run.
  clipsPerRun,

  /// This role used up its calls for the day.
  callsPerDay,

  /// The day's cap would be passed.
  day,

  /// The month's cap would be passed.
  month,

  /// The free Workers AI allowance is nearly used up.
  neurons,
}

/// The caps, all in integers.
final class SpendCaps {
  /// Creates a set of caps.
  const SpendCaps({
    required this.monthlyHardStopMicroUsd,
    required this.monthlyWarnMicroUsd,
    required this.dailyHardStopMicroUsd,
    required this.bootstrapDayHardStopMicroUsd,
    required this.perCallHeliumMicroUsd,
    required this.perCallTtsMicroUsd,
    required this.maxTtsClipsPerRun,
    required this.dailyNeuronSoftStop,
  });

  /// Hard stop for the month.
  final int monthlyHardStopMicroUsd;

  /// Level that opens a warning issue.
  final int monthlyWarnMicroUsd;

  /// Hard stop for a normal day.
  final int dailyHardStopMicroUsd;

  /// Hard stop for a day spent recording the first clips.
  final int bootstrapDayHardStopMicroUsd;

  /// Hard stop for one text call.
  final int perCallHeliumMicroUsd;

  /// Hard stop for one clip.
  final int perCallTtsMicroUsd;

  /// Clips allowed in one run.
  final int maxTtsClipsPerRun;

  /// Workers AI soft stop.
  final int dailyNeuronSoftStop;
}

/// The answer to "may this call happen?"
final class SpendDecision {
  /// Creates a decision.
  const SpendDecision({this.stop, this.warn = false});

  /// Null when the call may go ahead.
  final SpendStop? stop;

  /// True once the month reaches the warning level.
  final bool warn;

  /// Whether the call may go ahead.
  bool get allowed => stop == null;
}

/// Decides from plain numbers, with no network and no clock.
final class SpendPolicy {
  /// Creates a policy for [caps].
  const SpendPolicy(this.caps);

  /// The caps in force.
  final SpendCaps caps;

  /// Judges one paid call.
  SpendDecision evaluate({
    required SpendKind kind,
    required int estimateMicroUsd,
    required int spentTodayMicroUsd,
    required int spentThisMonthMicroUsd,
    required int callsToday,
    required int dailyCallCap,
    int clipsThisRun = 0,
    bool bootstrapDay = false,
  }) {
    if (estimateMicroUsd <= 0) {
      return const SpendDecision(stop: SpendStop.invalidEstimate);
    }
    if (spentTodayMicroUsd < 0 || spentThisMonthMicroUsd < 0) {
      return const SpendDecision(stop: SpendStop.ledgerUnavailable);
    }
    final perCall = switch (kind) {
      SpendKind.helium => caps.perCallHeliumMicroUsd,
      SpendKind.tts => caps.perCallTtsMicroUsd,
    };
    final dayCap = bootstrapDay
        ? caps.bootstrapDayHardStopMicroUsd
        : caps.dailyHardStopMicroUsd;
    final month = spentThisMonthMicroUsd + estimateMicroUsd;
    final warn = month >= caps.monthlyWarnMicroUsd;
    final SpendStop? stop;
    if (estimateMicroUsd > perCall) {
      stop = SpendStop.perCall;
    } else if (kind == SpendKind.tts &&
        clipsThisRun >= caps.maxTtsClipsPerRun) {
      stop = SpendStop.clipsPerRun;
    } else if (callsToday >= dailyCallCap) {
      stop = SpendStop.callsPerDay;
    } else if (month > caps.monthlyHardStopMicroUsd) {
      stop = SpendStop.month;
    } else if (spentTodayMicroUsd + estimateMicroUsd > dayCap) {
      stop = SpendStop.day;
    } else {
      stop = null;
    }
    return SpendDecision(stop: stop, warn: warn);
  }

  /// Judges one free auditor call.
  SpendDecision evaluateNeurons({
    required int estimate,
    required int usedToday,
    required int callsToday,
    required int dailyCallCap,
  }) {
    if (estimate <= 0) {
      return const SpendDecision(stop: SpendStop.invalidEstimate);
    }
    if (usedToday < 0) {
      return const SpendDecision(stop: SpendStop.ledgerUnavailable);
    }
    if (callsToday >= dailyCallCap) {
      return const SpendDecision(stop: SpendStop.callsPerDay);
    }
    return usedToday + estimate > caps.dailyNeuronSoftStop
        ? const SpendDecision(stop: SpendStop.neurons)
        : const SpendDecision();
  }
}

/// Writes micro-dollars as dollars, exactly, with at least two decimals.
String formatMicroUsd(int microUsd) {
  final sign = microUsd < 0 ? '-' : '';
  final value = microUsd.abs();
  final whole = value ~/ 1000000;
  var fraction = (value % 1000000).toString().padLeft(6, '0');
  while (fraction.length > 2 && fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  return '$sign\$$whole.$fraction';
}
