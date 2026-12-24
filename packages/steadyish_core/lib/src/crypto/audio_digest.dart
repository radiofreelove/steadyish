import 'package:crypto/crypto.dart';

/// SHA-256 checks for downloaded clips and signed payloads.
abstract final class AudioDigest {
  /// Digest as 64 lower-case hex digits.
  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  /// True when [bytes] hash to exactly [expectedHex].
  ///
  /// The comparison is strict: upper-case or short digests never match.
  static bool matches(List<int> bytes, String expectedHex) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedHex)) return false;
    return sha256Hex(bytes) == expectedHex;
  }
}
