import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../data/records.dart';
import '../data/state_store.dart';
import '../deploy/cf_direct.dart';
import '../deploy/headers_file.dart';
import '../deploy/live_check.dart';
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
  }) : _live = LiveCheck(_http, sleep: sleep);

  final HttpSender _http;
  final StateStore _store;
  final CloudflareDeployer _deployer;
  final RepoFiles _repo;
  final EditionKeyring _keyring;
  final Ed25519Signer _signer;
  final RunLog _log;
  final DateTime Function() _now;
  final LiveCheck _live;

  /// A card stays up for seven days, the day it went out included.
  static const cardDays = 7;

  /// First edition date whose cards are still on show at [now].
  static String cardsSince(DateTime now) =>
      formatWireDate(now.toUtc().subtract(const Duration(days: cardDays - 1)));

  Uri get _feed => Uri.parse(_repo.site.editionFeedUrl);

  /// Downloads every recorded clip from the live site and checks it.
  ///
  /// A deployment replaces all files at once, so each clip has to come along.
  /// Any clip that cannot be had stops the run. With [skipGone] a person says
  /// that a clip which is gone or damaged should be recorded again instead.
  Future<List<Clip>> liveClips({bool skipGone = false}) async {
    final clips = <Clip>[];
    for (final record in (await _store.audio()).values) {
      final HttpReply reply;
      try {
        reply = await _http.send(HttpCall.get(Uri.parse(record.toAsset().url)));
      } on HttpProblem catch (problem) {
        throw PublishProblem('old clips', problem.kind.name);
      }
      final intact = reply.ok && AudioDigest.matches(reply.body, record.sha256);
      if (intact) {
        clips.add((record: record, bytes: reply.body));
        continue;
      }
      final gone = reply.ok || const {404, 410}.contains(reply.status);
      if (gone && skipGone) {
        _log.event('clip_gone', {'id': record.resetId});
        continue;
      }
      throw PublishProblem(
        'old clips',
        reply.ok ? '${record.resetId} changed' : 'status ${reply.status}',
      );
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
    final last = await _store.lastPublishedAt();
    final edition = await _assemble(clips);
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
    for (final file in files) {
      await _live.expect(
        _feed.resolve(file.path),
        file.bytes,
        headers: HeadersFile.parse(headers),
      );
    }
    await _verify(file, const WatermarkGuard(), 'read back');

    for (final clip in clips) {
      await _store.saveAudio(clip.record);
    }
    await _store.saveEdition(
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

  Future<Edition> _assemble(List<Clip> clips) async {
    final now = _now().toUtc();
    final retired = await _store.retiredIds();
    final gone = retired.toSet();
    final states = await _store.lifelineStates();
    final recorded = {for (final clip in clips) clip.record.resetId: clip};
    final seed = _repo.seed;
    final cards = await _store.activeCards(since: cardsSince(now));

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
