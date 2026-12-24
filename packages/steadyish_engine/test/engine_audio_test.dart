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
}
