import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../check/repo_checks.dart';
import '../config/setting_problem.dart';
import 'check_sentence.dart';
import 'codegen_command.dart';
import 'engine.dart';
import 'engine_world.dart';
import 'wiki_export.dart';

/// Exit code for a wrong command or a missing setting.
const exitUsage = 64;

/// Runs one command and returns the exit code.
Future<int> runEngine(List<String> args, EngineWorld world) async {
  final engine = Engine(world);
  final runner = CommandRunner<int>(
    'steadyish_engine',
    'Keeps the field guide honest and builds each signed edition.',
  );
  _commands(engine).forEach(runner.addCommand);
  try {
    return await runner.run(args) ?? 0;
  } on UsageException catch (e) {
    world.err('$e');
    return exitUsage;
  } on SettingProblem catch (e) {
    world.err('$e');
    return exitUsage;
  }
}

final class _Cmd extends Command<int> {
  _Cmd(this.name, this.description, this._body, [ArgParser? options])
    : argParser = options ?? ArgParser();

  @override
  final String name;

  @override
  final String description;

  @override
  final ArgParser argParser;

  final Future<int> Function(ArgResults args, _Cmd self) _body;

  @override
  Future<int> run() => _body(argResults!, this);
}

List<Command<int>> _commands(Engine engine) => [
  _Cmd(
    'migrate',
    'Creates the D1 tables and copies the field guide into them.',
    (_, _) => engine.migrate(),
  ),
  _Cmd(
    'smoke',
    'Tries every service once with a tiny real request.',
    (_, _) => engine.smoke(),
  ),
  _Cmd(
    'run',
    'Finds stories and writes Weekly Drop cards.',
    (args, self) {
      final chosen = [
        if (args.flag('intake-only')) DropMode.intakeOnly,
        if (args.flag('shadow')) DropMode.shadow,
        if (args.flag('live')) DropMode.live,
      ];
      if (chosen.length != 1) {
        self.usageException('Pick one of --intake-only, --shadow or --live.');
      }
      return engine.drop(chosen.single);
    },
    ArgParser()
      ..addFlag(
        'intake-only',
        negatable: false,
        help: 'Read the feeds and stop. Free.',
      )
      ..addFlag(
        'shadow',
        negatable: false,
        help: 'Write cards for a person to read. Publish nothing.',
      )
      ..addFlag(
        'live',
        negatable: false,
        help: 'Write cards and publish. Needs AUTOPUBLISH_ENABLED=true.',
      ),
  ),
  _Cmd(
    'sweep',
    'Checks every program page and every citation.',
    (_, _) => engine.sweep(),
  ),
  _Cmd(
    'bootstrap-resets',
    'Records the resets that have no clip yet, a few a run.',
    (args, _) => engine.bootstrapResets(
      dryRun: args.flag('dry-run'),
      bootstrapDay: args.flag('allow-bootstrap-day-cap'),
    ),
    ArgParser()
      ..addFlag('dry-run', negatable: false, help: 'Print the price and stop.')
      ..addFlag(
        'allow-bootstrap-day-cap',
        negatable: false,
        help: 'Use the higher day cap meant for the first recordings.',
      ),
  ),
  _Cmd(
    'override',
    'Changes one thing by hand and publishes at once.',
    (args, self) {
      final id = args.option('id') ?? '';
      final note = args.option('note') ?? '';
      if (id.isEmpty || note.trim().isEmpty) {
        self.usageException('An override needs --id and --note.');
      }
      return switch (args.option('action')) {
        'retire' => engine.retire(id, note: note),
        'status' => engine.setStatus(
          id,
          status: args.option('status')!,
          note: note,
        ),
        'correct' => engine.correct(id, note: note),
        'rerender-audio' => engine.rerenderAudio(id, note: note),
        _ => self.usageException('An override needs --action.'),
      };
    },
    ArgParser()
      ..addOption(
        'action',
        allowed: ['retire', 'status', 'correct', 'rerender-audio'],
      )
      ..addOption('id', help: 'Program, card, reset, script or prompt.')
      ..addOption(
        'status',
        defaultsTo: LiveStatus.paused.wire,
        allowed: [...LiveStatus.values.map((s) => s.wire), 'active'],
        help: 'New status. "active" puts a card from a trial run on show.',
      )
      ..addOption('note', help: 'Why. Readers see it for status and correct.'),
  ),
  _Cmd(
    'publish-edition',
    'Signs and publishes the current content again.',
    (_, _) => engine.publishEdition(),
  ),
  _Cmd(
    'fetch-edition',
    'Downloads the live edition and checks its signature.',
    (args, _) => engine.fetchEdition(args.option('out')!),
    ArgParser()..addOption('out', defaultsTo: 'build/edition/latest.json'),
  ),
  _Cmd(
    'deploy-site',
    'Uploads the built website and reads every page back.',
    (args, _) => engine.deploySite(args.option('folder')!),
    ArgParser()..addOption('folder', defaultsTo: 'build/site'),
  ),
  _Cmd(
    'spend-report',
    'Prints what a month cost.',
    (args, _) => engine.spendReport(
      month: args.option('month'),
      checkThresholds: args.flag('check-thresholds'),
    ),
    ArgParser()
      ..addOption('month', help: 'Like 2027-01. The current month if left out.')
      ..addFlag(
        'check-thresholds',
        negatable: false,
        help: 'Open an issue at the warning level and at the hard stop.',
      ),
  ),
  _Cmd(
    'draft-reset',
    'Drafts a new spoken reset on your own computer, for you to edit.',
    (args, self) {
      final [moment, method, evidence] = [
        for (final name in ['moment', 'method', 'evidence'])
          args.option(name) ??
              self.usageException(
                'A draft needs --moment, --method and --evidence.',
              ),
      ];
      final seconds = int.tryParse(args.option('seconds')!);
      if (seconds == null || seconds < 60 || seconds > 200) {
        self.usageException('--seconds has to be between 60 and 200.');
      }
      return engine.draftReset(
        moment: moment,
        method: method,
        seconds: seconds,
        evidence: File(evidence),
        folder: Directory(args.option('out')!),
      );
    },
    ArgParser()
      ..addOption('moment', help: 'Where the listener is, in plain words.')
      ..addOption('method', help: 'What they do, like slow counted breathing.')
      ..addOption('seconds', defaultsTo: '120')
      ..addOption(
        'evidence',
        help: 'A text file. First line is the title, the rest is the text.',
      )
      ..addOption('out', defaultsTo: 'build/drafts'),
  ),
  _Cmd(
    'codegen',
    'Writes the Swift, Dart, CSS and test vector files from config/.',
    (args, _) => runCodegen(
      engine.world.repo,
      engine.world.out,
      check: args.flag('check'),
    ),
    ArgParser()
      ..addFlag('check', negatable: false, help: 'Compare, write nothing.'),
  ),
  _Cmd(
    'check',
    'Checks the docs, wiki, config, workflows and fonts against each other.',
    (_, _) => runRepoChecks(engine.world.repo, engine.world.out),
  ),
  _Cmd(
    'wiki-export',
    'Copies wiki/ into a folder, with links that work on the wiki.',
    (args, self) async => runWikiExport(
      engine.world.repo,
      Directory(args.option('out') ?? self.usageException('Needs --out.')),
      engine.world.out,
    ),
    ArgParser()..addOption('out', help: 'An empty folder or a wiki clone.'),
  ),
  _Cmd(
    'check-sentence',
    'Runs the tone rules on a sentence. No network, no keys.',
    (args, self) async {
      final out = engine.world.out;
      if (args.flag('example')) {
        for (final sentence in exampleSentences) {
          printVerdict(sentence, out);
        }
        return 0;
      }
      if (args.rest.isEmpty) {
        self.usageException('Pass a sentence in quotes, or --example.');
      }
      return printVerdict(args.rest.join(' '), out) ? 0 : 1;
    },
    ArgParser()..addFlag(
      'example',
      negatable: false,
      help: 'Show sentences that pass and sentences that do not.',
    ),
  ),
];
