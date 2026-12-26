import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';

final _noon = DateTime.utc(2027, 1, 19, 12);
const _google = 'generativelanguage.googleapis.com';

void main() {
  late FakeCloud cloud;
  late StateStore store;

  BudgetGuard guard({bool bootstrapDay = false}) => BudgetGuard(
    http: cloud,
    store: store,
    caps: repo.models.caps,
    runId: 'run-1',
    bootstrapDay: bootstrapDay,
  );

  PaidCall call({
    int worstCase = 40000,
    SpendKind kind = SpendKind.helium,
    String stage = 'draft_drop',
    int dailyCallCap = 100,
    Object? storeFlag = false,
    String url = 'https://$_google/v1/interactions',
  }) => PaidCall(
    kind: kind,
    stage: stage,
    modelId: 'gemini-helium',
    worstCaseMicroUsd: worstCase,
    dailyCallCap: dailyCallCap,
    url: Uri.parse(url),
    apiKey: 'secret-key',
    body: {
      'store': storeFlag,
      'generation_config': {'max_output_tokens': 10},
    },
    cost: (usage) => usage.input + usage.output,
  );

  Map<String, Object?> usage(int input, int output) => {
    'status': 'completed',
    'usage': {
      'total_input_tokens': input,
      'total_output_tokens': output,
      'total_thought_tokens': 0,
      'total_tokens': input + output,
    },
  };

  Future<List<Map<String, Object?>>> ledger() =>
      cloud.sql('SELECT * FROM ai_spend_ledger ORDER BY id');

  setUp(() async {
    cloud = await FakeCloud.start();
    store = StateStore(
      D1Client(cloud, repo.site.cloudflare, token: 't'),
      now: () => _noon,
    );
  });

  test('the worst case is on the books before the request goes out', () async {
    var seen = 0;
    cloud.on(_google, (_) async {
      seen = (await ledger()).single['cost_micro_usd']! as int;
      return jsonReply(usage(1000, 500));
    });
    final reply = await guard().pay(call());
    expect(reply['status'], 'completed');
    expect(seen, 40000);
    final row = (await ledger()).single;
    expect((row['cost_micro_usd'], row['status']), (1500, 'settled'));
    expect((row['input_tokens'], row['output_tokens']), (1000, 500));
  });

  test('the key travels in a header and nowhere else', () async {
    cloud.on(_google, (_) => jsonReply(usage(1, 1)));
    await guard().pay(call());
    final sent = cloud.to(_google).single;
    expect(sent.headers['x-goog-api-key'], 'secret-key');
    expect('${sent.url}', isNot(contains('key=')));
    expect(sent.follow, isFalse);
  });

  group('when a call fails, the books keep the safe number:', () {
    Future<void> expectCost(int cost, String status) async {
      final row = (await ledger()).single;
      expect((row['cost_micro_usd'], row['status']), (cost, status));
    }

    test('a refusal before any work costs nothing', () async {
      cloud.on(_google, (_) => jsonReply({'error': 'secret'}, status: 429));
      await expectLater(
        guard().pay(call()),
        throwsA(isA<AiProblem>().having((e) => '$e', 'text', contains('429'))),
      );
      await expectCost(0, 'refused');
    });

    test('a call that never left costs nothing', () async {
      cloud.on(
        _google,
        (_) => throw const HttpProblem(HttpProblemKind.noSuchHost, _google),
      );
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(0, 'refused');
    });

    test('a server error keeps the worst case', () async {
      cloud.on(_google, (_) => jsonReply({}, status: 503));
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(40000, 'reserved');
    });

    test('a timeout keeps the worst case', () async {
      cloud.on(
        _google,
        (_) => throw const HttpProblem(HttpProblemKind.timeout, _google),
      );
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(40000, 'reserved');
    });

    test('a reply without usage keeps the worst case', () async {
      cloud.on(_google, (_) => jsonReply({'status': 'completed'}));
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(40000, 'reserved');
    });

    test('unreadable JSON keeps the worst case', () async {
      cloud.on(_google, (_) => textReply('<html>'));
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(40000, 'reserved');
    });

    test('a cut-off reply is billed and still fails', () async {
      cloud.on(
        _google,
        (_) => jsonReply({...usage(1000, 4096), 'status': 'incomplete'}),
      );
      await expectLater(guard().pay(call()), throwsA(isA<AiProblem>()));
      await expectCost(5096, 'settled');
    });

    test(
      'a database outage while settling still returns the paid reply',
      () async {
        cloud.on(_google, (_) {
          cloud.databaseDown = true;
          return jsonReply(usage(1000, 500));
        });
        final reply = await guard().pay(call());
        expect(reply['status'], 'completed');
        cloud.databaseDown = false;
        await expectCost(40000, 'reserved');
      },
    );
  });

  group('no request goes out', () {
    Future<void> expectStop(SpendStop stop, Future<void> Function() run) async {
      cloud.on(_google, (_) => jsonReply(usage(1, 1)));
      final before = cloud.to(_google).length;
      await expectLater(
        run(),
        throwsA(isA<SpendRefused>().having((e) => e.stop, 'stop', stop)),
      );
      expect(cloud.to(_google), hasLength(before));
    }

    Future<void> spent(int microUsd, {String day = '2027-01-19'}) => cloud.sql(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, store_flag, input_tokens, output_tokens, '
      'thought_tokens, cost_micro_usd, status, created_at) VALUES '
      "('2027-01', ?, 'earlier', 'google_gemini', 'smoke', 'm', 0, 0, 0, 0, "
      "CAST(? AS INTEGER), 'settled', '')",
      [day, '$microUsd'],
    );

    test('past the day cap, unless the bootstrap flag is on', () async {
      await spent(560001);
      await expectStop(SpendStop.day, () => guard().pay(call()));
      await guard(bootstrapDay: true).pay(call());
    });

    test('past the month cap', () async {
      await spent(9960001, day: '2027-01-02');
      await expectStop(SpendStop.month, () => guard().pay(call()));
    });

    for (final (kind, stage, limit) in [
      (SpendKind.helium, 'draft_drop', 50000),
      (SpendKind.tts, 'tts_render', 150000),
    ]) {
      test('past the cap for one ${kind.name} call', () async {
        cloud.on(_google, (_) => jsonReply(usage(1, 1)));
        await guard().pay(call(kind: kind, stage: stage, worstCase: limit));
        await expectStop(
          SpendStop.perCall,
          () =>
              guard().pay(call(kind: kind, stage: stage, worstCase: limit + 1)),
        );
      });
    }

    test('for a fourth clip in one run', () async {
      cloud.on(_google, (_) => jsonReply(usage(1, 1)));
      final g = guard();
      final clip = call(kind: SpendKind.tts, stage: 'tts_render');
      for (var i = 0; i < 3; i++) {
        await g.pay(clip);
      }
      await expectStop(SpendStop.clipsPerRun, () => g.pay(clip));
    });

    test('once a role used up its calls for the day', () async {
      cloud.on(_google, (_) => jsonReply(usage(1, 1)));
      await guard().pay(call(dailyCallCap: 1));
      await expectStop(
        SpendStop.callsPerDay,
        () => guard().pay(call(dailyCallCap: 1)),
      );
    });

    test('when another run took the last of the budget meanwhile', () async {
      // The totals look fine when read, and change before the row is written.
      await spent(500000);
      cloud.routes.insert(0, (sent) async {
        final sql = String.fromCharCodes(sent.body ?? const []);
        if (sql.contains('INSERT INTO ai_spend_ledger')) {
          cloud.routes.removeAt(0);
          await spent(90000);
        }
        return null;
      });
      await expectStop(SpendStop.day, () => guard().pay(call()));
      expect(await ledger(), hasLength(2));
    });

    test('while the database is down', () async {
      cloud
        ..on(_google, (_) => jsonReply(usage(1, 1)))
        ..databaseDown = true;
      await expectLater(guard().pay(call()), throwsA(isA<D1Unavailable>()));
      expect(cloud.to(_google), isEmpty);
    });

    test('when it would let Google store the prompt', () async {
      for (final bad in [
        call(storeFlag: true),
        call(storeFlag: null),
        call(url: 'https://$_google/v1/interactions?key=abc'),
      ]) {
        await expectLater(guard().pay(bad), throwsStateError);
      }
      expect(cloud.calls, isEmpty);
    });
  });

  test('warns once the month reaches the warning level', () async {
    await cloud.sql(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, store_flag, input_tokens, output_tokens, '
      'thought_tokens, cost_micro_usd, status, created_at) VALUES '
      "('2027-01', '2027-01-02', 'x', 'google_gemini', 'smoke', 'm', 0, 0, 0, "
      "0, 7990000, 'settled', '')",
    );
    cloud.on(_google, (_) => jsonReply(usage(1, 1)));
    final g = guard();
    expect(g.warned, isFalse);
    await g.pay(call());
    expect(g.warned, isTrue);
  });

  group('neurons', () {
    FreeCall audit({int worstCase = 500, int dailyCallCap = 8}) => FreeCall(
      stage: 'audit_quotes',
      modelId: '@cf/meta/x',
      worstCaseNeurons: worstCase,
      dailyCallCap: dailyCallCap,
      request: HttpCall('POST', Uri.parse('https://api.cloudflare.com/ai/run')),
      neurons: (input, output) => input + output,
    );

    void answer(Object? json, {int status = 200}) => cloud.routes.insert(
      0,
      (c) => c.url.path == '/ai/run' ? jsonReply(json, status: status) : null,
    );

    test('are reserved, then settled to real usage', () async {
      answer({
        'success': true,
        'result': {
          'response': 'x',
          'usage': {'prompt_tokens': 30, 'completion_tokens': 12},
        },
      });
      final result = await guard().audit(audit());
      expect(result['response'], 'x');
      expect(await store.neuronsToday(), 42);
    });

    test('keep the worst case when the reply says nothing', () async {
      answer({
        'success': true,
        'result': {'response': 'x'},
      });
      await guard().audit(audit());
      expect(await store.neuronsToday(), 500);
    });

    test('stop at the soft limit and at the daily call cap', () async {
      answer({
        'success': true,
        'result': {'response': 'x'},
      });
      await guard().audit(audit(worstCase: 7600));
      await expectLater(
        guard().audit(audit()),
        throwsA(
          isA<SpendRefused>().having((e) => e.stop, 'stop', SpendStop.neurons),
        ),
      );
      await expectLater(
        guard().audit(audit(worstCase: 1, dailyCallCap: 1)),
        throwsA(
          isA<SpendRefused>().having(
            (e) => e.stop,
            'stop',
            SpendStop.callsPerDay,
          ),
        ),
      );
    });

    test('a failed auditor is a problem, never a pass', () async {
      answer({'success': false}, status: 403);
      await expectLater(guard().audit(audit()), throwsA(isA<AiProblem>()));
      answer({'success': false});
      await expectLater(guard().audit(audit()), throwsA(isA<AiProblem>()));
    });

    test(
      'reject invalid estimates locally and fail closed when D1 is down',
      () async {
        await expectLater(
          guard().audit(audit(worstCase: 0)),
          throwsA(
            isA<SpendRefused>().having(
              (e) => e.stop,
              'stop',
              SpendStop.invalidEstimate,
            ),
          ),
        );
        await expectLater(
          guard().audit(audit(worstCase: -5)),
          throwsA(
            isA<SpendRefused>().having(
              (e) => e.stop,
              'stop',
              SpendStop.invalidEstimate,
            ),
          ),
        );
        expect(cloud.calls, isEmpty);

        cloud.databaseDown = true;
        await expectLater(
          guard().audit(audit()),
          throwsA(isA<D1Unavailable>()),
        );
      },
    );

    test('callsPerDay takes precedence over neurons cap', () async {
      answer({
        'success': true,
        'result': {'response': 'x'},
      });
      await guard().audit(audit(worstCase: 7600));
      await expectLater(
        guard().audit(audit(worstCase: 500, dailyCallCap: 1)),
        throwsA(
          isA<SpendRefused>().having(
            (e) => e.stop,
            'stop',
            SpendStop.callsPerDay,
          ),
        ),
      );
    });
  });

  group('pre-flight D1 batching', () {
    int d1Calls() =>
        cloud.calls.where((c) => c.url.path.contains('/d1/database/')).length;

    test(
      'paid text call uses 1 pre-flight D1 call and 1 settlement call',
      () async {
        var preflightD1Calls = -1;
        cloud.on(_google, (_) {
          preflightD1Calls = d1Calls();
          return jsonReply(usage(100, 50));
        });
        await guard().pay(call(kind: SpendKind.helium, stage: 'draft_drop'));
        expect(preflightD1Calls, 1);
        expect(d1Calls(), 2);
      },
    );

    test(
      'paid TTS call uses 1 pre-flight D1 call and 1 settlement call',
      () async {
        var preflightD1Calls = -1;
        cloud.on(_google, (_) {
          preflightD1Calls = d1Calls();
          return jsonReply(usage(100, 50));
        });
        await guard().pay(call(kind: SpendKind.tts, stage: 'tts_render'));
        expect(preflightD1Calls, 1);
        expect(d1Calls(), 2);
      },
    );

    test(
      'auditor call uses 1 pre-flight D1 call and 1 settlement call',
      () async {
        var preflightD1Calls = -1;
        cloud.routes.insert(0, (c) {
          if (c.url.path != '/ai/run') return null;
          preflightD1Calls = d1Calls();
          return jsonReply({
            'success': true,
            'result': {
              'response': 'ok',
              'usage': {'prompt_tokens': 20, 'completion_tokens': 10},
            },
          });
        });
        await guard().audit(
          FreeCall(
            stage: 'audit_quotes',
            modelId: '@cf/meta/x',
            worstCaseNeurons: 500,
            dailyCallCap: 8,
            request: HttpCall(
              'POST',
              Uri.parse('https://api.cloudflare.com/ai/run'),
            ),
            neurons: (input, output) => input + output,
          ),
        );
        expect(preflightD1Calls, 1);
        expect(d1Calls(), 2);
      },
    );

    test(
      'invalid and over-per-call estimates stop locally with 0 D1 calls',
      () async {
        for (final bad in [0, -1]) {
          await expectLater(
            guard().pay(call(worstCase: bad)),
            throwsA(
              isA<SpendRefused>().having(
                (e) => e.stop,
                'stop',
                SpendStop.invalidEstimate,
              ),
            ),
          );
        }
        await expectLater(
          guard().pay(call(kind: SpendKind.helium, worstCase: 50001)),
          throwsA(
            isA<SpendRefused>().having(
              (e) => e.stop,
              'stop',
              SpendStop.perCall,
            ),
          ),
        );
        await expectLater(
          guard().pay(
            call(kind: SpendKind.tts, stage: 'tts_render', worstCase: 150001),
          ),
          throwsA(
            isA<SpendRefused>().having(
              (e) => e.stop,
              'stop',
              SpendStop.perCall,
            ),
          ),
        );
        expect(d1Calls(), 0);
        expect(await ledger(), isEmpty);
      },
    );

    test('preserves SpendPolicy precedence when multiple caps are exceeded', () async {
      // Seed 3 TTS clips in run-1 on the current day totaling 9,990,000 so
      // clipsPerRun, callsPerDay, month, and day caps are all exceeded at once.
      for (var i = 0; i < 3; i++) {
        await cloud.sql(
          'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
          'stage, model_id, store_flag, input_tokens, output_tokens, '
          'thought_tokens, cost_micro_usd, status, created_at) VALUES '
          "('2027-01', '2027-01-19', 'run-1', 'google_gemini', 'tts_render', "
          "'m', 0, 0, 0, 0, 3330000, 'settled', '')",
        );
      }
      final g = guard();
      await expectLater(
        g.pay(
          call(
            kind: SpendKind.tts,
            stage: 'tts_render',
            worstCase: 40000,
            dailyCallCap: 3,
          ),
        ),
        throwsA(
          isA<SpendRefused>().having(
            (e) => e.stop,
            'stop',
            SpendStop.clipsPerRun,
          ),
        ),
      );
      expect(g.warned, isTrue);

      // Helium call with callsPerDay, month, and day all exceeded -> callsPerDay.
      await expectLater(
        guard().pay(
          call(
            kind: SpendKind.helium,
            stage: 'tts_render',
            worstCase: 40000,
            dailyCallCap: 3,
          ),
        ),
        throwsA(
          isA<SpendRefused>().having(
            (e) => e.stop,
            'stop',
            SpendStop.callsPerDay,
          ),
        ),
      );

      // Both month and day exceeded -> month takes precedence over day.
      await expectLater(
        guard().pay(
          call(
            kind: SpendKind.helium,
            stage: 'draft_drop',
            worstCase: 40000,
            dailyCallCap: 10,
          ),
        ),
        throwsA(
          isA<SpendRefused>().having((e) => e.stop, 'stop', SpendStop.month),
        ),
      );
      // No leaked reservations were inserted by any refused call.
      expect(await ledger(), hasLength(3));
    });
  });

  group('CircuitBreaker', () {
    test('two problems in a row end the stage', () async {
      final breaker = CircuitBreaker();
      Future<int> bad() async => throw const AiProblem('x', 'status 500');
      await expectLater(breaker.run(bad), throwsA(isA<AiProblem>()));
      expect(await breaker.run(() async => 7), 7);
      await expectLater(breaker.run(bad), throwsA(isA<AiProblem>()));
      await expectLater(breaker.run(bad), throwsA(isA<StageAborted>()));
    });

    test('a spending stop passes straight through', () async {
      await expectLater(
        CircuitBreaker().run<void>(
          () async => throw const SpendRefused(SpendStop.day, 'x'),
        ),
        throwsA(isA<SpendRefused>()),
      );
    });
  });
}
