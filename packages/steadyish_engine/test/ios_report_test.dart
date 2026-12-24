@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// `tool/ios_report.py` is how anyone without a Mac sees what the simulator
/// saw. Here Xcode and `sips` are stand-ins.
void main() {
  final script = '${RepoFiles.find().root.path}/tool/ios_report.py';
  final picture = List.generate(5000, (i) => i * 7 % 256);
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('report'));
  tearDown(() => folder.deleteSync(recursive: true));

  void program(String name, String body) {
    final file = File('${folder.path}/bin/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  String report(List<String> arguments) {
    final run = Process.runSync(
      'python3',
      [script, ...arguments],
      environment: {
        'PATH': '${folder.path}/bin:${Platform.environment['PATH']}',
      },
    );
    expect(run.exitCode, 0, reason: '${run.stderr}');
    return '${run.stdout}';
  }

  test('says what failed, and carries small pictures in the log', () {
    final at = folder.path;
    File('$at/xcodebuild.log').writeAsStringSync(
      'CompileSwift Dock.swift\nDock.swift:3:1: error: no such color\n',
    );
    File('$at/tests.json').writeAsStringSync(
      jsonEncode({
        'testNodes': [
          {
            'name': 'ReaderJourneyTests',
            'children': [
              {
                'name': 'testHelp()',
                'nodeType': 'Test Case',
                'result': 'Failed',
                'duration': '4s',
                'children': [
                  {'nodeType': 'Failure Message', 'name': 'no 988 button'},
                ],
              },
            ],
          },
        ],
      }),
    );
    File('$at/manifest.json').writeAsStringSync(
      jsonEncode([
        {
          'attachments': [
            {
              'exportedFileName': 'a.png',
              'suggestedHumanReadableName':
                  'Resets_0_0A1B2C3D-0000-0000-0000-00000000ABCD.png',
            },
          ],
        },
      ]),
    );
    File('$at/a.png').writeAsBytesSync(picture);
    program('xcrun', '''
if [ "\$2" = get ]; then cat '$at/tests.json'; exit; fi
for folder; do :; done
cp '$at/manifest.json' '$at/a.png' "\$folder"''');
    program('sips', r'for out; do :; done; cp "$9" "$out"');

    final said = report(['run.xcresult', '$at/xcodebuild.log', '$at/pictures']);
    expect(said, contains('Dock.swift:3:1: error: no such color'));
    expect(said, contains('ReaderJourneyTests / testHelp()'));
    expect(said, contains('no 988 button'));
    expect(File('$at/pictures/Resets.png').readAsBytesSync(), picture);

    // The way GitHub hands out a log.
    final log = said
        .replaceAll('::group::', '##[group]')
        .replaceAll('::endgroup::', '##[endgroup]')
        .split('\n')
        .map((line) => 'Walk\tRun\t2026-12-24T19:30:46.1234567Z $line');
    File('$at/github.log').writeAsStringSync(log.join('\n'));
    report(['--pictures-from', '$at/github.log', '$at/unpacked']);
    expect(File('$at/unpacked/Resets.jpg').readAsBytesSync(), picture);
  });
}
