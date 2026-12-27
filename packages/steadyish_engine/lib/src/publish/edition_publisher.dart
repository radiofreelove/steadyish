import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../data/d1_client.dart';
import '../data/records.dart';
import '../data/state_store.dart';
import '../deploy/cf_direct.dart';
import '../deploy/headers_file.dart';
import '../deploy/live_check.dart';
import '../http/bounded_pool.dart';
import '../http/http_call.dart';

/// An edition that did not go out. The last one stays up.
final class PublishProblem implements Exception {
  /// Creates the error.
  const PublishProblem(this.step, this.reason);

  /// Step that failed.
  final String step;

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => 'Nothing was published. Stopped at $step: $reason';
}

/// A recorded reset and its file.
typedef Clip = ({AudioRecord record, Uint8List bytes});

/// Builds an edition, signs it, puts it online and reads it back.
final class EditionPublisher {
  /// Creates a publisher.
  ///
  /// [maxConcurrency] bounds how many clip downloads or read-back checks run
  /// at once.
  EditionPublisher({
    required this._http,
    required this._store,
    required this._deployer,
    required this._repo,
    required this._keyring,
    required this._signer,
    required this._log,
    required this._now,
    Future<void> Function(Duration)? sleep,
    int maxConcurrency = defaultMaxConcurrency,
  }) : _live = LiveCheck(_http, sleep: sleep),
       _maxConcurrency = maxConcurrency {
    if (maxConcurrency < 1) {
      throw ArgumentError.value(
        maxConcurrency,
        'maxConcurrency',
        'must be at least 1',
      );
    }
  }

  final HttpSender _http;
  final StateStore _store;
  final CloudflareDeployer _deployer;
  final RepoFiles _repo;
  final EditionKeyring _keyring;
  final Ed25519Signer _signer;
  final RunLog _log;
  final DateTime Function() _now;
  final LiveCheck _live;
  final int _maxConcurrency;

  /// Default cap on concurrent HTTP requests per host, matching
  /// `SafeHttpClient.maxConnectionsPerHost`.
  static const defaultMaxConcurrency = 4;

  /// A card stays up for seven days, the day it went out included.
  static const cardDays = 7;

  /// First edition date whose cards are still on show at [now].
  static String cardsSince(DateTime now) =>
      formatWireDate(now.toUtc().subtract(const Duration(days: cardDays - 1)));

  Uri get _feed => Uri.parse(_repo.site.editionFeedUrl);

  Future<VerifiedEdition?> _liveVerifiedEdition() async {
    final HttpReply reply;
    try {
      reply = await _http.send(HttpCall.get(_feed));
    } on HttpProblem {
      return null;
    }
    if (reply.status == 404 || !reply.ok) return null;
    try {
      return await EditionVerifier(trustedKeys: _keyring.keys)
          .verify(reply.body, watermark: const WatermarkGuard(), now: _now());
    } on EditionVerificationException {
      return null;
    }
  }

  /// Downloads every recorded clip from the live site and checks it.
  ///
  /// A deployment replaces all files at once, so each clip has to come along.
  /// Any clip that cannot be had stops the run. With [skipGone] a person says
  /// that a clip which is gone or damaged should be recorded again instead.
  Future<List<Clip>> liveClips({bool skipGone = false}) async {
    final storedFuture = _store.audio();
    final liveFuture = _liveVerifiedEdition();
    final Map<String, AudioRecord> stored;
    try {
      stored = await storedFuture;
    } catch (_) {
      await liveFuture.then<void>((_) {}, onError: (_, _) {});
      rethrow;
    }
    final live = await liveFuture;
    final records = {...stored};
    final fromLive = <String>{};
    if (live != null) {
      for (final reset in live.edition.resets) {
        final asset = reset.audio;
        if (asset == null) continue;
        final existing = stored[reset.id];
        if (existing == null || existing.sha256 != asset.sha256) {
          records[reset.id] = AudioRecord(
            resetId: reset.id,
            sha256: asset.sha256,
            bytes: asset.bytes,
            durationSeconds: asset.durationSeconds,
            voiceId: asset.voiceId,
            transcriptSha256: AudioDigest.sha256Hex(
              utf8.encode(reset.transcript),
            ),
          );
          fromLive.add(reset.id);
        }
      }
    }
    final ordered = records.values.toList(growable: false);
    final fetched = await mapBounded<AudioRecord, Clip?>(ordered, (
      record,
    ) async {
      final HttpReply reply;
      try {
        reply = await _http.send(HttpCall.get(Uri.parse(record.toAsset().url)));
      } on HttpProblem catch (problem) {
        throw PublishProblem('old clips', problem.kind.name);
      }
      final intact = reply.ok && AudioDigest.matches(reply.body, record.sha256);
      if (intact) {
        return (record: record, bytes: reply.body);
      }
      final gone = reply.ok || const {404, 410}.contains(reply.status);
      if (gone && skipGone) {
        return null;
      }
      throw PublishProblem(
        'old clips',
        reply.ok ? '${record.resetId} changed' : 'status ${reply.status}',
      );
    }, maxConcurrent: _maxConcurrency);
    final clips = <Clip>[];
    final synced = <AudioRecord>[];
    for (var i = 0; i < ordered.length; i++) {
      final clip = fetched[i];
      if (clip == null) {
        _log.event('clip_gone', {'id': ordered[i].resetId});
        continue;
      }
      if (fromLive.contains(clip.record.resetId)) {
        synced.add(clip.record);
      }
      clips.add(clip);
    }
    if (synced.isNotEmpty) {
      await _store.saveAudios(synced);
    }
    return clips;
  }

  /// Publishes an edition with [clips], and records them once they are live.
  Future<Edition> publish(List<Clip> clips) async {
    if (!sameBytes(_signer.publicKey, _keyring.keys[_keyring.activeKeyId]!)) {
      throw const PublishProblem(
        'signing key',
        'EDITION_SIGNING_KEY is not the active key in config/edition_keys.json',
      );
    }
    final now = _now().toUtc();
    DateTime? last;
    Edition edition;
    try {
      final snapshot = await _store.publishSnapshot(
        cardsSince: cardsSince(now),
      );
      last = snapshot.lastPublishedAt;
      edition = _assemble(clips, snapshot, now);
    } on D1Unavailable {
      if (clips.isEmpty) rethrow;
      final rescue = await _assembleRescue(clips);
      last = rescue.last;
      edition = rescue.edition;
    }
    final findings = RuleEngine.checkEdition(edition);
    if (findings.isNotEmpty) {
      throw PublishProblem(
        'rules',
        {for (final f in findings) f.rule.name}.join(', '),
      );
    }

    final envelope = await SignedEditionEnvelope.sign(
      edition,
      keyId: _keyring.activeKeyId,
      signer: _signer,
    );
    final file = utf8.encode(jsonEncode(envelope.toJson()));
    await _verify(file, WatermarkGuard(lastPublishedAt: last), 'self check');

    final used = {
      for (final reset in edition.resets)
        if (reset.audio case final asset?) asset.url,
    };
    final files = [
      AssetFile(_feed.path, file),
      for (final clip in clips)
        if (clip.record.toAsset().url case final url when used.contains(url))
          AssetFile(Uri.parse(url).path, clip.bytes),
    ];
    final headers = _repo.text('edge/edition_headers');
    await _deployer.deploy(
      worker: _repo.site.cloudflare.editionWorker,
      files: files,
      headers: headers,
      notFound: NotFoundHandling.none,
    );
    final expectedHeaders = HeadersFile.parse(headers);
    await forEachBounded(
      files,
      (asset) => _live.expect(
        _feed.resolve(asset.path),
        asset.bytes,
        headers: expectedHeaders,
      ),
      maxConcurrent: _maxConcurrency,
    );
    await _verify(file, const WatermarkGuard(), 'read back');

    await _store.savePublishedEdition(
      clips: [for (final clip in clips) clip.record],
      editionDate: edition.editionDate,
      publishedAt: edition.publishedAt,
      keyId: envelope.keyId,
      payloadSha256: AudioDigest.sha256Hex(envelope.payload),
      envelope: utf8.decode(file),
    );
    _log.event('published', {
      'edition': edition.editionDate,
      'cards': edition.weeklyDrop.length,
      'lifelines': edition.lifelines.length,
      'clips': used.length,
      'files': files.length,
    });
    return edition;
  }

  Future<({DateTime? last, Edition edition})> _assembleRescue(
    List<Clip> clips,
  ) async {
    final live = await _liveVerifiedEdition();
    final base =
        live?.edition ??
        _repo.seed.toEdition(
          publishedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        );
    final now = DateTime.parse(formatWireInstant(_now().toUtc()));
    final last = live?.edition.publishedAt;
    final publishedAt = last != null && !now.isAfter(last)
        ? last.add(const Duration(seconds: 1))
        : now;
    final recorded = {for (final clip in clips) clip.record.resetId: clip};
    final edition = Edition(
      editionDate: formatWireDate(publishedAt),
      publishedAt: publishedAt,
      weeklyDrop: base.weeklyDrop,
      lifelines: base.lifelines,
      resets: [
        for (final reset in base.resets)
          reset.withAudio(_clipFor(reset, recorded[reset.id])),
      ],
      shieldScripts: base.shieldScripts,
      stillUsPrompts: base.stillUsPrompts,
      crisisHelplines: crisisHelplines,
      retiredIds: base.retiredIds,
    );
    return (last: last, edition: Edition.fromJson(edition.toJson()));
  }

  Edition _assemble(List<Clip> clips, PublishSnapshot snapshot, DateTime now) {
    final retired = snapshot.retiredIds;
    final gone = retired.toSet();
    final states = snapshot.lifelineStates;
    final recorded = {for (final clip in clips) clip.record.resetId: clip};
    final seed = _repo.seed;
    final cards = snapshot.activeCards;

    final edition = Edition(
      editionDate: formatWireDate(now),
      // Whole seconds, because that is what the wire format carries.
      publishedAt: DateTime.parse(formatWireInstant(now)),
      weeklyDrop: [
        for (final card in cards.take(WireLimits.maxWeeklyDrop))
          WeeklyDropItem.fromReader(JsonReader(card, 'weekly_drop')),
      ],
      lifelines: [
        for (final lifeline in seed.lifelines)
          if (!gone.contains(lifeline.id))
            switch (states[lifeline.id]) {
              final state? => lifeline.withStatus(
                status: state.status,
                note: state.note,
                checkedAt: state.lastCheckedAt,
              ),
              null => lifeline,
            },
      ],
      resets: [
        for (final reset in seed.resets)
          if (!gone.contains(reset.id))
            reset.withAudio(_clipFor(reset, recorded[reset.id])),
      ],
      shieldScripts: [
        for (final script in seed.shieldScripts)
          if (!gone.contains(script.id)) script,
      ],
      stillUsPrompts: [
        for (final prompt in seed.stillUsPrompts)
          if (!gone.contains(prompt.id)) prompt,
      ],
      crisisHelplines: crisisHelplines,
      retiredIds: retired,
    );
    // Read it back through the parser that the apps use.
    return Edition.fromJson(edition.toJson());
  }

  /// The recording of a reset, but only if it says the current words.
  static AudioAsset? _clipFor(ResetItem reset, Clip? clip) =>
      clip != null &&
          clip.record.transcriptSha256 ==
              AudioDigest.sha256Hex(utf8.encode(reset.transcript))
      ? clip.record.toAsset()
      : null;

  Future<void> _verify(
    Uint8List file,
    WatermarkGuard watermark,
    String step,
  ) async {
    try {
      await EditionVerifier(trustedKeys: _keyring.keys)
          .verify(file, watermark: watermark, now: _now());
    } on EditionVerificationException catch (e) {
      throw PublishProblem(step, e.reason.wire);
    }
  }
}
