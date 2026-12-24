import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/model_replies.dart';
import 'support/wav.dart';

final _now = DateTime.utc(2027, 1, 19, 11, 13);

void main() {
  late FakeCloud cloud;
  late StateStore store;
  late List<String> lines;

  // The two shortest resets, so that the test takes stay short.
  final resets = [...repo.seed.resets]
    ..sort((a, b) => a.transcript.length.compareTo(b.transcript.length));

  int naturalSeconds(ResetItem reset) =>
      (reset.transcript.split(RegExp(r'\s+')).length / 140 * 60 +
              2 * '\n\n'.allMatches(reset.transcript).length)
          .round();

  setUp(() async {
    cloud = await FakeCloud.start();
    lines = [];
    store = StateStore(
      D1Client(cloud, repo.site.cloudflare, token: 't'),
      now: () => _now,
    );
    await store.startRun('run-1', 'bootstrap');
  });

  AudioStudio studio() => AudioStudio(
    voice: repo.models.voice,
    speaker: GeminiVoice(
      BudgetGuard(
        http: cloud,
        store: store,
        caps: repo.models.caps,
        runId: 'run-1',
      ),
      apiKey: 'g-secret',
    ),
    encoder: FfmpegEncoder(repo.models.voice),
    log: RunLog(lines.add),
  );

  void takeOf(int seconds) => cloud.on(
    'generativelanguage.googleapis.com',
    (_) => geminiAudio(hum(seconds: seconds), seconds: seconds),
  );

  test('lists resets that have no recording of their current words', () {
    final done = resets.first;
    AudioRecord record({String? transcript, String? voice}) => AudioRecord(
      resetId: done.id,
      sha256: 'a' * 64,
      bytes: 1,
      durationSeconds: 1,
      voiceId: voice ?? repo.models.voice.voiceId,
      transcriptSha256: AudioStudio.wordsDigest(transcript ?? done.transcript),
    );
    List<String> missing(AudioRecord r) =>
        studio().missing(resets, [r]).map((r) => r.id).toList();
    expect(missing(record()), isNot(contains(done.id)));
    expect(missing(record()), hasLength(11));
    expect(missing(record(transcript: 'Old.')), contains(done.id));
    expect(missing(record(voice: 'someone-else')), contains(done.id));
  });

  test('records, encodes and measures a take', () async {
    final reset = resets.first;
    takeOf(naturalSeconds(reset));
    final clip = (await studio().record([reset])).clips.single;
    expect(clip.record.resetId, reset.id);
    expect(clip.record.durationSeconds, naturalSeconds(reset));
    expect(clip.record.sha256, AudioDigest.sha256Hex(clip.bytes));
    expect(clip.record.voiceId, 'steadyish-dry-warm-v1');
    expect(await store.audio(), isEmpty, reason: 'saved once it is live');
    expect(lines.single, startsWith('recorded id=${reset.id} seconds='));
  });

  test('throws a cut-off take away instead of shipping it', () async {
    takeOf(8);
    expect((await studio().record([resets.first])).clips, isEmpty);
    expect(lines, ['take_rejected id=${resets.first.id} reason=pace']);
  });

  test('keeps the finished clips when the money runs out', () async {
    final seconds = naturalSeconds(resets[1]);
    takeOf(seconds);
    final session = await studio().record(resets.take(5).toList());
    expect(session.clips.length, lessThanOrEqualTo(3));
    expect(session.stop, isNotNull);
    expect(lines.last, startsWith('recording_stopped reason='));
  });

  test('two failed takes in a row end the session', () async {
    var calls = 0;
    cloud.on('generativelanguage.googleapis.com', (_) {
      calls++;
      return jsonReply({'error': 'x'}, status: 500);
    });
    expect((await studio().record(resets.take(3).toList())).clips, isEmpty);
    expect(calls, 2);
    expect(lines.last, 'recording_stopped reason=repeated_failures');
  });

  test('a price list for the whole job, before any call', () {
    final estimate = AudioStudio.estimate(repo.seed.resets);
    expect(estimate, inInclusiveRange(300000, 1500000));
    expect(cloud.calls.where((c) => c.url.host.contains('google')), isEmpty);
  });
}
