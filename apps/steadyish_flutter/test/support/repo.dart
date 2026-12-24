import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';

/// Top folder of the repository, wherever the tests were started.
final Directory repoRoot = () {
  var folder = Directory.current;
  while (!File('${folder.path}/config/design_tokens.json').existsSync()) {
    folder = folder.parent;
  }
  return folder;
}();

/// Reads a JSON object from the repository.
Map<String, Object?> readJson(String path) =>
    jsonDecode(File('${repoRoot.path}/$path').readAsStringSync())
        as Map<String, Object?>;

/// The guide that ships inside the app, plus the weekly card and the recording
/// that a published edition would add.
final Edition guide = () {
  final seed = readJson('ios/Steadyish/Resources/seed_edition.json');
  final triad =
      readJson('test_vectors/edition_valid_triad.json')['payload']!
          as Map<String, Object?>;
  final recorded = (triad['resets']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .firstWhere((reset) => reset['audio'] != null);
  return Edition.fromJson({
    ...seed,
    'weekly_drop': triad['weekly_drop'],
    'resets': [
      for (final reset
          in (seed['resets']! as List<Object?>).cast<Map<String, Object?>>())
        if (reset['id'] == recorded['id']) recorded else reset,
    ],
  });
}();

/// The reset without a recording.
final ResetItem silentReset = guide.resets.firstWhere((r) => r.audio == null);

/// The reset with one.
final ResetItem recordedReset = guide.resets.firstWhere((r) => r.audio != null);
