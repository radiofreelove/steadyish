/// Shared contract for Steadyish: the wire format, signature checks, spend
/// math, haptic limits, editorial rules, app state, and code generation.
///
/// This library never touches the network.
library;

export 'src/config/site_config.dart';
export 'src/crypto/audio_digest.dart';
export 'src/crypto/ed25519.dart';
export 'src/crypto/signed_edition.dart';
export 'src/crypto/watermark_guard.dart';
export 'src/design/app_copy.dart';
export 'src/design/color.dart';
export 'src/design/crisis_helplines.dart';
export 'src/design/design_tokens.dart';
export 'src/design/glyph.dart';
export 'src/design/layout_rules.dart';
export 'src/design/mechanism_glossary.dart';
export 'src/design/stone_shape.dart';
export 'src/design/ui_text.dart';
export 'src/enums/wire_enums.dart';
export 'src/haptics/haptic_pattern.dart';
export 'src/haptics/haptic_score.dart';
export 'src/haptics/haptic_validator.dart';
export 'src/haptics/pacer_frame.dart';
export 'src/json/json_reader.dart';
export 'src/model/edition.dart';
export 'src/model/wire_limits.dart';
export 'src/rules/assembly_rules.dart';
export 'src/rules/findings.dart';
export 'src/rules/grounding_rules.dart';
export 'src/rules/patterns.dart';
export 'src/rules/rule_engine.dart';
export 'src/rules/source_rules.dart';
export 'src/rules/structure_rules.dart';
export 'src/rules/text_metrics.dart';
export 'src/rules/tone_rules.dart';
export 'src/seed/seed_content.dart';
export 'src/spend/ai_models.dart';
export 'src/spend/spend.dart';
export 'src/state/app_event.dart';
export 'src/state/app_state.dart';
export 'src/state/script_fill.dart';
export 'src/state/state_machine.dart';
