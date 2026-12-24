import 'dart:io';

import 'package:args/args.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'site_builder.dart';
import 'site_inputs.dart';

/// Builds the website into a folder and returns the exit code.
Future<int> runSiteCommand(
  List<String> arguments, {
  required void Function(String) out,
  required void Function(String) err,
}) async {
  const wrongUse = 64;
  final parser = ArgParser()
    ..addOption('out', defaultsTo: 'build/site', help: 'Folder to write.')
    ..addOption(
      'edition',
      help: 'A signed edition to show, as `fetch-edition` saves it.',
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Print this.');
  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on FormatException catch (e) {
    err('${e.message}\n\n${parser.usage}');
    return wrongUse;
  }
  if (options.flag('help')) {
    out('Builds readsteadyish.com as plain files.\n\n${parser.usage}');
    return 0;
  }

  final folder = Directory(options.option('out')!);
  if (!_isOurs(folder)) {
    err('${folder.path} holds something else. Pick an empty folder.');
    return wrongUse;
  }

  var inputs = SiteInputs.read(findRepositoryRoot());
  if (options.option('edition') case final path?) {
    final file = File(path);
    if (file.existsSync()) {
      try {
        inputs = await inputs.withLiveEdition(file.readAsBytesSync());
      } on EditionVerificationException catch (e) {
        err('$path was refused: ${e.reason.wire}.');
        return 1;
      }
    } else {
      out('There is no edition at $path yet. Showing the seed.');
    }
  }

  final files = await buildSite(inputs);
  if (folder.existsSync()) folder.deleteSync(recursive: true);
  for (final MapEntry(:key, :value) in files.entries) {
    File('${folder.path}/$key')
      ..createSync(recursive: true)
      ..writeAsBytesSync(value);
  }
  out('Wrote ${files.length} files to ${folder.path}.');
  return 0;
}

/// True for a folder that is missing, empty, or an earlier build.
bool _isOurs(Directory folder) =>
    !folder.existsSync() ||
    folder.listSync().isEmpty ||
    (File('${folder.path}/.well-known/security.txt').existsSync() &&
        File('${folder.path}/index.html').existsSync());
