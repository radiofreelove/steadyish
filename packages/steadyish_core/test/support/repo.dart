import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/repo.dart';

/// Finds the repository root from any working directory inside it.
Directory repoRoot() => findRepositoryRoot();

/// Reads and decodes any JSON document stored in the repository.
Object? readJson(String relativePath) =>
    jsonDecode(File('${repoRoot().path}/$relativePath').readAsStringSync());

/// Reads and decodes a JSON object stored in the repository.
Map<String, Object?> readJsonObject(String relativePath) =>
    readJson(relativePath)! as Map<String, Object?>;
