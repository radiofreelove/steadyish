import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../config/repo_files.dart';

/// Longest stretch of source text a model sees.
///
/// A longer one would push the worst case past the cap for one call.
const maxSourceCharacters = 8000;

/// The five prompt files.
enum PromptName {
  /// Is this story worth a card?
  triage('triage'),

  /// Write the card.
  draftDrop('draft_drop'),

  /// Write a spoken reset.
  draftResetScript('draft_reset_script'),

  /// Check every claim against the source.
  auditQuotes('audit_quotes'),

  /// Look for reasons to hold the card back.
  auditSkepticSafety('audit_skeptic_safety');

  const PromptName(this.fileName);

  /// File name without version and extension.
  final String fileName;

  /// Path from the repository root.
  String get path => 'prompts/$fileName.v1.md';
}

/// One prompt file: instructions, a form to fill in, and the only shape a
/// reply may have.
final class Prompt {
  /// Creates a prompt.
  const Prompt({
    required this.name,
    required this.sha256,
    required this.system,
    required this.input,
    required this.schema,
  });

  /// Reads a prompt file and stamps it with its digest.
  factory Prompt.load(RepoFiles repo, PromptName name) {
    final text = repo.text(name.path);
    final match = RegExp(
      r'\n## System\n(.+?)\n## Input\n(.+?)\n## Output schema\n+```json\n(.+?)\n```\s*$',
      dotAll: true,
    ).firstMatch(text);
    if (match == null) {
      throw FormatException('${name.path} is missing one of its sections');
    }
    return Prompt(
      name: name,
      sha256: AudioDigest.sha256Hex(utf8.encode(text)),
      system: match[1]!.trim(),
      input: match[2]!.trim(),
      schema: jsonDecode(match[3]!) as Map<String, Object?>,
    );
  }

  /// Which prompt this is.
  final PromptName name;

  /// Digest of the whole file, schema included.
  final String sha256;

  /// Instructions.
  final String system;

  /// Form with `{{blanks}}`.
  final String input;

  /// JSON schema of the reply.
  final Map<String, Object?> schema;

  static final _blank = RegExp(r'\{\{([a-z_]+)\}\}');

  /// Fills every blank. Values are escaped, so text from strangers can never
  /// close its own fence.
  String fill(Map<String, String> values) {
    final blanks = {for (final m in _blank.allMatches(input)) m[1]!};
    if (blanks.length != values.length || !blanks.containsAll(values.keys)) {
      throw ArgumentError('${name.path} needs exactly: ${blanks.join(', ')}');
    }
    return input.replaceAllMapped(
      _blank,
      (m) => values[m[1]!]!
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;'),
    );
  }

  /// Reads a reply, or throws a [FormatException] if it breaks the schema.
  Map<String, Object?> read(String reply) => check(jsonDecode(reply));

  /// Checks an already decoded reply against the schema.
  Map<String, Object?> check(Object? reply) {
    _check(reply, schema, r'$');
    return reply! as Map<String, Object?>;
  }

  /// Covers the parts of JSON Schema that the prompt files use.
  static void _check(Object? value, Map<String, Object?> schema, String path) {
    Never fail(String why) => throw FormatException('$path $why');
    switch (schema['type']) {
      case 'object':
        if (value is! Map<String, Object?>) fail('is not an object');
        final properties = schema['properties']! as Map<String, Object?>;
        for (final key in schema['required']! as List<Object?>) {
          if (!value.containsKey(key)) fail('lacks $key');
        }
        for (final MapEntry(:key, value: child) in value.entries) {
          final expected = properties[key];
          if (expected == null) fail('has a field nobody asked for');
          _check(child, expected as Map<String, Object?>, '$path.$key');
        }
      case 'array':
        if (value is! List<Object?>) fail('is not a list');
        if (value.length < (schema['minItems'] as int? ?? 0)) fail('is short');
        if (value.length > (schema['maxItems'] as int? ?? 100)) fail('is long');
        for (final (i, child) in value.indexed) {
          _check(child, schema['items']! as Map<String, Object?>, '$path[$i]');
        }
      case 'string':
        if (value is! String) fail('is not text');
        final allowed = schema['enum'] as List<Object?>?;
        if (allowed != null && !allowed.contains(value)) fail('is unknown');
      case 'integer':
        if (value is! int) fail('is not a whole number');
        if (value < (schema['minimum'] as int? ?? value)) fail('is too low');
        if (value > (schema['maximum'] as int? ?? value)) fail('is too high');
      case 'boolean':
        if (value is! bool) fail('is not true or false');
      case final type:
        throw StateError('$type is not supported in prompt schemas');
    }
  }
}
