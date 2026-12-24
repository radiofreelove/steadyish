import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';
import 'support/sample_edition.dart';

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

/// RFC 8032, section 7.1: secret key, public key, message, signature.
const _rfc8032 = [
  (
    'TEST 1',
    '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
    'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
    '',
    'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
  ),
  (
    'TEST 2',
    '4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb',
    '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c',
    '72',
    '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
  ),
  (
    'TEST 3',
    'c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7',
    'fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025',
    'af82',
    '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a',
  ),
];

/// The group order L, little endian.
final _order = _hex(
  'edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010',
);

Uint8List _addOrder(Uint8List signature) {
  final out = Uint8List.fromList(signature);
  var carry = 0;
  for (var i = 0; i < 32; i++) {
    final sum = out[32 + i] + _order[i] + carry;
    out[32 + i] = sum & 0xff;
    carry = sum >> 8;
  }
  return out;
}

void main() {
  group('Ed25519', () {
    for (final (name, seed, publicKey, message, signature) in _rfc8032) {
      test('verifies and reproduces RFC 8032 $name', () async {
        expect(
          await Ed25519Verifier.verify(
            message: _hex(message),
            signature: _hex(signature),
            publicKey: _hex(publicKey),
          ),
          isTrue,
        );
        final signer = await Ed25519Signer.fromSeed(_hex(seed));
        expect(signer.publicKey, _hex(publicKey));
        expect(await signer.sign(_hex(message)), _hex(signature));
      });
    }

    test('fails when any single byte changes', () async {
      final (_, _, key, message, signature) = _rfc8032[2];
      for (var i = 0; i < 64; i++) {
        final tampered = _hex(signature)..[i] ^= 1;
        expect(
          await Ed25519Verifier.verify(
            message: _hex(message),
            signature: tampered,
            publicKey: _hex(key),
          ),
          isFalse,
          reason: 'signature byte $i',
        );
      }
      expect(
        await Ed25519Verifier.verify(
          message: _hex('af83'),
          signature: _hex(signature),
          publicKey: _hex(key),
        ),
        isFalse,
      );
    });

    test('refuses a second valid-looking form of a signature', () async {
      final (_, _, key, message, signature) = _rfc8032[2];
      expect(
        await Ed25519Verifier.verify(
          message: _hex(message),
          signature: _addOrder(_hex(signature)),
          publicKey: _hex(key),
        ),
        isFalse,
      );
    });

    test('refuses wrong lengths without throwing', () async {
      final (_, _, key, message, signature) = _rfc8032[0];
      expect(
        await Ed25519Verifier.verify(
          message: _hex(message),
          signature: _hex(signature).sublist(0, 63),
          publicKey: _hex(key),
        ),
        isFalse,
      );
      expect(
        await Ed25519Verifier.verify(
          message: _hex(message),
          signature: _hex(signature),
          publicKey: _hex(key).sublist(1),
        ),
        isFalse,
      );
    });

    test('reads the PKCS#8 file OpenSSL writes', () async {
      final (_, seed, publicKey, _, _) = _rfc8032[0];
      final der = [..._hex('302e020100300506032b657004220420'), ..._hex(seed)];
      final pem =
          '-----BEGIN PRIVATE KEY-----\n${base64Encode(der)}\n-----END PRIVATE KEY-----\n';
      final signer = await Ed25519Signer.fromPkcs8Pem(pem);
      expect(signer.publicKey, _hex(publicKey));
    });

    test('never repeats key text in an error', () async {
      const secret = 'c2VjcmV0LXNlY3JldC1zZWNyZXQ=';
      await expectLater(
        Ed25519Signer.fromPkcs8Pem(
          '-----BEGIN PRIVATE KEY-----\n$secret\n-----END PRIVATE KEY-----',
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'text',
            isNot(contains(secret)),
          ),
        ),
      );
    });
  });

  group('keyring', () {
    test('reads both published keys from the config file', () {
      final ring = EditionKeyring.fromJson(
        readJsonObject('config/edition_keys.json'),
      );
      expect(ring.activeKeyId, '2027-01');
      expect(ring.nextKeyId, '2027-02');
      expect(ring.keys.keys, unorderedEquals(['2027-01', '2027-02']));
      expect(
        base64Encode(ring.keys['2027-01']!),
        'R0i6h+rhvlTOWOPJ8mvmGQqfnwL6a2X6dIT8TvfCHEw=',
      );
      expect(
        base64Encode(ring.keys['2027-02']!),
        'CC04FwesM/TYQdhEkOP0iL6lQJWDPUaRywD6l6jc4w0=',
      );
    });

    test('refuses a short key, a missing key and another algorithm', () {
      Map<String, Object?> config() =>
          readJsonObject('config/edition_keys.json');
      final short = config()
        ..['keys'] = {
          '2027-01': base64Encode(List.filled(31, 1)),
          '2027-02': base64Encode(List.filled(32, 1)),
        };
      final missing = config()..['active_key_id'] = '2030-01';
      final other = config()..['algorithm'] = 'rsa';
      for (final bad in [short, missing, other]) {
        expect(
          () => EditionKeyring.fromJson(bad),
          throwsA(isA<WireFormatException>()),
        );
      }
    });
  });

  group('audio digest', () {
    final bytes = utf8.encode('abc');
    const digest =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

    test('matches the published SHA-256 value for "abc"', () {
      expect(AudioDigest.sha256Hex(bytes), digest);
      expect(AudioDigest.matches(bytes, digest), isTrue);
    });

    test('fails after a one-byte change or a malformed digest', () {
      expect(AudioDigest.matches(utf8.encode('abd'), digest), isFalse);
      expect(AudioDigest.matches(bytes, digest.toUpperCase()), isFalse);
      expect(AudioDigest.matches(bytes, digest.substring(1)), isFalse);
    });
  });

  group('signed edition', () {
    late Ed25519Signer signer;
    late Map<String, Uint8List> keys;
    final now = DateTime.utc(2027, 1, 18, 12);

    setUp(() async {
      signer = await Ed25519Signer.fromSeed(_hex(_rfc8032[0].$2));
      keys = {'test-key': signer.publicKey};
    });

    Future<Uint8List> envelope([Map<String, Object?>? json]) async =>
        utf8.encode(
          jsonEncode(
            (await SignedEditionEnvelope.sign(
              Edition.fromJson(json ?? sampleEditionJson()),
              keyId: 'test-key',
              signer: signer,
            )).toJson(),
          ),
        );

    Future<VerifiedEdition> verify(
      List<int> bytes, {
      WatermarkGuard watermark = const WatermarkGuard(),
      DateTime? at,
    }) =>
        EditionVerifier(trustedKeys: keys)
            .verify(bytes, watermark: watermark, now: at ?? now);

    Matcher failsWith(EditionFailure reason) => throwsA(
      isA<EditionVerificationException>().having(
        (e) => e.reason,
        'reason',
        reason,
      ),
    );

    test('accepts a good signature and returns the edition', () async {
      final verified = await verify(await envelope());
      expect(verified.edition.lifelines.single.id, 'cleaning-for-a-reason');
      expect(verified.keyId, 'test-key');
      expect(verified.payloadSha256, hasLength(64));
    });

    test('checks the signature before it reads the payload', () async {
      final json =
          jsonDecode(utf8.decode(await envelope())) as Map<String, Object?>;
      json['payload'] = base64Encode(utf8.encode('this is not json'));
      await expectLater(
        verify(utf8.encode(jsonEncode(json))),
        failsWith(EditionFailure.badSignature),
      );
    });

    test('refuses an unknown key id', () async {
      final json =
          jsonDecode(utf8.decode(await envelope())) as Map<String, Object?>;
      json['key_id'] = 'someone-else';
      await expectLater(
        verify(utf8.encode(jsonEncode(json))),
        failsWith(EditionFailure.unknownKey),
      );
    });

    test('refuses malformed envelopes', () async {
      final good =
          jsonDecode(utf8.decode(await envelope())) as Map<String, Object?>;
      for (final (key, value) in <(String, Object?)>[
        ('format', 'other'),
        ('version', 2),
        ('payload', ''),
        ('payload', '***'),
        ('payload', base64Url.encode([255, 254, 253, 251, 239, 190])),
        ('signature', base64Encode(List.filled(63, 0))),
      ]) {
        await expectLater(
          verify(utf8.encode(jsonEncode({...good, key: value}))),
          failsWith(EditionFailure.malformedEnvelope),
          reason: '$key = $value',
        );
      }
      await expectLater(
        verify(utf8.encode('<html>captive portal</html>')),
        failsWith(EditionFailure.malformedEnvelope),
      );
    });

    test('refuses a signed payload that breaks the schema', () async {
      final payload = utf8.encode('{"format":"steadyish.edition"}');
      final bytes = utf8.encode(
        jsonEncode({
          'format': 'steadyish.signed-edition',
          'version': 1,
          'key_id': 'test-key',
          'payload': base64Encode(payload),
          'signature': base64Encode(await signer.sign(payload)),
        }),
      );
      await expectLater(
        verify(bytes),
        failsWith(EditionFailure.malformedPayload),
      );
    });

    test('refuses an edition older than the last one shown', () async {
      await expectLater(
        verify(
          await envelope(),
          watermark: WatermarkGuard(
            lastPublishedAt: DateTime.utc(2027, 1, 19),
            lastPayloadSha256: 'x',
          ),
        ),
        failsWith(EditionFailure.stale),
      );
    });

    test('refuses a different payload with the same timestamp', () async {
      final first = await verify(await envelope());
      final changed = sampleEditionJson();
      firstOf(changed, 'lifelines')['status_note'] = 'Changed quietly.';
      await expectLater(
        verify(await envelope(changed), watermark: first.watermark),
        failsWith(EditionFailure.stale),
      );
      expect(
        (await verify(
          await envelope(),
          watermark: first.watermark,
        )).payloadSha256,
        first.payloadSha256,
      );
    });

    test(
      'refuses a date far in the future, which would block later ones',
      () async {
        await expectLater(
          verify(await envelope(), at: DateTime.utc(2027, 1, 10)),
          failsWith(EditionFailure.fromTheFuture),
        );
      },
    );
  });
}
