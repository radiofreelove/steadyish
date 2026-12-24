@TestOn('linux || mac-os')
library;

import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// `tool/ios_scope.sh` decides whether the Macs run at all. If it said "none"
/// for the wrong change, an untested app would look tested.
void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('scope'));
  tearDown(() => folder.deleteSync(recursive: true));

  String scope(
    String event, {
    String branch = 'claude/topic',
    int openPullRequests = 0,
    List<String> files = const [],
    bool isOffline = false,
  }) {
    final gh = File('${folder.path}/gh')
      ..writeAsStringSync('''
#!/bin/sh
${isOffline ? 'exit 1' : ''}
case "\$1" in
  pr) echo $openPullRequests ;;
  api) printf '%s\\n' ${files.map((f) => "'$f'").join(' ')} ;;
esac
''');
    Process.runSync('chmod', ['+x', gh.path]);
    final run = Process.runSync(
      '${RepoFiles.find().root.path}/tool/ios_scope.sh',
      const [],
      environment: {
        'PATH': '${folder.path}:${Platform.environment['PATH']}',
        'EVENT': event,
        'BRANCH': branch,
        'NUMBER': '7',
        'GITHUB_REPOSITORY': 'someone/something',
      },
    );
    return run.exitCode == 0 ? '${run.stdout}'.trim() : 'failed';
  }

  test('main, a manual run and anything unknown get every screen', () {
    expect(scope('push', branch: 'main'), 'scope=full');
    expect(scope('workflow_dispatch'), 'scope=full');
    expect(scope('something_new'), 'scope=full');
  });

  test('a branch gets one phone, or nothing once a pull request is open', () {
    expect(scope('push'), 'scope=smoke');
    expect(scope('push', openPullRequests: 1), 'scope=none');
  });

  test('a pull request gets every screen if it can change the app', () {
    for (final file in [
      'ios/Steadyish/Views/Dock.swift',
      'config/resets_seed.json',
      'assets/fonts/fonts.json',
      'packages/steadyish_core/lib/codegen.dart',
      'test_vectors/crisis.json',
      'tool/ios_test.sh',
      '.github/workflows/ios-ci-release.yml',
      '.github/actions/setup-ios/action.yml',
    ]) {
      expect(
        scope('pull_request', files: ['README.md', file]),
        'scope=full',
        reason: file,
      );
    }
    expect(
      scope('pull_request', files: ['README.md', 'docs/faq.md']),
      'scope=none',
    );
  });

  test('it still tests when GitHub does not answer', () {
    expect(scope('pull_request', isOffline: true), 'scope=full');
    expect(scope('push', isOffline: true), 'scope=smoke');
  });
}
