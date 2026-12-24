import 'package:steadyish_core/steadyish_core.dart';

/// Sentences for `check-sentence --example`: two that readers may see, and
/// four that they never will.
const exampleSentences = [
  'You can sit in the parked car for four minutes. Nobody is timing you.',
  'The form asks for two pay stubs and a letter from the clinic.',
  'Stay strong, warrior! Your cancer journey is a gift.',
  'Trust the universe and breathe in healing energy.',
  "Don't forget to practice self-care, brave caregiver.",
  'This miracle supplement cures scan anxiety.',
];

/// Prints what the rules say about [text]. Returns true when it passes.
bool printVerdict(String text, void Function(String) out) {
  final findings = RuleEngine.checkSentence(text);
  out('"$text"');
  if (findings.isEmpty) {
    out('  passes');
    return true;
  }
  for (final finding in findings) {
    out(
      '  rule ${'${finding.rule.number}'.padLeft(2, '0')} '
      '${finding.rule.name}: ${finding.detail}',
    );
  }
  return false;
}
