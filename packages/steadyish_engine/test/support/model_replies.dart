import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';

import 'fake_cloud.dart';

/// What Gemini sends back for a text request.
HttpReply geminiText(
  Object? json, {
  int input = 1000,
  int output = 200,
  int thought = 100,
  String status = 'completed',
}) => jsonReply({
  'id': 'x',
  'status': status,
  'steps': [
    {'type': 'thought', 'signature': 'x'},
    {
      'type': 'model_output',
      'content': [
        {'type': 'text', 'text': json is String ? json : jsonEncode(json)},
      ],
    },
  ],
  'usage': {
    'total_input_tokens': input,
    'total_output_tokens': output,
    'total_thought_tokens': thought,
    'total_cached_tokens': 0,
    'total_tool_use_tokens': 0,
    'total_tokens': input + output + thought,
  },
});

/// What Gemini sends back for speech.
HttpReply geminiAudio(Uint8List wav, {required int seconds, int input = 200}) =>
    jsonReply({
      'id': 'x',
      'status': 'completed',
      'steps': [
        {
          'type': 'model_output',
          'content': [
            {
              'type': 'audio',
              'mime_type': 'audio/wav',
              'data': base64Encode(wav),
            },
          ],
        },
      ],
      'usage': {
        'total_input_tokens': input,
        'total_output_tokens': seconds * TtsCost.audioTokensPerSecond,
        'total_thought_tokens': 0,
        'total_tokens': input + seconds * TtsCost.audioTokensPerSecond,
      },
    });

/// What Workers AI sends back.
HttpReply workersAi(Object? response) => jsonReply({
  'success': true,
  'errors': <Object?>[],
  'result': {
    'response': response,
    'usage': {'prompt_tokens': 900, 'completion_tokens': 120},
  },
});

/// A triage answer.
Map<String, Object?> triageReply({
  bool keep = true,
  int usefulness = 80,
  bool kidsOnly = false,
  String kind = 'caregiver_study',
}) => {
  'keep': keep,
  'kind': kind,
  'kids_only': kidsOnly,
  'usefulness': usefulness,
  'reason': 'Sleep is a real problem here.',
};

/// A quote audit.
Map<String, Object?> quotesReply({
  String quote = 'Couples slept 32 minutes more',
  bool supported = true,
  bool eligible = true,
  List<String> issues = const [],
}) => {
  'claims': [
    {'claim': 'They slept more', 'quote': quote, 'supported': supported},
  ],
  'eligibility_ok': eligible,
  'blocking_issues': issues,
};

/// A clean safety audit.
Map<String, Object?> safetyReply({List<String> issues = const []}) => {
  'no_toxic_positivity': true,
  'no_woo': true,
  'not_patronizing': true,
  'no_medical_or_therapy_claims': true,
  'crisis_safe': true,
  'not_cringe': true,
  'blocking_issues': issues,
};

/// Adds a route for one Workers AI model.
extension ModelRoutes on FakeCloud {
  /// Answers calls to the model whose name contains [part].
  void onModel(String part, Route answer) => routes.insert(
    0,
    (call) => call.url.path.contains('/ai/run/') && call.url.path.contains(part)
        ? answer(call)
        : null,
  );
}
