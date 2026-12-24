import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

import 'budget_guard.dart';
import 'gemini_text.dart';

/// Asks `gemini-3.8-flash-tts` to read a reset out loud.
///
/// The app never calls this. Clips are recorded once, checked, and served as
/// plain files.
final class GeminiVoice {
  /// Creates a client that pays through a [BudgetGuard].
  GeminiVoice(this._guard, {required this._apiKey});

  final BudgetGuard _guard;
  final String _apiKey;

  /// Words for the voice, with a pause where the page has a paragraph break.
  ///
  /// The tags go to the model only. They never appear in a transcript.
  static String spokenText(String transcript) =>
      transcript.trim().replaceAll(RegExp(r'\n{2,}'), ' <long pause>\n\n');

  /// The most this clip can cost.
  static int worstCaseMicroUsd(
    VoiceRole role,
    String transcript, {
    int? maxSeconds,
  }) => TtsCost.preflightMicroUsd(
    transcriptUtf8Bytes: utf8.encode(spokenText(transcript)).length,
    maxSeconds: maxSeconds ?? role.maxClipSeconds,
  );

  /// Records [transcript] and returns a WAV file. A test take can set a lower
  /// [maxSeconds].
  Future<Uint8List> speak(
    VoiceRole role, {
    required String transcript,
    String stage = 'tts_render',
    int? maxSeconds,
  }) async {
    final reply = await _guard.pay(
      PaidCall(
        kind: SpendKind.tts,
        stage: stage,
        modelId: role.modelId,
        worstCaseMicroUsd: worstCaseMicroUsd(
          role,
          transcript,
          maxSeconds: maxSeconds,
        ),
        dailyCallCap: role.dailyCallCap,
        url: Uri.parse(role.endpoint),
        apiKey: _apiKey,
        body: {
          'model': role.modelId,
          'store': false,
          'input': [
            {
              'type': 'user_input',
              'content': [
                {
                  'type': 'text',
                  'text': spokenText(transcript),
                  'annotations': [
                    {'type': 'speech_metadata', 'style': role.style},
                  ],
                },
              ],
            },
          ],
          'response_format': {'type': 'audio'},
          'generation_config': {
            'max_output_tokens': maxSeconds == null
                ? role.maxOutputTokens
                : TtsCost.audioTokensForSeconds(maxSeconds),
            'speech_config': [
              {'voice': role.prebuiltVoice},
            ],
          },
        },
        // Four minutes of raw sound is about 17 MB once it is written as text.
        maxBytes: 24 * 1024 * 1024,
        timeout: const Duration(minutes: 5),
        cost: (usage) => TtsCost.microUsd(
          inputTextTokens: usage.input,
          audioOutputTokens: HeliumCost.billableOutputTokens(
            inputTokens: usage.input,
            outputTokens: usage.output,
            thoughtTokens: usage.thought,
            totalTokens: usage.total,
          ),
        ),
      ),
    );
    try {
      final parts = modelOutput(reply, 'audio');
      final wav = base64Decode(parts.single['data']! as String);
      if (ascii.decode(wav.sublist(0, 4)) == 'RIFF') return wav;
    } on Object {
      // Whatever came back, it is not a sound file.
    }
    throw AiProblem(stage, 'the reply is not a WAV file');
  }
}
