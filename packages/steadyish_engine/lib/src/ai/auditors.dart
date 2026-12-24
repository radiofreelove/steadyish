import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../config/repo_files.dart';
import '../http/http_call.dart';
import 'budget_guard.dart';
import 'prompts.dart';

/// Two auditors from two other companies, both on Cloudflare's free tier.
///
/// They read a draft that a third company's model wrote. Anything short of
/// two clean answers holds the card back.
final class Auditors {
  /// Creates the pair.
  Auditors(this._guard, RepoFiles repo, {required this._cloudflareToken})
    : _roles = repo.models,
      _account = repo.site.cloudflare.accountId,
      quotePrompt = Prompt.load(repo, PromptName.auditQuotes),
      safetyPrompt = Prompt.load(repo, PromptName.auditSkepticSafety);

  final BudgetGuard _guard;
  final AiModels _roles;
  final String _account;
  final String _cloudflareToken;

  /// Prompt of the first auditor.
  final Prompt quotePrompt;

  /// Prompt of the second auditor.
  final Prompt safetyPrompt;

  /// Shortest quote that proves anything.
  static const minQuoteWords = 4;

  /// Checks every claim. A claim counts only if its quote really stands in
  /// the source, which this method looks up itself.
  Future<AuditVerdict> quotes(SourceCandidate source, String card) async {
    final (answer, model) = await _ask(_roles.auditQuotes, quotePrompt, {
      'publisher': source.publisher,
      'title': source.title,
      'published_on': formatWireDate(source.publishedOn),
      'text': clipSource(source.text),
      'card': card,
    });
    final text = '${source.title}\n${source.text}';
    final issues = [
      ...(answer['blocking_issues']! as List<Object?>).cast<String>(),
      if (answer['eligibility_ok'] != true) 'the card sounds too generous',
      for (final claim in answer['claims']! as List<Object?>)
        if (claim case {
          'claim': final String about,
          'quote': final String quote,
          'supported': final bool supported,
        })
          if (!supported)
            'not supported: $about'
          else if (TextMetrics.wordCount(quote) < minQuoteWords ||
              !GroundingRules.isQuoted(quote, text))
            'the quote is not in the source: $about',
    ];
    return AuditVerdict(
      modelId: model,
      approved: issues.isEmpty,
      blockingIssues: issues,
    );
  }

  /// Looks for woo, false cheer, medical claims and anything unsafe.
  Future<AuditVerdict> skepticSafety(
    SourceCandidate source,
    String card,
  ) async {
    final (answer, model) = await _ask(
      _roles.auditSkepticSafety,
      safetyPrompt,
      {'title': source.title, 'text': clipSource(source.text), 'card': card},
    );
    final issues = [
      ...(answer['blocking_issues']! as List<Object?>).cast<String>(),
      for (final MapEntry(:key, :value) in answer.entries)
        if (value == false) 'failed $key',
    ];
    return AuditVerdict(
      modelId: model,
      approved: issues.isEmpty,
      blockingIssues: issues,
    );
  }

  Future<(Map<String, Object?>, String)> _ask(
    AuditorRole role,
    Prompt prompt,
    Map<String, String> values,
  ) async {
    try {
      return await _askModel(
        role,
        role.primary,
        role.responseFormatMode,
        prompt,
        values,
      );
    } on AiProblem {
      // Both fallbacks take the common JSON switch, and each comes from a
      // different company than the other auditor.
      return _askModel(role, role.fallback, 'json_schema', prompt, values);
    }
  }

  Future<(Map<String, Object?>, String)> _askModel(
    AuditorRole role,
    AuditorModel model,
    String jsonMode,
    Prompt prompt,
    Map<String, String> values,
  ) async {
    final body = utf8.encode(
      jsonEncode({
        'messages': [
          {'role': 'system', 'content': prompt.system},
          {'role': 'user', 'content': prompt.fill(values)},
        ],
        'max_tokens': role.maxOutputTokens,
        'temperature': role.temperatureMilli / 1000,
        if (jsonMode == 'guided_json')
          'guided_json': prompt.schema
        else
          'response_format': {
            'type': 'json_schema',
            'json_schema': prompt.schema,
          },
      }),
    );
    int neurons(int input, int output) => NeuronCost.neurons(
      inputTokens: input,
      outputTokens: output,
      neuronsPerMInput: model.neuronsPerMInput,
      neuronsPerMOutput: model.neuronsPerMOutput,
    );
    final result = await _guard.audit(
      FreeCall(
        stage: role.name,
        modelId: model.modelId,
        worstCaseNeurons: neurons((body.length + 1) ~/ 2, role.maxOutputTokens),
        dailyCallCap: role.dailyCallCap,
        neurons: neurons,
        request: HttpCall(
          'POST',
          Uri.https(
            'api.cloudflare.com',
            '/client/v4/accounts/$_account/ai/run/${model.modelId}',
          ),
          headers: {
            'authorization': 'Bearer $_cloudflareToken',
            'content-type': 'application/json',
          },
          body: body,
          timeout: const Duration(minutes: 2),
        ),
      ),
    );
    final answer = switch (result) {
      {'response': final Object response} => response,
      {'choices': [{'message': {'content': final String content}}, ...]} =>
        content,
      _ => null,
    };
    try {
      final json = answer is String ? jsonDecode(answer) : answer;
      return (prompt.check(json), model.modelId);
    } on FormatException {
      throw AiProblem(role.name, 'the answer does not match its schema');
    }
  }
}

/// Cuts source text to what a model may see.
String clipSource(String text) => text.length <= maxSourceCharacters
    ? text
    : text.substring(0, maxSourceCharacters);
