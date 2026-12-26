@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// `tool/branch_protection.sh` syncs and verifies GitHub ruleset 30287277
/// against `config/branch_protection.json`.
void main() {
  late Directory folder;
  setUp(
    () => folder = Directory.systemTemp.createTempSync('branch_protection'),
  );
  tearDown(() => folder.deleteSync(recursive: true));

  Map<String, Object?> policyJson() =>
      jsonDecode(RepoFiles.find().text('config/branch_protection.json'))
          as Map<String, Object?>;

  ProcessResult runScript(
    List<String> args, {
    Map<String, Object?>? liveResponse,
    int ghExitCode = 0,
  }) {
    final liveFile = File('${folder.path}/live.json');
    if (liveResponse != null) {
      liveFile.writeAsStringSync(jsonEncode(liveResponse));
    }
    final requestLog = File('${folder.path}/request.json');
    final argsLog = File('${folder.path}/args.txt');
    final gh = File('${folder.path}/gh')
      ..writeAsStringSync('''
#!/usr/bin/env bash
set -euo pipefail
printf '%s\\n' "\$@" >"${argsLog.path}"
if [ "$ghExitCode" -ne 0 ]; then
  echo "simulated gh failure" >&2
  exit $ghExitCode
fi
is_put=0
for arg in "\$@"; do
  if [ "\$arg" = "PUT" ]; then
    is_put=1
  fi
done
if [ "\$is_put" -eq 1 ]; then
  cat >"${requestLog.path}"
  cat "${requestLog.path}"
else
  cat "${liveFile.path}"
fi
''');
    Process.runSync('chmod', ['+x', gh.path]);
    return Process.runSync(
      '${RepoFiles.find().root.path}/tool/branch_protection.sh',
      args,
      environment: {'PATH': '${folder.path}:${Platform.environment['PATH']}'},
    );
  }

  test('--check passes when live ruleset matches with extra metadata', () {
    final ruleset = Map<String, Object?>.from(
      policyJson()['ruleset']! as Map<String, Object?>,
    );
    final rules = (ruleset['rules']! as List<Object?>).reversed.toList();
    final live = {
      'id': 30287277,
      'node_id': 'RRS_example',
      'source_type': 'Repository',
      'source': 'radiofreelove/steadyish',
      'current_user_can_bypass': 'pull_requests_only',
      'created_at': '2026-12-01T00:00:00Z',
      'updated_at': '2026-12-26T00:00:00Z',
      ...ruleset,
      'rules': rules,
    };

    final result = runScript(['--check'], liveResponse: live);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final calledArgs = File('${folder.path}/args.txt').readAsStringSync();
    expect(
      calledArgs,
      contains('repos/radiofreelove/steadyish/rulesets/30287277'),
    );
  });

  test('--check fails with diff when live ruleset drifts', () {
    final live =
        jsonDecode(jsonEncode(policyJson()['ruleset'])) as Map<String, Object?>;
    final rules = live['rules']! as List<Object?>;
    for (final rule in rules) {
      final map = rule! as Map<String, Object?>;
      if (map['type'] == 'required_status_checks') {
        final params = map['parameters']! as Map<String, Object?>;
        params['strict_required_status_checks_policy'] = false;
        params['required_status_checks'] = [
          {'context': 'All checks', 'integration_id': 15368},
        ];
      }
      if (map['type'] == 'pull_request') {
        final params = map['parameters']! as Map<String, Object?>;
        params['required_approving_review_count'] = 0;
        params['require_code_owner_review'] = false;
      }
    }
    live['bypass_actors'] = const <Object?>[];

    final result = runScript(['--check'], liveResponse: live);
    expect(result.exitCode, isNot(0));
    expect('${result.stderr}', contains('drift detected'));
    expect('${result.stderr}', contains('iOS checks'));
  });

  test('--apply PUTs the declarative ruleset payload to ruleset 30287277', () {
    final result = runScript(['--apply']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final calledArgs = File('${folder.path}/args.txt').readAsStringSync();
    expect(calledArgs, contains('PUT'));
    expect(
      calledArgs,
      contains('repos/radiofreelove/steadyish/rulesets/30287277'),
    );

    final sent = jsonDecode(
      File('${folder.path}/request.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(sent, policyJson()['ruleset']);
  });

  test('fails cleanly on missing mode or gh API error', () {
    expect(runScript(const []).exitCode, 2);
    expect(runScript(['--check', '--apply']).exitCode, 2);
    expect(runScript(['--check'], ghExitCode: 1).exitCode, isNot(0));
  });
}
