import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';

import '../config/repo_files.dart';
import '../http/http_call.dart';
import '../http/safe_http.dart';

/// A setting that is missing or wrong. The text says how to fix it.
final class SettingProblem implements Exception {
  /// Creates the error.
  const SettingProblem(this.reason);

  /// What to change. Never holds the setting itself.
  final String reason;

  @override
  String toString() => reason;
}

/// Everything outside the program: files, network, clock and terminal.
final class EngineWorld {
  /// Creates a world. Tests replace all of it.
  EngineWorld({
    required this.repo,
    required this.http,
    required this.env,
    required this.out,
    required this.err,
    required this.now,
    required this.sleep,
    EditionKeyring? keyring,
  }) : keyring = keyring ?? repo.keyring;

  /// The real one.
  factory EngineWorld.real() {
    final repo = RepoFiles.find();
    return EngineWorld(
      repo: repo,
      http: SafeHttpClient(
        pacer: HostPacer({
          ...SafeHttpClient.politeGaps,
          // The Google project is shared, so we stay well below its limit.
          Uri.parse(repo.models.triage.endpoint).host: Duration(
            milliseconds: 60000 ~/ repo.models.clientRpmLimit,
          ),
        }),
      ),
      env: Platform.environment,
      out: stdout.writeln,
      err: stderr.writeln,
      now: DateTime.timestamp,
      sleep: Future<void>.delayed,
    );
  }

  /// The repository.
  final RepoFiles repo;

  /// Keys that readers trust.
  final EditionKeyring keyring;

  /// The network.
  final HttpSender http;

  /// Environment variables.
  final Map<String, String> env;

  /// Prints a line.
  final void Function(String line) out;

  /// Prints a line about a problem.
  final void Function(String line) err;

  /// Current time in UTC.
  final DateTime Function() now;

  /// Waits.
  final Future<void> Function(Duration) sleep;

  /// Names of the secrets this program can use.
  static const secretNames = [
    'CLOUDFLARE_API_TOKEN',
    'EDITION_SIGNING_KEY',
    'GEMINI_API_KEY',
    'GITHUB_TOKEN',
  ];

  /// The variable called [name]. Throws [SettingProblem] when it is not set.
  String need(String name) => switch (env[name]) {
    final value? when value.trim().isNotEmpty => value,
    _ => throw SettingProblem(
      '$name is not set. In GitHub it lives in the environment secrets, which '
      'only runs on main can read.',
    ),
  };

  /// Whether runs may publish without a person.
  bool get autopublish => env['AUTOPUBLISH_ENABLED'] == 'true';
}
