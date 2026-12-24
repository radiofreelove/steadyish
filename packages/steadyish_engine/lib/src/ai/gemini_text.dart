import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import 'budget_guard.dart';
import 'prompts.dart';

/// Asks `gemini-helium` for JSON through the Interactions API.
///
/// Every request carries `store: false`. Google still keeps paid prompts for
/// 55 days to police misuse, which no setting turns off.
final class GeminiText {
  /// Creates a client that pays through a [BudgetGuard].
  GeminiText(this._guard, {required this._apiKey});

  final BudgetGuard _guard;
  final String _apiKey;

  /// The JSON body for one question.
  static Map<String, Object?> requestBody(
    GeminiTextRole role,
    Prompt prompt,
    Map<String, String> values,
  ) => {
    'model': role.modelId,
    'store': false,
    'system_instruction': prompt.system,
    'input': prompt.fill(values),
    'generation_config': {
      'thinking_level': role.thinkingLevel,
      'max_output_tokens': role.maxOutputTokens,
    },
    'response_format': {
      'type': 'text',
      'mime_type': 'application/json',
      'schema': prompt.schema,
    },
  };

  /// The most [body] can cost.
  static int worstCaseMicroUsd(
    GeminiTextRole role,
    Map<String, Object?> body,
  ) => HeliumCost.preflightMicroUsd(
    promptUtf8Bytes: utf8.encode(jsonEncode(body)).length,
    maxOutputTokens: role.maxOutputTokens,
  );

  /// Asks one question and returns an answer that matches the prompt's schema.
  Future<Map<String, Object?>> ask(
    GeminiTextRole role,
    Prompt prompt, {
    required String stage,
    required Map<String, String> values,
  }) async {
    final body = requestBody(role, prompt, values);
    final reply = await _guard.pay(
      PaidCall(
        kind: SpendKind.helium,
        stage: stage,
        modelId: role.modelId,
        worstCaseMicroUsd: worstCaseMicroUsd(role, body),
        dailyCallCap: role.dailyCallCap,
        url: Uri.parse(role.endpoint),
        apiKey: _apiKey,
        body: body,
        timeout: const Duration(minutes: 2),
        cost: (usage) => HeliumCost.microUsd(
          inputTokens: usage.input,
          outputTokens: usage.output,
          thoughtTokens: usage.thought,
          totalTokens: usage.total,
        ),
      ),
    );
    try {
      return prompt.read(
        modelOutput(reply, 'text').map((c) => c['text']! as String).join(),
      );
    } on FormatException {
      throw AiProblem(stage, 'the reply does not match its schema');
    }
  }
}

/// Every piece of [type] content a Gemini reply holds.
List<Map<String, Object?>> modelOutput(
  Map<String, Object?> reply,
  String type,
) => [
  if (reply['steps'] case final List<Object?> steps)
    for (final step in steps)
      if (step case {
        'type': 'model_output',
        'content': final List<Object?> content,
      })
        for (final part in content)
          if (part case final Map<String, Object?> piece
              when piece['type'] == type)
            piece,
];
