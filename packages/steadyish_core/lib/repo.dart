/// Locates the Steadyish repository root on disk.
///
/// Only tooling and tests need this library. Apps import `steadyish_core.dart`.
library;

import 'dart:io';

/// Finds the repository root by walking up from [from], or the current folder.
///
/// Throws a [StateError] if `config/site.json` is not found before reaching
/// the filesystem root.
Directory findRepositoryRoot([Directory? from]) {
  final start = (from ?? Directory.current).absolute;
  var dir = start;
  while (!File('${dir.path}/config/site.json').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('config/site.json not found above ${start.path}');
    }
    dir = parent;
  }
  return dir;
}
