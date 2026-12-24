import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

void main() {
  group('Helium cost', () {
    test('uses the exact integer formula and rounds up', () {
      expect(
        HeliumCost.microUsd(
          inputTokens: 1000000,
          outputTokens: 1000000,
          thoughtTokens: 0,
          totalTokens: 2000000,
        ),
        9000000,
      );
      expect(
        HeliumCost.microUsd(
          inputTokens: 1,
          outputTokens: 0,
          thoughtTokens: 0,
          totalTokens: 1,
        ),
        2,
      );
      expect(
        HeliumCost.microUsd(
          inputTokens: 1,
          outputTokens: 1,
          thoughtTokens: 0,
          totalTokens: 2,
        ),
        9,
      );
    });

    test('bills hidden thinking tokens when the total says so', () {
      expect(
        HeliumCost.billableOutputTokens(
          inputTokens: 100,
          outputTokens: 50,
          thoughtTokens: 30,
          totalTokens: 300,
        ),
        200,
      );
      expect(
        HeliumCost.billableOutputTokens(
          inputTokens: 100,
          outputTokens: 50,
          thoughtTokens: 30,
          totalTokens: 0,
        ),
        80,
      );
    });

    test('refuses negative counts', () {
      expect(
        () => HeliumCost.microUsd(
          inputTokens: -1,
          outputTokens: 0,
          thoughtTokens: 0,
          totalTokens: 0,
        ),
        throwsArgumentError,
      );
    });

    test('preflight is never below the real worst case', () {
      final estimate = HeliumCost.preflightMicroUsd(
        promptUtf8Bytes: 8000,
        maxOutputTokens: 5000,
      );
      final actual = HeliumCost.microUsd(
        inputTokens: 4000,
        outputTokens: 5000,
        thoughtTokens: 0,
        totalTokens: 9000,
      );
      expect(estimate, greaterThanOrEqualTo(actual));
      expect(estimate, 43500);
    });
  });

  group('speech cost', () {
    test('uses 2027 rates: one micro-dollar in, eighteen out', () {
      expect(
        TtsCost.microUsd(inputTextTokens: 400, audioOutputTokens: 3000),
        54400,
      );
      expect(TtsCost.audioTokensForSeconds(120), 3000);
    });

    test('preflight matches the documented formula', () {
      expect(
        TtsCost.preflightMicroUsd(transcriptUtf8Bytes: 2701, maxSeconds: 260),
        1351 + 260 * 25 * 18,
      );
    });
  });

  group('neurons', () {
    test('round up to whole neurons', () {
      expect(
        NeuronCost.neurons(
          inputTokens: 1000,
          outputTokens: 500,
          neuronsPerMInput: 24545,
          neuronsPerMOutput: 77273,
        ),
        64,
      );
      expect(
        NeuronCost.neurons(
          inputTokens: 1,
          outputTokens: 0,
          neuronsPerMInput: 24545,
          neuronsPerMOutput: 77273,
        ),
        1,
      );
    });
  });

  group('budget policy', () {
    const caps = SpendCaps(
      monthlyHardStopMicroUsd: 10000000,
      monthlyWarnMicroUsd: 8000000,
      dailyHardStopMicroUsd: 600000,
      bootstrapDayHardStopMicroUsd: 1500000,
      perCallHeliumMicroUsd: 50000,
      perCallTtsMicroUsd: 150000,
      maxTtsClipsPerRun: 3,
      dailyNeuronSoftStop: 8000,
    );

    SpendDecision helium(
      int estimate, {
      int day = 0,
      int month = 0,
      int calls = 0,
    }) => SpendPolicy(caps).evaluate(
      kind: SpendKind.helium,
      estimateMicroUsd: estimate,
      spentTodayMicroUsd: day,
      spentThisMonthMicroUsd: month,
      callsToday: calls,
      dailyCallCap: 8,
    );

    SpendDecision tts(
      int estimate, {
      int day = 0,
      int month = 0,
      int clips = 0,
      bool bootstrap = false,
    }) => SpendPolicy(caps).evaluate(
      kind: SpendKind.tts,
      estimateMicroUsd: estimate,
      spentTodayMicroUsd: day,
      spentThisMonthMicroUsd: month,
      callsToday: 0,
      dailyCallCap: 12,
      clipsThisRun: clips,
      bootstrapDay: bootstrap,
    );

    test('stops one micro-dollar past each cap and allows the cap itself', () {
      expect(helium(50000).allowed, isTrue);
      expect(helium(50001).stop, SpendStop.perCall);
      expect(tts(150000).allowed, isTrue);
      expect(tts(150001).stop, SpendStop.perCall);
      expect(helium(50000, day: 550000).allowed, isTrue);
      expect(helium(50000, day: 550001).stop, SpendStop.day);
      expect(helium(50000, month: 9950000).allowed, isTrue);
      expect(helium(50000, month: 9950001).stop, SpendStop.month);
    });

    test('lets the bootstrap flag raise the day cap and nothing else', () {
      expect(tts(120000, day: 1000000).stop, SpendStop.day);
      expect(tts(120000, day: 1000000, bootstrap: true).allowed, isTrue);
      expect(tts(120000, day: 1380001, bootstrap: true).stop, SpendStop.day);
      expect(
        tts(120000, month: 9900000, bootstrap: true).stop,
        SpendStop.month,
      );
    });

    test('stops a fourth clip in one run', () {
      expect(tts(100000, clips: 2).allowed, isTrue);
      expect(tts(100000, clips: 3).stop, SpendStop.clipsPerRun);
    });

    test('stops a role that used up its calls for the day', () {
      expect(helium(100, calls: 7).allowed, isTrue);
      expect(helium(100, calls: 8).stop, SpendStop.callsPerDay);
    });

    test('warns from eight dollars a month', () {
      expect(helium(1, month: 7999998).warn, isFalse);
      expect(helium(1, month: 7999999).warn, isTrue);
    });

    test('refuses zero, negative and unknown totals', () {
      expect(helium(0).stop, SpendStop.invalidEstimate);
      expect(helium(-5).stop, SpendStop.invalidEstimate);
      expect(helium(10, day: -1).stop, SpendStop.ledgerUnavailable);
    });

    test('stops auditors at the neuron soft stop', () {
      const policy = SpendPolicy(caps);
      SpendStop? stop(int used, {int calls = 0}) => policy
          .evaluateNeurons(
            estimate: 100,
            usedToday: used,
            callsToday: calls,
            dailyCallCap: 8,
          )
          .stop;
      expect(stop(7900), isNull);
      expect(stop(7901), SpendStop.neurons);
      expect(stop(0, calls: 8), SpendStop.callsPerDay);
    });
  });

  test('formats micro-dollars without floating point', () {
    expect(formatMicroUsd(0), r'$0.00');
    expect(formatMicroUsd(54400), r'$0.0544');
    expect(formatMicroUsd(10000000), r'$10.00');
    expect(formatMicroUsd(1234567), r'$1.234567');
  });

  group('config/ai_models.json', () {
    Map<String, Object?> config() => readJsonObject('config/ai_models.json');
    Map<String, Object?> role(Map<String, Object?> json, String name) =>
        (json['roles']! as Map<String, Object?>)[name]! as Map<String, Object?>;

    test('carries the agreed caps', () {
      final models = AiModels.fromJson(config());
      final caps = models.caps;
      expect(caps.monthlyHardStopMicroUsd, 10000000);
      expect(caps.monthlyWarnMicroUsd, 8000000);
      expect(caps.dailyHardStopMicroUsd, 600000);
      expect(caps.bootstrapDayHardStopMicroUsd, 1500000);
      expect(caps.perCallHeliumMicroUsd, 50000);
      expect(caps.perCallTtsMicroUsd, 150000);
      expect(caps.maxTtsClipsPerRun, 3);
      expect(caps.dailyNeuronSoftStop, 8000);
      expect(models.clientRpmLimit, 10);
      expect(models.sharedProjectRpmQuota, 15);
      expect(models.sharedProjectCapMicroUsd, 20000000);
    });

    test('names the models and the two different output formats', () {
      final models = AiModels.fromJson(config());
      expect(models.triage.modelId, 'gemini-helium');
      expect(models.triage.thinkingLevel, 'low');
      expect(models.triage.maxOutputTokens, 1200);
      expect(models.draft.thinkingLevel, 'medium');
      expect(models.draft.maxOutputTokens, 4096);
      expect(models.voice.modelId, 'gemini-3.8-flash-tts');
      expect(models.voice.prebuiltVoice, 'Charon');
      expect(models.auditQuotes.responseFormatMode, 'json_schema');
      expect(models.auditSkepticSafety.responseFormatMode, 'guided_json');
      expect(
        {
          models.auditQuotes.modelId.split('/')[1],
          models.auditSkepticSafety.modelId.split('/')[1],
        },
        {'meta', 'mistralai'},
      );
      expect(
        models.auditSkepticSafety.fallback.modelId,
        '@cf/openai/gpt-oss-20b',
      );
    });

    test('every role fits its per-call cap even at the worst case', () {
      final models = AiModels.fromJson(config());
      for (final role in [models.triage, models.draft]) {
        expect(
          HeliumCost.preflightMicroUsd(
            promptUtf8Bytes: 24000,
            maxOutputTokens: role.maxOutputTokens,
          ),
          lessThanOrEqualTo(models.caps.perCallHeliumMicroUsd),
          reason: role.name,
        );
      }
      expect(
        TtsCost.audioTokensForSeconds(models.voice.maxClipSeconds),
        models.voice.maxOutputTokens,
      );
      expect(
        TtsCost.preflightMicroUsd(
          transcriptUtf8Bytes: 6000,
          maxSeconds: models.voice.maxClipSeconds,
        ),
        lessThanOrEqualTo(models.caps.perCallTtsMicroUsd),
      );
    });

    test('a changed price must reach the math before the config loads', () {
      final cheaper = config();
      role(cheaper, 'draft')['price_micro_usd_per_1m_output_and_thought'] = 1;
      final voice = config();
      role(voice, 'tts_voice')['price_micro_usd_per_1m_audio_output'] = 9000000;
      for (final bad in [cheaper, voice]) {
        expect(
          () => AiModels.fromJson(bad),
          throwsA(isA<WireFormatException>()),
        );
      }
    });

    test('refuses to load when any paid role would store prompts', () {
      for (final name in ['triage', 'draft', 'tts_voice']) {
        final bad = config();
        role(bad, name)['store'] = true;
        expect(
          () => AiModels.fromJson(bad),
          throwsA(isA<WireFormatException>()),
          reason: name,
        );
      }
    });
  });
}
