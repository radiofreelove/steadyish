import 'dart:convert';
import 'dart:typed_data';

import '../json/json_reader.dart';
import '../model/edition.dart';
import '../model/wire_limits.dart';
import 'audio_digest.dart';
import 'ed25519.dart';
import 'watermark_guard.dart';

/// Why an edition was refused.
enum EditionFailure {
  /// The outer JSON is missing, damaged, or not ours.
  malformedEnvelope('malformed_envelope'),

  /// Signed with a key this build does not trust.
  unknownKey('unknown_key'),

  /// The signature does not match the payload bytes.
  badSignature('bad_signature'),

  /// Correctly signed, but the contents break the schema.
  malformedPayload('malformed_payload'),

  /// Older than the last edition shown.
  stale('stale'),

  /// Dated too far ahead of the device clock.
  fromTheFuture('from_the_future');

  const EditionFailure(this.wire);

  /// Name used in the shared test vectors.
  final String wire;
}

/// Thrown when an edition must not be shown.
final class EditionVerificationException implements Exception {
  /// Creates an exception.
  const EditionVerificationException(this.reason, [this.detail = '']);

  /// The reason, for tests and logs.
  final EditionFailure reason;

  /// Extra detail that never includes payload text.
  final String detail;

  @override
  String toString() =>
      'EditionVerificationException: ${reason.wire}'
      '${detail.isEmpty ? '' : ' ($detail)'}';
}

/// The outer document served as `latest.json`.
final class SignedEditionEnvelope {
  /// Creates an envelope from raw bytes.
  const SignedEditionEnvelope({
    required this.keyId,
    required this.payload,
    required this.signature,
  });

  /// Reads an envelope. Throws [WireFormatException] when it is malformed.
  factory SignedEditionEnvelope.fromJson(Object? json) {
    final r = JsonReader(json, r'$');
    r
      ..constant('format', WireLimits.envelopeFormat)
      ..integer('version', min: WireLimits.version, max: WireLimits.version);
    return SignedEditionEnvelope(
      keyId: r.string('key_id', maxLength: 40),
      payload: _bytes(r, 'payload', min: 1, max: WireLimits.maxPayloadBytes),
      signature: _bytes(r, 'signature', min: 64, max: 64),
    );
  }

  static Uint8List _bytes(
    JsonReader r,
    String key, {
    required int min,
    required int max,
  }) {
    final text = r.string(key, maxLength: (max + 2) ~/ 3 * 4);
    final Uint8List bytes;
    if (text.length % 4 != 0 ||
        !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(text)) {
      throw r.error(key, 'expected standard base64 with padding');
    }
    try {
      bytes = base64Decode(text);
    } on FormatException {
      throw r.error(key, 'expected standard base64 with padding');
    }
    if (bytes.length < min || bytes.length > max) {
      throw r.error(key, 'decoded size out of range');
    }
    return bytes;
  }

  /// Serializes [edition] compactly and signs the exact bytes.
  static Future<SignedEditionEnvelope> sign(
    Edition edition, {
    required String keyId,
    required Ed25519Signer signer,
  }) async {
    final payload = utf8.encode(jsonEncode(edition.toJson()));
    if (payload.length > WireLimits.maxPayloadBytes) {
      throw const WireFormatException(r'$', 'payload is larger than 512 KiB');
    }
    return SignedEditionEnvelope(
      keyId: keyId,
      payload: payload,
      signature: await signer.sign(payload),
    );
  }

  /// Which public key to check against.
  final String keyId;

  /// Compact UTF-8 JSON, exactly as signed.
  final Uint8List payload;

  /// Ed25519 signature over [payload].
  final Uint8List signature;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'format': WireLimits.envelopeFormat,
    'version': WireLimits.version,
    'key_id': keyId,
    'payload': base64Encode(payload),
    'signature': base64Encode(signature),
  };
}

/// An edition that passed every check.
final class VerifiedEdition {
  /// Creates a verified edition. Only [EditionVerifier] should call this.
  const VerifiedEdition({
    required this.edition,
    required this.keyId,
    required this.payloadSha256,
    required this.decision,
  });

  /// The contents.
  final Edition edition;

  /// Key that signed it.
  final String keyId;

  /// Digest of the payload bytes.
  final String payloadSha256;

  /// Whether it is new or already on the device.
  final WatermarkDecision decision;

  /// Guard to use for the next edition.
  WatermarkGuard get watermark => WatermarkGuard(
    lastPublishedAt: edition.publishedAt,
    lastPayloadSha256: payloadSha256,
  );
}

/// Verifies in a fixed order: envelope, key, signature, schema, watermark.
///
/// Nothing inside the payload is parsed until its signature has passed.
final class EditionVerifier {
  /// Creates a verifier that trusts [trustedKeys], by key id.
  const EditionVerifier({required this.trustedKeys});

  /// Raw 32-byte public keys by key id.
  final Map<String, Uint8List> trustedKeys;

  /// Returns the edition, or throws [EditionVerificationException].
  Future<VerifiedEdition> verify(
    List<int> bytes, {
    required WatermarkGuard watermark,
    required DateTime now,
  }) async {
    final SignedEditionEnvelope envelope;
    try {
      envelope = SignedEditionEnvelope.fromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      throw const EditionVerificationException(
        EditionFailure.malformedEnvelope,
        'not JSON',
      );
    } on WireFormatException catch (e) {
      throw EditionVerificationException(
        EditionFailure.malformedEnvelope,
        e.path,
      );
    }
    final key = trustedKeys[envelope.keyId];
    if (key == null) {
      throw const EditionVerificationException(EditionFailure.unknownKey);
    }
    final valid = await Ed25519Verifier.verify(
      message: envelope.payload,
      signature: envelope.signature,
      publicKey: key,
    );
    if (!valid) {
      throw const EditionVerificationException(EditionFailure.badSignature);
    }
    final Edition edition;
    try {
      edition = Edition.fromJson(jsonDecode(utf8.decode(envelope.payload)));
    } on FormatException {
      throw const EditionVerificationException(
        EditionFailure.malformedPayload,
        'not JSON',
      );
    } on WireFormatException catch (e) {
      throw EditionVerificationException(
        EditionFailure.malformedPayload,
        e.path,
      );
    }
    final digest = AudioDigest.sha256Hex(envelope.payload);
    final decision = watermark.evaluate(
      publishedAt: edition.publishedAt,
      payloadSha256: digest,
      now: now,
    );
    if (decision == WatermarkDecision.stale) {
      throw const EditionVerificationException(EditionFailure.stale);
    }
    if (decision == WatermarkDecision.fromTheFuture) {
      throw const EditionVerificationException(EditionFailure.fromTheFuture);
    }
    return VerifiedEdition(
      edition: edition,
      keyId: envelope.keyId,
      payloadSha256: digest,
      decision: decision,
    );
  }
}

/// The public keys in `config/edition_keys.json`.
final class EditionKeyring {
  /// Creates a keyring.
  const EditionKeyring({
    required this.activeKeyId,
    required this.nextKeyId,
    required this.keys,
  });

  /// Reads the config file.
  factory EditionKeyring.fromJson(Object? json) {
    final r = JsonReader(json, r'$')..constant('algorithm', 'ed25519');
    final keys = r.object('keys');
    final active = r.string('active_key_id', maxLength: 40);
    final next = r.string('next_key_id', maxLength: 40);
    return EditionKeyring(
      activeKeyId: active,
      nextKeyId: next,
      keys: {
        for (final id in {active, next})
          id: SignedEditionEnvelope._bytes(keys, id, min: 32, max: 32),
      },
    );
  }

  /// Key that signs editions today.
  final String activeKeyId;

  /// Key that takes over at the next rotation.
  final String nextKeyId;

  /// Raw public keys by key id.
  final Map<String, Uint8List> keys;
}
