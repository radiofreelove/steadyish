import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../data/d1_client.dart';
import '../data/state_store.dart';
import '../http/http_call.dart';

/// A cap said no. No request went out.
final class SpendRefused implements Exception {
  /// Creates the error.
  const SpendRefused(this.stop, this.stage);

  /// Which cap.
  final SpendStop stop;

  /// What the call was for.
  final String stage;

  @override
  String toString() => 'Stopped by the ${stop.name} cap at $stage';
}

/// A model call that gave nothing usable. The text is safe to print.
final class AiProblem implements Exception {
  /// Creates the error.
  const AiProblem(this.stage, this.reason);

  /// What the call was for.
  final String stage;

  /// Short reason, never the reply itself.
  final String reason;

  @override
  String toString() => '$stage failed: $reason';
}

/// Two problems in a row, so the stage gave up.
final class StageAborted implements Exception {
  /// Creates the error.
  const StageAborted(this.last);

  /// The problem that ended it.
  final AiProblem last;

  @override
  String toString() => 'Gave up after repeated problems. $last';
}

/// Ends a stage after two problems in a row, so a broken service can never
/// eat the budget one failure at a time.
final class CircuitBreaker {
  /// Creates a breaker that trips at [limit] problems in a row.
  CircuitBreaker({this.limit = 2});

  /// Problems in a row that end the stage.
  final int limit;

  int _inARow = 0;

  /// Runs one whole step, reading of the reply included.
  Future<T> run<T>(Future<T> Function() step) async {
    try {
      final value = await step();
      _inARow = 0;
      return value;
    } on AiProblem catch (problem) {
      if (++_inARow >= limit) throw StageAborted(problem);
      rethrow;
    }
  }
}

/// Tokens a paid call used, as the provider reports them.
typedef TokenUsage = ({int input, int output, int thought, int total});

/// One paid Gemini request.
final class PaidCall {
  /// Creates a request.
  const PaidCall({
    required this.kind,
    required this.stage,
    required this.modelId,
    required this.worstCaseMicroUsd,
    required this.dailyCallCap,
    required this.url,
    required this.apiKey,
    required this.body,
    required this.cost,
    this.maxBytes,
    this.timeout,
  });

  /// Text or speech.
  final SpendKind kind;

  /// What the call is for.
  final String stage;

  /// Model to call.
  final String modelId;

  /// Most it can cost.
  final int worstCaseMicroUsd;

  /// Calls this role may make in a day.
  final int dailyCallCap;

  /// Address of the API.
  final Uri url;

  /// Key, sent in a header.
  final String apiKey;

  /// JSON body.
  final Map<String, Object?> body;

  /// Turns real usage into micro-dollars.
  final int Function(TokenUsage usage) cost;

  /// Largest reply to accept, when it is not the usual limit.
  final int? maxBytes;

  /// Longest wait, when it is not the usual limit.
  final Duration? timeout;

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    'x-goog-api-key': apiKey,
  };
}

/// One request to a free Workers AI auditor.
final class FreeCall {
  /// Creates a request.
  const FreeCall({
    required this.stage,
    required this.modelId,
    required this.worstCaseNeurons,
    required this.dailyCallCap,
    required this.request,
    required this.neurons,
  });

  /// What the call is for.
  final String stage;

  /// Model to call.
  final String modelId;

  /// Most it can use.
  final int worstCaseNeurons;

  /// Calls this role may make in a day.
  final int dailyCallCap;

  /// The request.
  final HttpCall request;

  /// Turns real usage into neurons.
  final int Function(int inputTokens, int outputTokens) neurons;
}

/// The one door to every model.
///
/// It writes the worst case into the ledger before a request leaves, and
/// brings the entry down only when a reply says what the call really cost.
/// If the database cannot be reached, nothing is sent.
final class BudgetGuard {
  /// Creates a guard for one run.
  BudgetGuard({
    required this._http,
    required this._store,
    required SpendCaps caps,
    required this.runId,
    this.bootstrapDay = false,
  }) : _policy = SpendPolicy(caps);

  final HttpSender _http;
  final StateStore _store;
  final SpendPolicy _policy;

  /// Run that pays.
  final String runId;

  /// Whether the higher one-time day cap for the first clips applies.
  final bool bootstrapDay;

  /// True once the month reached the warning level.
  bool get warned => _warned;
  bool _warned = false;

  /// Makes a paid call and returns the finished reply.
  Future<Map<String, Object?>> pay(PaidCall call) async {
    final broken = AssemblyRules.checkGeminiRequest(
      url: '${call.url}',
      headerNames: call._headers.keys,
      body: call.body,
    );
    if (broken.isNotEmpty) throw StateError('${broken.first}');

    final id = await _reserveSpend(call);
    final HttpReply reply;
    try {
      reply = await _http.send(
        HttpCall(
          'POST',
          call.url,
          headers: call._headers,
          body: utf8.encode(jsonEncode(call.body)),
          maxBytes: call.maxBytes,
          timeout: call.timeout,
        ),
      );
    } on HttpProblem catch (problem) {
      final neverLeft =
          problem.kind == HttpProblemKind.refused ||
          problem.kind == HttpProblemKind.noSuchHost;
      if (neverLeft) {
        await _store.settleSpend(id, costMicroUsd: 0, status: 'refused');
      }
      throw AiProblem(call.stage, problem.kind.name);
    }
    if (!reply.ok) {
      if (_refusedBeforeWork(reply.status)) {
        await _store.settleSpend(id, costMicroUsd: 0, status: 'refused');
      }
      throw AiProblem(call.stage, 'status ${reply.status}');
    }
    final json = _object(reply);
    final usage = _usage(json?['usage']);
    if (json == null || usage == null) {
      throw AiProblem(call.stage, 'the reply does not say what it cost');
    }
    try {
      await _store.settleSpend(
        id,
        inputTokens: usage.input,
        outputTokens: usage.output,
        thoughtTokens: usage.thought,
        costMicroUsd: call.cost(usage),
        status: 'settled',
      );
    } on D1Unavailable {
      // Worst-case reservation is already in the ledger.
    }
    if (json['status'] != 'completed') {
      throw AiProblem(call.stage, 'the reply was cut off');
    }
    return json;
  }

  /// Asks a free auditor and returns the `result` object.
  Future<Map<String, Object?>> audit(FreeCall call) async {
    if (call.worstCaseNeurons <= 0) {
      throw SpendRefused(SpendStop.invalidEstimate, call.stage);
    }
    final preflight = await _store.checkAndReserveNeurons(
      runId: runId,
      stage: call.stage,
      modelId: call.modelId,
      worstCase: call.worstCaseNeurons,
      dayCap: _policy.caps.dailyNeuronSoftStop,
      dailyCallCap: call.dailyCallCap,
    );
    final decision = _policy.evaluateNeurons(
      estimate: call.worstCaseNeurons,
      usedToday: preflight.usedToday,
      callsToday: preflight.auditsToday,
      dailyCallCap: call.dailyCallCap,
    );
    if (decision.stop case final stop?) throw SpendRefused(stop, call.stage);
    final id = preflight.id;
    if (id == null) throw SpendRefused(SpendStop.neurons, call.stage);

    final HttpReply reply;
    try {
      reply = await _http.send(call.request);
    } on HttpProblem catch (problem) {
      throw AiProblem(call.stage, problem.kind.name);
    }
    if (!reply.ok) throw AiProblem(call.stage, 'status ${reply.status}');
    if (_object(reply) case {
      'success': true,
      'result': final Map<String, Object?> result,
    }) {
      if (result['usage'] case {
        'prompt_tokens': final int input,
        'completion_tokens': final int output,
      }) {
        try {
          await _store.settleNeurons(
            id,
            inputTokens: input,
            outputTokens: output,
            neurons: call.neurons(input, output),
          );
        } on D1Unavailable {
          // Worst-case reservation is already in the ledger.
        }
      }
      return result;
    }
    throw AiProblem(call.stage, 'unreadable reply');
  }

  Future<int> _reserveSpend(PaidCall call) async {
    if (call.worstCaseMicroUsd <= 0) {
      throw SpendRefused(SpendStop.invalidEstimate, call.stage);
    }
    final caps = _policy.caps;
    final perCall = switch (call.kind) {
      SpendKind.helium => caps.perCallHeliumMicroUsd,
      SpendKind.tts => caps.perCallTtsMicroUsd,
    };
    if (call.worstCaseMicroUsd > perCall) {
      throw SpendRefused(SpendStop.perCall, call.stage);
    }
    final preflight = await _store.checkAndReserveSpend(
      runId: runId,
      stage: call.stage,
      modelId: call.modelId,
      worstCaseMicroUsd: call.worstCaseMicroUsd,
      dayCapMicroUsd: bootstrapDay
          ? caps.bootstrapDayHardStopMicroUsd
          : caps.dailyHardStopMicroUsd,
      monthCapMicroUsd: caps.monthlyHardStopMicroUsd,
      dailyCallCap: call.dailyCallCap,
      maxClipsInRun: call.kind == SpendKind.tts ? caps.maxTtsClipsPerRun : null,
    );
    final decision = _policy.evaluate(
      kind: call.kind,
      estimateMicroUsd: call.worstCaseMicroUsd,
      spentTodayMicroUsd: preflight.today,
      spentThisMonthMicroUsd: preflight.month,
      callsToday: preflight.callsToday,
      dailyCallCap: call.dailyCallCap,
      clipsThisRun: call.kind == SpendKind.tts ? preflight.clipsInRun : 0,
      bootstrapDay: bootstrapDay,
    );
    _warned = _warned || decision.warn;
    if (decision.stop case final stop?) throw SpendRefused(stop, call.stage);
    final id = preflight.id;
    if (id == null) throw SpendRefused(SpendStop.day, call.stage);
    return id;
  }

  // 408 and 499 mean the wait ended, not that the work never started.
  static bool _refusedBeforeWork(int status) =>
      status >= 400 && status < 500 && status != 408 && status != 499;

  static Map<String, Object?>? _object(HttpReply reply) {
    try {
      final json = reply.json;
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  static TokenUsage? _usage(Object? json) => switch (json) {
    {
      'total_input_tokens': final int input,
      'total_output_tokens': final int output,
      'total_tokens': final int total,
    }
        when input >= 0 && output >= 0 && total >= 0 =>
      (
        input: input,
        output: output,
        thought: switch (json['total_thought_tokens']) {
          final int thought when thought >= 0 => thought,
          _ => 0,
        },
        total: total,
      ),
    _ => null,
  };
}
