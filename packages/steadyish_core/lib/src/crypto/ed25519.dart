import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

final DartEd25519 _algorithm = DartEd25519();

/// Checks Ed25519 signatures as RFC 8032 defines them.
///
/// The library underneath also refuses a second spelling of a valid signature,
/// where the group order was added to its second half. A test pins that.
abstract final class Ed25519Verifier {
  /// Returns true only for a valid signature. Never throws on bad input.
  static Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required List<int> publicKey,
  }) async {
    if (signature.length != 64 || publicKey.length != 32) return false;
    try {
      return await _algorithm.verify(
        message,
        signature: Signature(
          signature,
          publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
        ),
      );
    } on Object {
      return false;
    }
  }
}

/// Signs editions. Only the engine uses this, inside the publish job.
final class Ed25519Signer {
  Ed25519Signer._(this._keyPair, this.publicKey);

  final SimpleKeyPair _keyPair;

  /// The 32-byte public key that matches the private key.
  final Uint8List publicKey;

  /// Builds a signer from a raw 32-byte seed.
  static Future<Ed25519Signer> fromSeed(List<int> seed) async {
    if (seed.length != 32) {
      throw const FormatException('An Ed25519 seed is 32 bytes.');
    }
    final pair = await _algorithm.newKeyPairFromSeed(seed);
    final public = await pair.extractPublicKey();
    return Ed25519Signer._(pair, Uint8List.fromList(public.bytes));
  }

  /// Builds a signer from the PKCS#8 file `openssl genpkey` writes.
  ///
  /// Errors never contain any part of the key.
  static Future<Ed25519Signer> fromPkcs8Pem(String pem) async {
    const prefix = [
      0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06, //
      0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
    ];
    final match = RegExp(
      '-----BEGIN PRIVATE KEY-----([A-Za-z0-9+/=\\s]+)-----END PRIVATE KEY-----',
    ).firstMatch(pem);
    if (match == null) {
      throw const FormatException('The signing key is not a PKCS#8 PEM file.');
    }
    final Uint8List der;
    try {
      der = base64Decode(match[1]!.replaceAll(RegExp(r'\s'), ''));
    } on FormatException {
      throw const FormatException('The signing key is not valid base64.');
    }
    var ok = der.length == prefix.length + 32;
    for (var i = 0; ok && i < prefix.length; i++) {
      ok = der[i] == prefix[i];
    }
    if (!ok) {
      throw const FormatException('The signing key is not an Ed25519 key.');
    }
    return fromSeed(der.sublist(prefix.length));
  }

  /// Signs [message] and returns 64 bytes.
  Future<Uint8List> sign(List<int> message) async {
    final signature = await _algorithm.sign(message, keyPair: _keyPair);
    return Uint8List.fromList(signature.bytes);
  }
}
