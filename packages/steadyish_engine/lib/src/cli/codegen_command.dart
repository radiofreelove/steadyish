import 'package:steadyish_core/codegen.dart';

import '../config/repo_files.dart';

/// Builds every generated file from the config in [repo].
Future<Map<String, String>> generatedFiles(RepoFiles repo) => Codegen.build(
  CodegenInputs.fromConfig(
    tokens: repo.json('config/design_tokens.json'),
    site: repo.json('config/site.json'),
    keys: repo.json('config/edition_keys.json'),
    lifelines: repo.json('config/lifelines_seed.json'),
    resets: repo.json('config/resets_seed.json'),
    shield: repo.json('config/shield_seed.json'),
  ),
);

/// Generated files that are missing, changed by hand, or left over.
Future<List<String>> staleFiles(RepoFiles repo) async {
  final wanted = await generatedFiles(repo);
  return [
    for (final MapEntry(:key, :value) in wanted.entries)
      if (!repo.file(key).existsSync() || repo.text(key) != value) key,
    for (final path in repo.list('test_vectors', suffix: '.json'))
      if (!wanted.containsKey(path)) path,
  ];
}

/// Writes the files, or with [check] only compares them. Returns the exit
/// code.
Future<int> runCodegen(
  RepoFiles repo,
  void Function(String) out, {
  required bool check,
}) async {
  final stale = await staleFiles(repo);
  if (check) {
    stale.forEach(out);
    out(
      stale.isEmpty ? 'Generated files match the config.' : 'These files are out of date. Run: dart run steadyish_engine codegen',
    );
    return stale.isEmpty ? 0 : 1;
  }
  final files = await generatedFiles(repo);
  for (final MapEntry(:key, :value) in files.entries) {
    repo.file(key)
      ..createSync(recursive: true)
      ..writeAsStringSync(value);
  }
  out('Wrote ${files.length} files.');
  return 0;
}
