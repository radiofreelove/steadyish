/// A setting that is missing or wrong. The text says how to fix it.
final class SettingProblem implements Exception {
  /// Creates the error.
  const SettingProblem(this.reason);

  /// What to change. Never holds the setting itself.
  final String reason;

  @override
  String toString() => reason;
}
