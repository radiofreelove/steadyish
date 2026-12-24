import 'package:steadyish_core/steadyish_core.dart';

/// Something we got wrong, and what changed.
final class Correction {
  /// Creates a correction.
  const Correction({
    required this.on,
    required this.title,
    required this.detail,
  });

  /// Reads one entry of `config/corrections.json`.
  factory Correction.fromReader(JsonReader r) => Correction(
    on: r.date('on'),
    title: r.string('title', maxLength: 120),
    detail: r.string('detail', maxLength: 1200),
  );

  /// Day of the fix, `YYYY-MM-DD`.
  final String on;

  /// What was wrong, in a few words.
  final String title;

  /// What it said, and what it says now.
  final String detail;
}
