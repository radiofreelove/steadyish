import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_edition.dart';
import 'support/fake_workers.dart';
import 'support/openssl.dart';

final _friday = DateTime.utc(2027, 1, 19, 11, 13);
final _site = repo.site;

void main() {
  late FakeCloud cloud;
  late FakeWorkers workers;
  late StateStore store;
  late DateTime now;
  late List<String> lines;
  late Ed25519Signer signer;
  late EditionKeyring keyring;

  setUp(() async {
    cloud = await FakeCloud.start();
    workers = FakeWorkers(cloud)
      ..serve('readsteadyish.com', [_site.cloudflare.editionWorker]);
    now = _friday;
    lines = [];
    signer = await Ed25519Signer.fromSeed(testSeed);
    keyring = await testKeyring();
    store = StateStore(
      D1Client(cloud, _site.cloudflare, token: 'cf-secret'),
      now: () => now,
    );
    await store.seedLifelines(repo.seed.lifelines, repo.watchPlans);
  });

  EditionPublisher publisher({
    Ed25519Signer? withSigner,
    HttpSender? http,
    int maxConcurrency = EditionPublisher.defaultMaxConcurrency,
  }) => EditionPublisher(
    http: http ?? cloud,
    store: store,
    deployer: CloudflareDeployer(
      http ?? cloud,
      _site.cloudflare,
      token: 'cf-secret',
      sleep: (_) async {},
    ),
    repo: repo,
    keyring: keyring,
    signer: withSigner ?? signer,
    log: RunLog(lines.add),
    now: () => now,
    sleep: (_) async {},
    maxConcurrency: maxConcurrency,
  );

  Clip clipFor(ResetItem reset, {String? transcript, int size = 2000}) {
    final bytes = Uint8List.fromList(
      List.generate(size, (i) => (i * 7 + reset.id.length) % 251),
    );
    return (
      record: AudioRecord(
        resetId: reset.id,
        sha256: AudioDigest.sha256Hex(bytes),
        bytes: bytes.length,
        durationSeconds: 180,
        voiceId: repo.models.voice.voiceId,
        transcriptSha256: AudioDigest.sha256Hex(
          utf8.encode(transcript ?? reset.transcript),
        ),
      ),
      bytes: bytes,
    );
  }

  Future<void> card(String id, String date) => store.saveCard(
    id: id,
    editionDate: date,
    card: sampleCard(id),
    audit: const {},
    status: ItemStatus.active,
  );

  group('publish', () {
    test('signs, deploys, reads it back and writes it down', () async {
      await publisher().publish(const []);
      final edition = (await readerSees(cloud, workers))!;
      expect(edition.publishedAt, _friday);
      expect(edition.editionDate, '2027-01-19');
      expect(edition.lifelines, hasLength(24));
      expect(edition.resets, hasLength(12));
      expect(edition.resets.every((r) => r.audio == null), isTrue);
      expect(edition.crisisHelplines.first.phoneOrSms, '988');
      final row = (await cloud.sql('SELECT * FROM editions')).single;
      expect(row['key_id'], '2027-01');
      expect(await store.lastPublishedAt(), _friday);
      expect(lines, [
        'published edition=2027-01-19 cards=0 lifelines=24 clips=0 files=1',
      ]);
    });

    test('shows live statuses and drops what was retired', () async {
      await store.saveLifelineState(
        'dollar-for',
        LifelineState(
          status: LiveStatus.open,
          note: WatchNote.open.text,
          failures: 0,
          lastCheckedAt: DateTime.utc(2027, 1, 18, 10, 17),
        ),
      );
      final script = repo.seed.shieldScripts.first.id;
      final reset = repo.seed.resets.first.id;
      for (final id in ['kesem', script, reset]) {
        await store.retire(id);
      }
      await publisher().publish(const []);
      final edition = (await readerSees(cloud, workers))!;
      final dollarFor = edition.lifelines.singleWhere(
        (l) => l.id == 'dollar-for',
      );
      expect(dollarFor.liveStatus, LiveStatus.open);
      expect(dollarFor.statusNote, WatchNote.open.text);
      expect(dollarFor.lastCheckedAt, DateTime.utc(2027, 1, 18, 10, 17));
      expect(edition.lifelines, hasLength(23));
      expect(edition.resets, hasLength(11));
      expect(edition.shieldScripts.any((s) => s.id == script), isFalse);
      expect(edition.retiredIds, unorderedEquals(['kesem', script, reset]));
    });

    test('carries the last seven days of cards, four at most', () async {
      await card('a-week-ago', '2027-01-12');
      await card('six-days-ago', '2027-01-13');
      for (final id in ['one', 'two', 'three', 'four']) {
        await card(id, '2027-01-19');
      }
      await publisher().publish(const []);
      final ids = (await readerSees(
        cloud,
        workers,
      ))!.weeklyDrop.map((c) => c.id);
      expect(ids, hasLength(4));
      expect(ids, isNot(contains('a-week-ago')));
      expect(ids, isNot(contains('six-days-ago')), reason: 'newest win');
    });

    test('serves a clip next to the edition and remembers it', () async {
      final reset = repo.seed.resets.first;
      final clip = clipFor(reset);
      expect(await store.audio(), isEmpty);
      await publisher().publish([clip]);
      final edition = (await readerSees(cloud, workers))!;
      final asset = edition.resets.first.audio!;
      expect(asset.sha256, clip.record.sha256);
      final reply = await cloud.send(HttpCall.get(Uri.parse(asset.url)));
      expect(reply.body, clip.bytes);
      expect(reply.headers['content-type'], 'audio/mp4');
      expect((await store.audio())[reset.id]!.sha256, clip.record.sha256);
    });

    test('never plays an old recording under new words', () async {
      final clip = clipFor(repo.seed.resets.first, transcript: 'Old words.');
      await publisher().publish([clip]);
      final edition = (await readerSees(cloud, workers))!;
      expect(edition.resets.first.audio, isNull);
      expect(workers.live[_site.cloudflare.editionWorker]!.files, hasLength(1));
    });

    test('refuses a key that readers do not trust yet', () async {
      final other = await Ed25519Signer.fromSeed(Uint8List(32));
      await expectLater(
        publisher(withSigner: other).publish(const []),
        throwsA(
          isA<PublishProblem>().having((p) => p.step, 'step', 'signing key'),
        ),
      );
      expect(workers.live, isEmpty);
    });

    test('a broken rule stops everything before the upload', () async {
      await store.saveLifelineState(
        'kesem',
        LifelineState(
          status: LiveStatus.open,
          note: 'Stay strong, warrior!',
          failures: 0,
          lastCheckedAt: now,
        ),
      );
      await expectLater(
        publisher().publish(const []),
        throwsA(isA<PublishProblem>().having((p) => p.step, 'step', 'rules')),
      );
      expect(workers.live, isEmpty);
      expect(lines.join(), isNot(contains('warrior')));
    });

    test('a database outage means no new edition', () async {
      cloud.databaseDown = true;
      await expectLater(
        publisher().publish(const []),
        throwsA(isA<D1Unavailable>()),
      );
      expect(workers.live, isEmpty);
    });

    test('an edition that never shows up is not written down', () async {
      cloud.on('readsteadyish.com', (_) => textReply('old copy'));
      await expectLater(
        publisher().publish(const []),
        throwsA(
          isA<DeployProblem>().having((p) => p.step, 'step', 'read back'),
        ),
      );
      expect(await store.lastPublishedAt(), isNull);
    });

    test('missing security headers are a failure too', () async {
      cloud.on(
        'readsteadyish.com',
        (call) => HttpReply(
          200,
          url: call.url,
          body: workers
              .live[_site.cloudflare.editionWorker]!
              .files[call.url.path]!,
        ),
      );
      await expectLater(
        publisher().publish(const []),
        throwsA(isA<DeployProblem>().having((p) => p.step, 'step', 'headers')),
      );
    });

    test(
      'a clock that runs backwards cannot replace a newer edition',
      () async {
        await publisher().publish(const []);
        now = _friday.subtract(const Duration(hours: 1));
        await expectLater(
          publisher().publish(const []),
          throwsA(
            isA<PublishProblem>().having((p) => p.step, 'step', 'self check'),
          ),
        );
      },
    );

    test('OpenSSL agrees that the signature is good', () async {
      await publisher().publish(const []);
      final file = workers
          .live[_site.cloudflare.editionWorker]!
          .files['/edition/v1/latest.json']!;
      expect(opensslVerifies(file, signer.publicKey), isTrue);
      expect(
        opensslVerifies(file, Uint8List.fromList(List.filled(32, 9))),
        isFalse,
      );
    });
  });

  group('the clips already live', () {
    late Clip clip;

    setUp(() async {
      clip = clipFor(repo.seed.resets.first);
      await publisher().publish([clip]);
    });

    test('come along on every deployment', () async {
      final clips = await publisher().liveClips();
      expect(clips.single.bytes, clip.bytes);
      now = now.add(const Duration(days: 3));
      await publisher().publish(clips);
      expect((await readerSees(cloud, workers))!.resets.first.audio, isNotNull);
    });

    test('a changed or missing clip stops an automatic run', () async {
      for (final reply in [
        textReply('something else'),
        HttpReply(404),
        HttpReply(503),
      ]) {
        cloud.on('readsteadyish.com', (_) => reply);
        await expectLater(
          publisher().liveClips(),
          throwsA(
            isA<PublishProblem>().having((p) => p.step, 'step', 'old clips'),
          ),
        );
      }
    });

    test('a person can go on without a clip that is gone for good', () async {
      cloud.on('readsteadyish.com', (_) => HttpReply(404));
      expect(await publisher().liveClips(skipGone: true), isEmpty);
      cloud.on('readsteadyish.com', (_) => HttpReply(503));
      await expectLater(
        publisher().liveClips(skipGone: true),
        throwsA(isA<PublishProblem>()),
        reason: 'a busy server is not proof that the clip is gone',
      );
    });
  });

  group('bounded concurrency and D1 batching', () {
    List<Clip> allClips() => [
      for (final reset in repo.seed.resets) clipFor(reset, size: 1024),
    ];

    List<HttpCall> d1Calls() => [
      for (final call in cloud.calls)
        if (call.url.path.contains('/d1/database/')) call,
    ];

    test('publish batches 4 D1 reads into 1 and 13 D1 writes into 1 while '
        'bounding read-back checks to 4 in flight', () async {
      final clips = allClips();
      expect(clips, hasLength(12));

      var inFlight = 0;
      var maxInFlight = 0;
      final delayingHttp = _InterceptingHttp(cloud, (call, next) async {
        if (call.url.host == 'readsteadyish.com' && call.method == 'GET') {
          inFlight++;
          maxInFlight = max(maxInFlight, inFlight);
          await Future<void>.delayed(const Duration(milliseconds: 35));
          try {
            return await next(call);
          } finally {
            inFlight--;
          }
        }
        return next(call);
      });

      cloud.calls.clear();
      final watch = Stopwatch()..start();
      await publisher(http: delayingHttp).publish(clips);
      watch.stop();

      final d1 = d1Calls();
      expect(
        d1,
        hasLength(2),
        reason: '1 batched snapshot read + 1 atomic edition+audio write',
      );
      final readBatch =
          (jsonDecode(utf8.decode(d1[0].body!))
                  as Map<String, Object?>)['batch']!
              as List<Object?>;
      final writeBatch =
          (jsonDecode(utf8.decode(d1[1].body!))
                  as Map<String, Object?>)['batch']!
              as List<Object?>;
      expect(readBatch, hasLength(4));
      expect(writeBatch, hasLength(13));
      expect(maxInFlight, 4);
      // 13 files * 35ms = 455ms serially; 4-way parallel finishes ~140ms.
      expect(
        watch.elapsedMilliseconds,
        lessThan(350),
        reason: 'parallel read-back must beat serial 13 * 35ms = 455ms',
      );
      expect((await store.audio()).length, 12);
    });

    test(
      'liveClips bounds clip downloads to 4, preserves order, batches D1 sync '
      'writes, and beats serial latency',
      () async {
        final clips = allClips();
        await publisher().publish(clips);
        // Wipe audio_assets so every clip is discovered from the live edition.
        await cloud.sql('DELETE FROM audio_assets');

        var inFlight = 0;
        var maxInFlight = 0;
        final clipOrder = [for (final c in clips) c.record.toAsset().url];
        final delayingHttp = _InterceptingHttp(cloud, (call, next) async {
          final index = clipOrder.indexOf('${call.url}');
          if (index != -1) {
            inFlight++;
            maxInFlight = max(maxInFlight, inFlight);
            // Reverse-ordered delays to prove output order still matches input.
            await Future<void>.delayed(
              Duration(milliseconds: 30 + (clips.length - index) * 2),
            );
            try {
              return await next(call);
            } finally {
              inFlight--;
            }
          }
          return next(call);
        });

        cloud.calls.clear();
        final watch = Stopwatch()..start();
        final fetched = await publisher(http: delayingHttp).liveClips();
        watch.stop();

        expect(
          [for (final c in fetched) c.record.resetId],
          [for (final c in clips) c.record.resetId],
        );
        expect(maxInFlight, 4);
        // 12 clips * >=32ms >= 384ms serially; 4-way parallel ~140ms.
        expect(
          watch.elapsedMilliseconds,
          lessThan(300),
          reason: 'parallel clip downloads must beat serial execution',
        );

        final d1 = d1Calls();
        expect(
          d1,
          hasLength(2),
          reason: '1 SELECT audio_assets + 1 batched 12-clip sync write',
        );
        final syncBatch =
            (jsonDecode(utf8.decode(d1[1].body!))
                    as Map<String, Object?>)['batch']!
                as List<Object?>;
        expect(syncBatch, hasLength(12));
        expect((await store.audio()).length, 12);
      },
    );

    test('liveClips with skipGone preserves order, logs gone clips, and only '
        'saves intact synced clips in one batch', () async {
      final clips = allClips().take(5).toList();
      await publisher().publish(clips);
      await cloud.sql('DELETE FROM audio_assets');

      final missingUrl = clips[2].record.toAsset().url;
      final http = _InterceptingHttp(cloud, (call, next) async {
        if ('${call.url}' == missingUrl) {
          return HttpReply(404, url: call.url);
        }
        return next(call);
      });

      lines.clear();
      cloud.calls.clear();
      final fetched = await publisher(http: http).liveClips(skipGone: true);

      expect(
        [for (final c in fetched) c.record.resetId],
        [
          clips[0].record.resetId,
          clips[1].record.resetId,
          clips[3].record.resetId,
          clips[4].record.resetId,
        ],
      );
      expect(lines, ['clip_gone id=${clips[2].record.resetId}']);
      final d1 = d1Calls();
      expect(d1, hasLength(2));
      final syncBatch =
          (jsonDecode(utf8.decode(d1[1].body!))
                  as Map<String, Object?>)['batch']!
              as List<Object?>;
      expect(syncBatch, hasLength(4));
    });
  });
}

final class _InterceptingHttp implements HttpSender {
  _InterceptingHttp(this._inner, this._handler);

  final HttpSender _inner;
  final Future<HttpReply> Function(
    HttpCall call,
    Future<HttpReply> Function(HttpCall) next,
  )
  _handler;

  @override
  Future<HttpReply> send(HttpCall call) => _handler(call, _inner.send);
}
