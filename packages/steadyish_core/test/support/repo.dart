import 'dart:convert';
import 'dart:io';

/// Finds the repository root from any working directory inside it.
Directory repoRoot() {
  var dir = Directory.current.absolute;
  while (!File('${dir.path}/config/site.json').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('config/site.json not found above ${Directory.current}');
    }
    dir = parent;
  }
  return dir;
}

/// Reads and decodes any JSON document stored in the repository.
Object? readJson(String relativePath) =>
    jsonDecode(File('${repoRoot().path}/$relativePath').readAsStringSync());

/// Reads and decodes a JSON object stored in the repository.
Map<String, Object?> readJsonObject(String relativePath) =>
    readJson(relativePath)! as Map<String, Object?>;
