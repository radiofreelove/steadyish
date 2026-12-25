import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/world.dart';

/// Commands that record clips. They run the real ffmpeg, so they take a while
/// and live in a file of their own.
void main() {
  late TestWorld world;

  setUp(() async {
    world = await TestWorld.start();
    world.voiceWorks();
    expect(await world.run(['migrate']), 0);
  });

  String printed() => world.output.join('\n');
  Future<List<Map<String, Object?>>> runs() => world.cloud.sql(
    'SELECT * FROM pipeline_runs ORDER BY started_at, run_id',
  );

  test('a price check needs no keys and makes no calls', () async {
    for (final name in testSecrets.keys) {
      world.env.remove(name);
    }
    world.cloud.calls.clear();
    expect(await world.run(['bootstrap-resets', '--dry-run']), 0);
    expect(world.cloud.calls, isEmpty);
    expect(printed(), contains('12 clips to record'));
    expect(printed(), matches(RegExp(r'about \$0\.\d\d in all')));
  });

  test('three clips a run, until all are live', () async {
    expect(
      await world.run(['bootstrap-resets', '--allow-bootstrap-day-cap']),
      0,
    );
    Iterable<ResetItem> voiced(Edition e) =>
        e.resets.where((r) => r.audio != null);
    expect(voiced((await world.edition())!), hasLength(3));
    world.now = world.now.add(const Duration(days: 1));
    expect(await world.run(['bootstrap-resets']), 0);
    final edition = (await world.edition())!;
    expect(voiced(edition), hasLength(6));
    final files = world.workers.live['steadyish-edition']!.files;
    for (final reset in voiced(edition)) {
      final bytes = files[Uri.parse(reset.audio!.url).path]!;
      expect(AudioDigest.matches(bytes, reset.audio!.sha256), isTrue);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a run that records nothing says so', () async {
    world.voiceWorks(seconds: 5);
    expect(await world.run(['bootstrap-resets']), 1);
    expect((await runs()).single['status'], 'failed');
    expect(world.workers.live, isEmpty);
  });
  test('records one reset again', () async {
    final id = repo.seed.resets
        .reduce((a, b) => a.transcript.length < b.transcript.length ? a : b)
        .id;
    expect(
      await world.run([
        'override', '--action', 'rerender-audio', '--id', id, //
        '--note', 'The first take mumbled.',
      ]),
      0,
    );
    final reset = (await world.edition())!.resets.singleWhere(
      (r) => r.id == id,
    );
    expect(reset.audio, isNotNull);
  });

  test('refuses to record a retired reset again', () async {
    final id = repo.seed.resets.first.id;
    expect(
      await world.run([
        'override', '--action', 'retire', '--id', id, //
        '--note', 'Retired for test.',
      ]),
      0,
    );
    final before = world.cloud.to('generativelanguage.googleapis.com').length;
    expect(
      await world.run([
        'override', '--action', 'rerender-audio', '--id', id, //
        '--note', 'Should refuse.',
      ]),
      1,
    );
    expect(printed(), contains('retired'));
    expect(
      world.cloud.to('generativelanguage.googleapis.com'),
      hasLength(before),
    );
  });

  test('rescues finished clip on database outage and recovers it next run', () async {
    var voiceCalls = 0;
    world.cloud.on('generativelanguage.googleapis.com', (call) {
      if (call.url.path.startsWith('/v1beta/')) {
        voiceCalls++;
        if (voiceCalls == 1) {
          // Drop D1 right after Gemini returns clip 1.
          world.cloud.databaseDown = true;
        }
      }
      return null;
    });
    expect(
      await world.run(['bootstrap-resets', '--allow-bootstrap-day-cap']),
      1,
    );
    expect(printed(), contains('recording_stopped reason=database'));
    final rescued = await world.edition();
    expect(rescued, isNotNull);
    final rescuedId = rescued!.resets.singleWhere((r) => r.audio != null).id;
    final rescuedSha = rescued.resets
        .singleWhere((r) => r.id == rescuedId)
        .audio!
        .sha256;

    // D1 comes back, still missing the rescued clip row. Next run recovers it.
    world.cloud.databaseDown = false;
    world.now = world.now.add(const Duration(days: 1));
    world.output.clear();
    expect(await world.run(['bootstrap-resets']), 0);
    final after = (await world.edition())!;
    expect(after.resets.where((r) => r.audio != null), hasLength(4));
    expect(
      after.resets.singleWhere((r) => r.id == rescuedId).audio!.sha256,
      rescuedSha,
    );
    expect(voiceCalls, 4, reason: 'clip 1 was not paid for twice');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
