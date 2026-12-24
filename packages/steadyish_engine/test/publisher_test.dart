import 'dart:convert';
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

  EditionPublisher publisher({Ed25519Signer? withSigner}) => EditionPublisher(
    http: cloud,
    store: store,
    deployer: CloudflareDeployer(
      cloud,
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
          isA<PublishProblem>().having((p) => p.step, 'step', 'read back'),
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
        throwsA(isA<PublishProblem>().having((p) => p.step, 'step', 'headers')),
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
}
