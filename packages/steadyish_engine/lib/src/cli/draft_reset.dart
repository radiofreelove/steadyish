import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';

import '../ai/gemini_text.dart';
import '../ai/prompts.dart';
import '../config/repo_files.dart';

/// Drafts a new spoken reset for a person to edit.
///
/// The result is a file and never goes further by itself. A person moves the
/// good parts into `config/resets_seed.json`.
final class ResetDrafter {
  /// Creates a drafter.
  const ResetDrafter(this._writer, this._repo);

  final GeminiText _writer;
  final RepoFiles _repo;

  /// Asks once, asks again when a rule objects, and returns the draft in the
  /// shape of the config file. `rules_still_broken` lists what is left.
  Future<Map<String, Object?>> draft({
    required String moment,
    required String method,
    required int seconds,
    required String evidence,
  }) async {
    final [title, ...rest] = evidence.trim().split('\n');
    final prompt = Prompt.load(_repo, PromptName.draftResetScript);
    var words = const <String, Object?>{};
    var problems = const <String>[];
    for (var attempt = 1; attempt <= 2; attempt++) {
      words = await _writer.ask(
        _repo.models.draft,
        prompt,
        stage: 'draft_reset',
        values: {
          'situation': moment,
          'mechanism': method,
          'seconds': '$seconds',
          'title': title.trim(),
          'text': rest.join('\n').trim(),
          'earlier_draft': attempt == 1 ? '' : jsonEncode(words),
          'problems': problems.join('\n'),
        },
      );
      problems = _check(words, seconds);
      if (problems.isEmpty) break;
    }
    return {
      'title': words['title'],
      'subtitle': words['subtitle'],
      'duration_seconds': seconds,
      'skeptic_note': words['skeptic_note'],
      'transcript': words['paragraphs'],
      'rules_still_broken': problems,
    };
  }

  /// Every rule for resets, with pacing and citation borrowed from a finished
  /// one because a person adds those later.
  List<String> _check(Map<String, Object?> words, int seconds) {
    final finished = _repo.seed.resets.first;
    final findings = RuleEngine.checkReset(
      ResetItem(
        id: 'draft',
        situation: 'draft',
        title: words['title']! as String,
        subtitle: words['subtitle']! as String,
        durationSeconds: seconds,
        evidenceMechanism: finished.evidenceMechanism,
        skepticNote: words['skeptic_note']! as String,
        citationUrl: finished.citationUrl,
        hapticPattern: finished.hapticPattern,
        audio: null,
        transcript: (words['paragraphs']! as List<Object?>).join('\n\n'),
      ),
    );
    return [
      for (final f in findings) '${f.field}: ${f.rule.name}, ${f.detail}',
    ];
  }

  /// Saves [draft] in [folder] and returns the file.
  static File save(Map<String, Object?> draft, Directory folder, DateTime now) {
    final name = '${draft['title']}'
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return File(
        '${folder.path}/${name.isEmpty ? 'draft' : name}-'
        '${now.millisecondsSinceEpoch ~/ 1000}.json',
      )
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(draft)}\n',
      );
  }
}
