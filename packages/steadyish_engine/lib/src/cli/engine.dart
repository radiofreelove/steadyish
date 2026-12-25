import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';

import '../ai/auditors.dart';
import '../ai/budget_guard.dart';
import '../ai/gemini_text.dart';
import '../ai/gemini_voice.dart';
import '../ai/prompts.dart';
import '../alerts/github_issues.dart';
import '../alerts/run_log.dart';
import '../alerts/spend_watch.dart';
import '../audio/audio_studio.dart';
import '../audio/ffmpeg_encoder.dart';
import '../config/repo_files.dart';
import '../config/setting_problem.dart';
import '../data/d1_client.dart';
import '../data/records.dart';
import '../data/state_store.dart';
import '../deploy/cf_direct.dart';
import '../deploy/site_deployer.dart';
import '../http/http_call.dart';
import '../pipeline/drop_run.dart';
import '../pipeline/job.dart';
import '../publish/edition_publisher.dart';
import '../sources/crossref.dart';
import '../sources/source_reader.dart';
import '../watchdog/grant_watchdog.dart';
import 'draft_reset.dart';
import 'engine_world.dart';

/// How far a drop run goes.
enum DropMode {
  /// Reads the feeds and stops. Free.
  intakeOnly,

  /// Writes cards and keeps them out of sight.
  shadow,

  /// Writes cards and publishes them.
  live,
}

/// Every job, wired together.
///
/// Parts are built on first use, so a command only needs the secrets that it
/// really works with.
final class Engine {
  /// Creates an engine in [world].
  Engine(this.world);

  /// Files, network, clock and terminal.
  final EngineWorld world;

  RepoFiles get _repo => world.repo;

  /// Name of this run. In GitHub it leads back to the build log.
  late final String runId = switch (world.env['GITHUB_RUN_ID']) {
    final id? => 'gh-$id-${world.env['GITHUB_RUN_ATTEMPT'] ?? '1'}',
    null => 'local-${world.now().millisecondsSinceEpoch}',
  };

  /// The public log.
  late final RunLog log = RunLog(
    world.out,
    secrets: [
      for (final name in EngineWorld.secretNames)
        if (world.env[name] case final value?) ...value.trim().split('\n'),
    ],
  );

  late final StateStore _store = StateStore(
    D1Client(
      world.http,
      _repo.site.cloudflare,
      token: world.need('CLOUDFLARE_API_TOKEN'),
    ),
    now: world.now,
  );

  late final JobRunner _jobs = JobRunner(store: _store, log: log, runId: runId);

  late final GitHubIssues _issues = GitHubIssues(
    world.http,
    log,
    repository:
        world.env['GITHUB_REPOSITORY'] ??
        Uri.parse(_repo.site.repositoryUrl).path.substring(1),
    token: world.env['GITHUB_TOKEN'],
  );

  late final SpendWatch _spending = SpendWatch(
    store: _store,
    issues: _issues,
    caps: _repo.models.caps,
    now: world.now,
  );

  late final CloudflareDeployer _deployer = CloudflareDeployer(
    world.http,
    _repo.site.cloudflare,
    token: world.need('CLOUDFLARE_API_TOKEN'),
    sleep: world.sleep,
  );

  late final CrossrefCheck _crossref = CrossrefCheck(
    world.http,
    sleep: world.sleep,
  );

  BudgetGuard _guard({bool bootstrapDay = false}) => BudgetGuard(
    http: world.http,
    store: _store,
    caps: _repo.models.caps,
    runId: runId,
    bootstrapDay: bootstrapDay,
  );

  AudioStudio _studio(BudgetGuard guard) => AudioStudio(
    voice: _repo.models.voice,
    speaker: GeminiVoice(guard, apiKey: world.need('GEMINI_API_KEY')),
    encoder: FfmpegEncoder(_repo.models.voice),
    log: log,
  );

  Future<EditionPublisher> _publisher() async => EditionPublisher(
    http: world.http,
    store: _store,
    deployer: _deployer,
    repo: _repo,
    keyring: world.keyring,
    signer: await _signer(),
    log: log,
    now: world.now,
    sleep: world.sleep,
  );

  Future<Ed25519Signer> _signer() async {
    final pem = world.need('EDITION_SIGNING_KEY');
    try {
      return await Ed25519Signer.fromPkcs8Pem(pem);
    } on FormatException catch (e) {
      throw SettingProblem('EDITION_SIGNING_KEY: ${e.message}');
    }
  }

  Future<void> _publishWithCurrentClips() async {
    final publisher = await _publisher();
    await publisher.publish(await publisher.liveClips());
  }

  // ------------------------------------------------------------------ jobs

  /// Creates the tables and copies the field guide into them.
  Future<int> migrate() async {
    final d1 = D1Client(
      world.http,
      _repo.site.cloudflare,
      token: world.need('CLOUDFLARE_API_TOKEN'),
    );
    try {
      for (final path in _repo.list('migrations', suffix: '.sql')) {
        await d1.migrate(_repo.text(path));
      }
      await _store.seedLifelines(_repo.seed.lifelines, _repo.watchPlans);
      log.event('migrated', {'lifelines': _repo.seed.lifelines.length});
      return 0;
    } on D1Unavailable catch (e) {
      world.err('$e');
      return 1;
    }
  }

  /// The twice-weekly run.
  Future<int> drop(DropMode mode) {
    if (mode == DropMode.live && !world.autopublish) {
      throw const SettingProblem(
        'AUTOPUBLISH_ENABLED is not "true", so nothing may publish itself. '
        'Use --shadow, or change the repository variable.',
      );
    }
    final live = mode == DropMode.live;
    final guard = _guard();
    // Ask for the keys first. A run that finds out halfway wastes money.
    final keys = mode == DropMode.intakeOnly
        ? ''
        : world.need('GEMINI_API_KEY');
    if (live) world.need('EDITION_SIGNING_KEY');
    return _jobs.run('drop', () async {
      final purged = await _store.purgeSourceText();
      final run = DropRun(
        repo: _repo,
        store: _store,
        reader: SourceReader(world.http, today: world.now()),
        crossref: _crossref,
        writer: GeminiText(guard, apiKey: keys),
        auditors: Auditors(
          guard,
          _repo,
          cloudflareToken: world.need('CLOUDFLARE_API_TOKEN'),
        ),
        log: log,
        now: world.now,
      );
      final tally = {...await run.intake(), 'purged': purged};
      if (mode == DropMode.intakeOnly) {
        return (tally: tally, stop: null, note: null);
      }
      final written = await run.write(live: live);
      await _spending.check(written.stop);
      if (live) await _publishWithCurrentClips();
      // The guide is out. A person still has to hear that writing is broken.
      if (written.trouble case final trouble?) throw trouble;
      return (
        tally: {...tally, ...written.tally},
        stop: written.stop,
        note: null,
      );
    });
  }

  /// The Monday look at every program and every citation.
  Future<int> sweep() => _jobs.run('sweep', () async {
    await _store.seedLifelines(_repo.seed.lifelines, _repo.watchPlans);
    final retired = (await _store.retiredIds()).toSet();
    final verdicts =
        await GrantWatchdog(
          http: world.http,
          store: _store,
          issues: _issues,
          log: log,
          plans: _repo.watchPlans,
          now: world.now,
          sleep: world.sleep,
        ).sweep([
          for (final lifeline in _repo.seed.lifelines)
            if (!retired.contains(lifeline.id)) lifeline,
        ]);
    final fallen =
        await CitationWatch(
          crossref: _crossref,
          store: _store,
          issues: _issues,
        ).check(
          resets: [
            for (final reset in _repo.seed.resets)
              if (!retired.contains(reset.id)) reset,
          ],
          cardsSince: EditionPublisher.cardsSince(world.now()),
        );
    final purged = await _store.purgeSourceText();
    if (world.autopublish) await _publishWithCurrentClips();
    return (
      tally: {...verdicts, 'retractions': fallen, 'purged': purged},
      stop: null,
      note: null,
    );
  });

  /// Records the resets, a few clips a run.
  Future<int> bootstrapResets({
    required bool dryRun,
    required bool bootstrapDay,
  }) async {
    final perRun = _repo.models.caps.maxTtsClipsPerRun;
    if (dryRun) {
      _printEstimate(perRun);
      return 0;
    }
    final studio = _studio(_guard(bootstrapDay: bootstrapDay));
    final publisher = await _publisher();
    return _jobs.run('bootstrap', () async {
      final have = await publisher.liveClips(skipGone: true);
      final retired = (await _store.retiredIds()).toSet();
      final todo = studio.missing([
        for (final reset in _repo.seed.resets)
          if (!retired.contains(reset.id)) reset,
      ], have.map((c) => c.record));
      final session = await studio.record(todo.take(perRun).toList());
      if (session.clips.isNotEmpty) {
        await publisher.publish(_replace(have, session.clips));
      }
      await _spending.check(session.stop);
      if (todo.isNotEmpty && session.clips.isEmpty) {
        throw const JobProblem('No clip came out usable. Nothing changed.');
      }
      if (session.clips.isEmpty) {
        await publisher.publish(have);
      }
      return (
        tally: {
          'recorded': session.clips.length,
          'left': todo.length - session.clips.length,
        },
        stop: session.stop,
        note: null,
      );
    });
  }

  static List<Clip> _replace(List<Clip> have, List<Clip> fresh) {
    final ids = {for (final clip in fresh) clip.record.resetId};
    return [
      for (final clip in have)
        if (!ids.contains(clip.record.resetId)) clip,
      ...fresh,
    ];
  }

  void _printEstimate(int perRun) {
    final resets = _repo.seed.resets;
    final costs = {
      for (final reset in resets) reset.id: AudioStudio.estimate([reset]),
    };
    final total = costs.values.fold(0, (a, b) => a + b);
    world.out(
      '${resets.length} clips to record, $perRun a run, '
      'about ${_cents(total)} in all.',
    );
    for (final MapEntry(:key, :value) in costs.entries) {
      world.out('  ${key.padRight(28)} about ${_cents(value)}');
    }
  }

  static String _cents(int microUsd) =>
      '\$${(microUsd / 1000000).toStringAsFixed(2)}';

  /// Publishes the current content again, for example after a config change.
  Future<int> publishEdition() => _jobs.run('override', () async {
    await _publishWithCurrentClips();
    return (tally: <String, int>{}, stop: null, note: 'Published by hand.');
  });

  /// Puts the website in [folder] online and checks both of its addresses.
  Future<int> deploySite(String folder) async {
    try {
      await SiteDeployer(
        http: world.http,
        deployer: _deployer,
        repo: _repo,
        log: log,
        sleep: world.sleep,
      ).deploy(Directory(folder));
      return 0;
    } on DeployProblem catch (e) {
      world.err('$e');
      return 1;
    }
  }

  // -------------------------------------------------------------- override

  /// Takes [id] out of every future edition.
  Future<int> retire(String id, {required String note}) =>
      _override('retire', id, note, () async {
        final known =
            _seedIds.contains(id) ||
            await _store.card(id) != null ||
            (await _store.retiredIds()).contains(id);
        if (!known) throw JobProblem('There is nothing with the id "$id".');
        await _store.retire(id);
        await _publishWithCurrentClips();
      });

  Iterable<String> get _seedIds => [
    ..._repo.seed.lifelines.map((i) => i.id),
    ..._repo.seed.resets.map((i) => i.id),
    ..._repo.seed.shieldScripts.map((i) => i.id),
    ..._repo.seed.stillUsPrompts.map((i) => i.id),
  ];

  /// Sets the status of a program by hand, or puts a trial card on show.
  Future<int> setStatus(
    String id, {
    required String status,
    required String note,
  }) {
    if (id.startsWith('drop-')) {
      if (status != ItemStatus.active.name) {
        throw const SettingProblem(
          'A card can only become "active". To take one down, use retire.',
        );
      }
      return _override('status', id, note, () async {
        if (!await _store.promote(id)) {
          throw JobProblem('No card from a trial run has the id "$id".');
        }
        await _publishWithCurrentClips();
      });
    }
    final wanted = tryParseWire(LiveStatus.values, status);
    if (wanted == null) {
      throw SettingProblem(
        'Use one of these: ${LiveStatus.values.map((s) => s.wire).join(', ')}.',
      );
    }
    if (!_repo.seed.lifelines.any((l) => l.id == id)) {
      throw SettingProblem('There is no program with the id "$id".');
    }
    _checkWords(note, 140);
    return _override('status', id, note, () async {
      await _store.seedLifelines(_repo.seed.lifelines, _repo.watchPlans);
      await _store.saveLifelineState(
        id,
        LifelineState(
          status: wanted,
          note: note,
          failures: 0,
          lastCheckedAt: world.now(),
        ),
      );
      await _publishWithCurrentClips();
    });
  }

  /// Replaces the skeptic note of a card with a correction.
  Future<int> correct(String id, {required String note}) {
    if (!id.startsWith('drop-')) {
      throw const SettingProblem(
        'Only Weekly Drop cards are corrected here. Everything else lives in '
        'config/ and changes with a pull request.',
      );
    }
    _checkWords(note, 500);
    return _override('correct', id, note, () async {
      final card = await _store.card(id);
      if (card == null) throw JobProblem('No live card has the id "$id".');
      await _store.replaceCard(id, {...card, 'skeptic_note': note});
      await _publishWithCurrentClips();
    });
  }

  /// Records one reset again.
  Future<int> rerenderAudio(String id, {required String note}) async {
    final reset = _repo.seed.resets.where((r) => r.id == id).firstOrNull;
    if (reset == null) {
      throw SettingProblem('There is no reset with the id "$id".');
    }
    final studio = _studio(_guard());
    final publisher = await _publisher();
    return _override('rerender-audio', id, note, () async {
      if ((await _store.retiredIds()).contains(id)) {
        throw JobProblem('Reset "$id" is retired.');
      }
      final have = await publisher.liveClips(skipGone: true);
      final session = await studio.record([reset]);
      if (session.clips.isNotEmpty) {
        await publisher.publish(_replace(have, session.clips));
      }
      await _spending.check(session.stop);
      if (session.clips.isEmpty) {
        throw const JobProblem('The new take was not usable. Nothing changed.');
      }
    });
  }

  void _checkWords(String text, int maxLength) {
    final findings = RuleEngine.checkSentence(text);
    if (text.length > maxLength || findings.isNotEmpty) {
      throw SettingProblem(
        findings.isEmpty
            ? 'Keep the note under $maxLength characters.'
            : 'Readers will see this note, and it breaks a rule: '
                  '${findings.first.rule.name}.',
      );
    }
  }

  Future<int> _override(
    String action,
    String id,
    String note,
    Future<void> Function() body,
  ) => _jobs.run('override', () async {
    await body();
    log.event('override', {'action': action, 'id': id});
    return (tally: {action: 1}, stop: null, note: note);
  });

  // ----------------------------------------------------------------- money

  /// Prints what a month cost. Can also open issues at the thresholds.
  Future<int> spendReport({
    required String? month,
    required bool checkThresholds,
  }) async {
    final caps = _repo.models.caps;
    final shown = month ?? formatWireDate(world.now()).substring(0, 7);
    if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(shown)) {
      throw const SettingProblem('Write the month like 2027-01.');
    }
    try {
      final stages = await _store.spendByStage(shown);
      world.out('Spending in $shown');
      for (final s in stages) {
        world.out(
          '  ${s.modelId.padRight(24)} ${s.stage.padRight(12)} '
          '${'${s.calls}'.padLeft(5)} calls  '
          '${formatMicroUsd(s.costMicroUsd)}',
        );
      }
      final total = stages.fold(0, (sum, s) => sum + s.costMicroUsd);
      world.out(
        '  Total ${formatMicroUsd(total)} of '
        '${formatMicroUsd(caps.monthlyHardStopMicroUsd)}. '
        'The warning comes at ${formatMicroUsd(caps.monthlyWarnMicroUsd)}.',
      );
      final totals = checkThresholds
          ? await _spending.check()
          : await _store.spendTotals();
      world
        ..out(
          '  Today ${formatMicroUsd(totals.today)} of '
          '${formatMicroUsd(caps.dailyHardStopMicroUsd)}.',
        )
        ..out(
          '  Workers AI today ${await _store.neuronsToday()} of '
          '${caps.dailyNeuronSoftStop} neurons.',
        );
      return 0;
    } on D1Unavailable catch (e) {
      world.err('$e');
      return 1;
    }
  }

  // -------------------------------------------------------------- new resets

  /// Drafts a spoken reset into [folder] for a person to edit.
  ///
  /// Only on a person's own computer: a public build log is no place for words
  /// nobody has read yet.
  Future<int> draftReset({
    required String moment,
    required String method,
    required int seconds,
    required File evidence,
    required Directory folder,
  }) async {
    if (world.env['GITHUB_ACTIONS'] == 'true') {
      throw const SettingProblem('Draft on your own computer, not in a build.');
    }
    if (!evidence.existsSync()) {
      throw SettingProblem('${evidence.path} does not exist.');
    }
    final writer = GeminiText(_guard(), apiKey: world.need('GEMINI_API_KEY'));
    try {
      final draft = await ResetDrafter(writer, _repo).draft(
        moment: moment,
        method: method,
        seconds: seconds,
        evidence: evidence.readAsStringSync(),
      );
      final file = ResetDrafter.save(draft, folder, world.now());
      final broken = (draft['rules_still_broken']! as List).length;
      world.out(
        broken == 0
            ? 'Draft in ${file.path}. Read it out loud before you keep it.'
            : 'Draft in ${file.path}. It still breaks $broken rules.',
      );
      return broken == 0 ? 0 : 1;
    } on Exception catch (error) {
      world.err(JobRunner.safeReason(error));
      return 1;
    }
  }

  // ----------------------------------------------------------------- smoke

  /// Tries every service once with a tiny real request.
  Future<int> smoke() async {
    final signer = await _signer();
    final guard = _guard();
    final writer = GeminiText(guard, apiKey: world.need('GEMINI_API_KEY'));
    final voice = GeminiVoice(guard, apiKey: world.need('GEMINI_API_KEY'));
    final auditors = Auditors(
      guard,
      _repo,
      cloudflareToken: world.need('CLOUDFLARE_API_TOKEN'),
    );
    final sample = SourceCandidate(
      sourceId: 'smoke',
      url: 'https://doi.org/10.0000/smoke',
      title: 'A phone program for partners of people with cancer',
      text: _smokeText,
      publisher: 'Smoke Test',
      publishedOn: world.now(),
      kind: SourceKind.study,
    );
    var failed = 0;
    Future<void> step(String name, Future<bool> Function() body) async {
      try {
        final ok = await body();
        if (!ok) failed++;
        log.event('smoke', {'step': name, 'ok': ok});
      } on Exception catch (error) {
        failed++;
        log
          ..event('smoke', {'step': name, 'ok': false})
          ..say(JobRunner.safeReason(error));
        if (error is AiProblem &&
            name.startsWith('audit') &&
            error.reason.contains('403')) {
          log.say(
            'Cloudflare refused /ai/run. Add the permission "Workers AI: Edit" '
            'to the API token.',
          );
        }
      }
    }

    return _jobs.run('watchdog', () async {
      await step('database', () async {
        await _store.spendTotals();
        return true;
      });
      await step(
        'signing_key',
        () async =>
            base64Encode(signer.publicKey) ==
            base64Encode(world.keyring.keys[world.keyring.activeKeyId]!),
      );
      await step('text_model', () async {
        await writer.ask(
          _repo.models.triage,
          Prompt.load(_repo, PromptName.triage),
          stage: 'smoke',
          values: {
            'today': formatWireDate(world.now()),
            'publisher': sample.publisher,
            'title': sample.title,
            'published_on': formatWireDate(sample.publishedOn),
            'text': sample.text,
          },
        );
        return true;
      });
      await step('voice_model', () async {
        final take = await voice.speak(
          _repo.models.voice,
          transcript: 'Testing. One, two, three.',
          stage: 'smoke',
          maxSeconds: 12,
        );
        final clip = await FfmpegEncoder(_repo.models.voice).encode(take);
        return clip.durationSeconds > 0;
      });
      await step('audit_quotes', () async {
        final verdict = await auditors.quotes(sample, _smokeCard);
        return verdict.modelId == _repo.models.auditQuotes.primary.modelId;
      });
      await step('audit_skeptic_safety', () async {
        final verdict = await auditors.skepticSafety(sample, _smokeCard);
        return verdict.modelId ==
            _repo.models.auditSkepticSafety.primary.modelId;
      });
      if (failed > 0) throw JobProblem('$failed of 6 checks failed.');
      return (tally: {'checks': 6}, stop: null, note: 'smoke');
    });
  }

  static const _smokeText =
      'We called 40 partners of adults with cancer once a week for six weeks. '
      'Sleep did not change. Partners said the calls were short enough.';
  static const _smokeCard =
      '{"headline":"Weekly calls did not change how partners slept."}';

  // ----------------------------------------------------------------- fetch

  /// Saves the live edition to [path], once its signature checks out.
  Future<int> fetchEdition(String path) async {
    try {
      final reply = await world.http.send(
        HttpCall.get(Uri.parse(_repo.site.editionFeedUrl)),
      );
      if (reply.status == 404) {
        world.out('No edition is live yet.');
        return 0;
      }
      final verified = await EditionVerifier(trustedKeys: world.keyring.keys)
          .verify(
            reply.ok ? reply.body : const [],
            watermark: const WatermarkGuard(),
            now: world.now(),
          );
      File(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(reply.body);
      log.event('fetched', {'edition': verified.edition.editionDate});
      return 0;
    } on EditionVerificationException catch (e) {
      world.err('The live edition did not pass: ${e.reason.wire}.');
      return 1;
    } on HttpProblem catch (e) {
      world.err('The live edition could not be read: ${e.kind.name}.');
      return 1;
    }
  }
}
