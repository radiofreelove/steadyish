import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'fake_cloud.dart';

/// A throwaway repository holding only [files], for testing one check.
///
/// Paths in [copied] are copied from this repository first.
RepoTree smallRepo(
  Map<String, String> files, {
  List<String> copied = const [],
}) {
  final root = Directory.systemTemp.createTempSync('steadyish_check');
  addTearDown(() => root.deleteSync(recursive: true));
  for (final path in copied) {
    final sources = repo.file(path).existsSync() ? [path] : repo.list(path);
    for (final source in sources) {
      File('${root.path}/$source')
        ..createSync(recursive: true)
        ..writeAsBytesSync(repo.file(source).readAsBytesSync());
    }
  }
  for (final MapEntry(:key, :value) in files.entries) {
    File('${root.path}/$key')
      ..createSync(recursive: true)
      ..writeAsStringSync(value);
  }
  return RepoTree.of(RepoFiles(root));
}
