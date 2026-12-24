import '../json/json_reader.dart';
import 'spend.dart';

/// A text role that calls Gemini.
final class GeminiTextRole {
  /// Creates a role.
  const GeminiTextRole({
    required this.name,
    required this.endpoint,
    required this.modelId,
    required this.thinkingLevel,
    required this.maxOutputTokens,
    required this.dailyCallCap,
  });

  factory GeminiTextRole._read(JsonReader roles, String name) {
    final r = roles.object(name);
    _requirePrivateGemini(r);
    _requirePrice(
      r,
      'price_micro_usd_per_1m_input',
      HeliumCost.inputPerMillion,
    );
    _requirePrice(
      r,
      'price_micro_usd_per_1m_output_and_thought',
      HeliumCost.outputPerMillion,
    );
    return GeminiTextRole(
      name: name,
      endpoint: r.httpsUrl('endpoint'),
      modelId: r.string('model_id', maxLength: 80),
      thinkingLevel: r.string('thinking_level', maxLength: 20),
      maxOutputTokens: r.integer('max_output_tokens', min: 1, max: 65536),
      dailyCallCap: r.integer('daily_call_cap', min: 1, max: 1000),
    );
  }

  /// Key in the config file.
  final String name;

  /// Full address of the API call.
  final String endpoint;

  /// Model to ask for.
  final String modelId;

  /// How long the model may think. Thinking is billed as output.
  final String thinkingLevel;

  /// Ceiling on billed output, thinking included.
  final int maxOutputTokens;

  /// Calls allowed per day.
  final int dailyCallCap;
}

/// The role that records spoken resets.
final class VoiceRole {
  /// Creates a role.
  const VoiceRole({
    required this.endpoint,
    required this.modelId,
    required this.voiceId,
    required this.prebuiltVoice,
    required this.style,
    required this.maxOutputTokens,
    required this.maxClipSeconds,
    required this.maxClipBytes,
    required this.dailyCallCap,
  });

  factory VoiceRole._read(JsonReader roles) {
    final r = roles.object('tts_voice');
    _requirePrivateGemini(r);
    _requirePrice(
      r,
      'price_micro_usd_per_1m_text_input',
      TtsCost.textPerMillion,
    );
    _requirePrice(
      r,
      'price_micro_usd_per_1m_audio_output',
      TtsCost.audioPerMillion,
    );
    r.integer(
      'audio_tokens_per_second',
      min: TtsCost.audioTokensPerSecond,
      max: TtsCost.audioTokensPerSecond,
    );
    return VoiceRole(
      endpoint: r.httpsUrl('endpoint'),
      modelId: r.string('model_id', maxLength: 80),
      voiceId: r.string('voice_id', maxLength: 80),
      prebuiltVoice: r.string('prebuilt_voice', maxLength: 40),
      style: r.string('style', maxLength: 400),
      maxOutputTokens: r.integer('max_output_tokens', min: 1, max: 16384),
      maxClipSeconds: r.integer('max_clip_seconds', min: 1, max: 600),
      maxClipBytes: r.integer('max_clip_bytes', min: 1, max: 10000000),
      dailyCallCap: r.integer('daily_call_cap', min: 1, max: 1000),
    );
  }

  /// Full address of the API call.
  final String endpoint;

  /// Model to ask for.
  final String modelId;

  /// Our own name for the voice and direction, stored with each clip.
  final String voiceId;

  /// The provider's name for the voice.
  final String prebuiltVoice;

  /// Stage direction sent with every script.
  final String style;

  /// Ceiling on billed audio.
  final int maxOutputTokens;

  /// Longest clip.
  final int maxClipSeconds;

  /// Largest finished file.
  final int maxClipBytes;

  /// Clips allowed per day.
  final int dailyCallCap;
}

/// One Workers AI model and what it costs in neurons.
final class AuditorModel {
  /// Creates a model reference.
  const AuditorModel({
    required this.modelId,
    required this.neuronsPerMInput,
    required this.neuronsPerMOutput,
  });

  factory AuditorModel._read(JsonReader r, String prefix) => AuditorModel(
    modelId: r.string('${prefix}model_id', maxLength: 120),
    neuronsPerMInput: r.integer(
      '${prefix}neurons_per_m_input',
      min: 1,
      max: 10000000,
    ),
    neuronsPerMOutput: r.integer(
      '${prefix}neurons_per_m_output',
      min: 1,
      max: 10000000,
    ),
  );

  /// Model to ask for.
  final String modelId;

  /// Neurons per million tokens in.
  final int neuronsPerMInput;

  /// Neurons per million tokens out.
  final int neuronsPerMOutput;
}

/// A role that checks someone else's draft.
final class AuditorRole {
  /// Creates a role.
  const AuditorRole({
    required this.name,
    required this.primary,
    required this.fallback,
    required this.responseFormatMode,
    required this.maxOutputTokens,
    required this.temperatureMilli,
    required this.dailyCallCap,
  });

  factory AuditorRole._read(JsonReader roles, String name) {
    final r = roles.object(name)..constant('provider', 'cloudflare_workers_ai');
    final mode = r.string('response_format_mode', maxLength: 20);
    if (mode != 'json_schema' && mode != 'guided_json') {
      throw r.error('response_format_mode', 'expected a known JSON mode');
    }
    return AuditorRole(
      name: name,
      primary: AuditorModel._read(r, ''),
      fallback: AuditorModel._read(r, 'fallback_'),
      responseFormatMode: mode,
      maxOutputTokens: r.integer('max_output_tokens', min: 1, max: 8192),
      temperatureMilli: r.integer('temperature_milli', min: 0, max: 1000),
      dailyCallCap: r.integer('daily_call_cap', min: 1, max: 1000),
    );
  }

  /// Key in the config file.
  final String name;

  /// First choice.
  final AuditorModel primary;

  /// Used when the first choice is gone.
  final AuditorModel fallback;

  /// Name of the first choice.
  String get modelId => primary.modelId;

  /// `json_schema` or `guided_json`. The two models take different fields.
  final String responseFormatMode;

  /// Ceiling on output.
  final int maxOutputTokens;

  /// Randomness in thousandths.
  final int temperatureMilli;

  /// Calls allowed per day.
  final int dailyCallCap;
}

/// Everything in `config/ai_models.json`.
///
/// Loading fails if a paid role would let the provider store prompts, or if a
/// price in the file differs from the price in the spend math. A new price has
/// to reach the code before it can reach a run.
final class AiModels {
  /// Creates the full set.
  const AiModels({
    required this.caps,
    required this.sharedProjectCapMicroUsd,
    required this.sharedProjectRpmQuota,
    required this.clientRpmLimit,
    required this.triage,
    required this.draft,
    required this.voice,
    required this.auditQuotes,
    required this.auditSkepticSafety,
  });

  /// Reads the config file.
  factory AiModels.fromJson(Object? json) {
    final root = JsonReader(json, r'$');
    final caps = root.object('gemini_spend_caps_micro_usd');
    final neurons = root.object('cloudflare_neuron_budget');
    final roles = root.object('roles');
    int money(String key) => caps.integer(key, min: 1, max: 100000000);
    return AiModels(
      caps: SpendCaps(
        monthlyHardStopMicroUsd: money('monthly_hard_stop_micro_usd'),
        monthlyWarnMicroUsd: money('monthly_warn_micro_usd'),
        dailyHardStopMicroUsd: money('daily_hard_stop_micro_usd'),
        bootstrapDayHardStopMicroUsd: money(
          'bootstrap_day_hard_stop_micro_usd',
        ),
        perCallHeliumMicroUsd: money('per_call_helium_hard_stop_micro_usd'),
        perCallTtsMicroUsd: money('per_call_tts_hard_stop_micro_usd'),
        maxTtsClipsPerRun: caps.integer(
          'max_tts_clips_per_run',
          min: 1,
          max: 12,
        ),
        dailyNeuronSoftStop: neurons.integer(
          'daily_soft_stop_neurons',
          min: 1,
          max: neurons.integer('daily_free_quota_neurons', min: 1, max: 10000),
        ),
      ),
      sharedProjectCapMicroUsd: money('shared_ai_studio_project_cap_micro_usd'),
      sharedProjectRpmQuota: caps.integer(
        'shared_project_rpm_quota',
        min: 1,
        max: 1000,
      ),
      clientRpmLimit: caps.integer('client_rpm_limit', min: 1, max: 1000),
      triage: GeminiTextRole._read(roles, 'triage'),
      draft: GeminiTextRole._read(roles, 'draft'),
      voice: VoiceRole._read(roles),
      auditQuotes: AuditorRole._read(roles, 'audit_quotes'),
      auditSkepticSafety: AuditorRole._read(roles, 'audit_skeptic_safety'),
    );
  }

  /// The app's own caps.
  final SpendCaps caps;

  /// Google's cap on the project, which another app shares.
  final int sharedProjectCapMicroUsd;

  /// Google's per-minute limit on the project, also shared.
  final int sharedProjectRpmQuota;

  /// Requests per minute this engine allows itself.
  final int clientRpmLimit;

  /// Decides whether a source is worth a card.
  final GeminiTextRole triage;

  /// Writes the card.
  final GeminiTextRole draft;

  /// Records the resets.
  final VoiceRole voice;

  /// First auditor.
  final AuditorRole auditQuotes;

  /// Second auditor.
  final AuditorRole auditSkepticSafety;
}

void _requirePrivateGemini(JsonReader r) {
  r.constant('provider', 'google_gemini');
  if (r.boolean('store')) {
    throw r.error('store', 'must be false so the provider keeps no history');
  }
}

void _requirePrice(JsonReader r, String key, int expected) {
  if (r.integer(key, min: 0, max: 1 << 31) != expected) {
    throw r.error(key, 'differs from the price in the spend math');
  }
}
