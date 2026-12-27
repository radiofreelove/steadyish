import 'dart:convert';
import 'dart:typed_data';

import '../crypto/audio_digest.dart';
import '../crypto/ed25519.dart';
import '../crypto/signed_edition.dart';
import '../design/color.dart';
import '../design/design_tokens.dart';
import '../design/glyph.dart';
import '../design/layout_rules.dart';
import '../design/stone_shape.dart';
import '../enums/wire_enums.dart';
import '../haptics/haptic_pattern.dart';
import '../haptics/haptic_score.dart';
import '../haptics/haptic_validator.dart';
import '../haptics/pacer_frame.dart';
import '../json/json_reader.dart';
import '../model/edition.dart';
import '../state/app_event.dart';
import '../state/app_state.dart';
import '../state/script_fill.dart';
import '../state/state_machine.dart';
import 'sample_payload.dart';

/// Builds every file in `test_vectors/`, by name.
Future<Map<String, Object?>> sharedVectors({
  required DesignTokens tokens,
  required Edition seedEdition,
}) async {
  // Section 7.1 of RFC 8032 publishes this key. It protects nothing.
  final signer = await Ed25519Signer.fromSeed(_hex(_rfc8032.first.$2));
  return {
    'ed25519_rfc8032': await _ed25519(),
    'audio_sha256_vectors': _audio(),
    'edition_valid_triad': await _validEdition(signer),
    'edition_invalid_cases': await _invalidEditions(signer),
    'haptic_pattern_vectors': _haptics(tokens, seedEdition),
    'script_interpolation_vectors': _scripts(),
    'design_wcag_vectors': _design(tokens),
    'state_machine_vectors': _state(seedEdition),
  };
}

const _note =
    'Written by `dart run steadyish_engine codegen`. Dart and Swift tests both '
    'read this file.';

const _now = '2027-01-18T12:00:00Z';

/// RFC 8032, section 7.1: name, secret key, public key, message, signature.
const _rfc8032 = [
  (
    'RFC 8032 test 1, empty message',
    '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
    'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
    '',
    'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
  ),
  (
    'RFC 8032 test 2, one byte',
    '4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb',
    '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c',
    '72',
    '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
        '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
  ),
  (
    'RFC 8032 test 3, two bytes',
    'c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7',
    'fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025',
    'af82',
    '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac'
        '18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a',
  ),
];

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

Uint8List _flipped(List<int> bytes, int at) =>
    Uint8List.fromList(bytes)..[at] ^= 1;

/// Adds the group order to the second half of a signature, which spells the
/// same value a second way. A strict verifier refuses it.
Uint8List _otherSpelling(Uint8List signature) {
  final order = _hex(
    'edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010',
  );
  final out = Uint8List.fromList(signature);
  var carry = 0;
  for (var i = 0; i < 32; i++) {
    final sum = out[32 + i] + order[i] + carry;
    out[32 + i] = sum & 0xff;
    carry = sum >> 8;
  }
  return out;
}

Future<Object?> _ed25519() async {
  Map<String, Object?> one(
    String name,
    List<int> message,
    List<int> signature,
    List<int> key, {
    required bool valid,
  }) => {
    'name': name,
    'message': base64Encode(message),
    'signature': base64Encode(signature),
    'public_key': base64Encode(key),
    'valid': valid,
  };
  final cases = <Map<String, Object?>>[];
  for (final (name, _, key, message, signature) in _rfc8032) {
    cases.add(
      one(name, _hex(message), _hex(signature), _hex(key), valid: true),
    );
  }
  final (_, _, keyHex, messageHex, signatureHex) = _rfc8032[2];
  final key = _hex(keyHex);
  final message = _hex(messageHex);
  final signature = _hex(signatureHex);
  final other = _hex(_rfc8032[1].$3);
  cases.addAll([
    one('message changed', _flipped(message, 0), signature, key, valid: false),
    one('message longer', [...message, 0], signature, key, valid: false),
    one(
      'first half changed',
      message,
      _flipped(signature, 0),
      key,
      valid: false,
    ),
    one(
      'second half changed',
      message,
      _flipped(signature, 40),
      key,
      valid: false,
    ),
    one('another key', message, signature, other, valid: false),
    one(
      'second spelling of a good signature',
      message,
      _otherSpelling(signature),
      key,
      valid: false,
    ),
    one(
      'signature too short',
      message,
      signature.sublist(0, 63),
      key,
      valid: false,
    ),
  ]);
  return {'note': _note, 'cases': cases};
}

Object? _audio() {
  final abc = utf8.encode('abc');
  final digest = AudioDigest.sha256Hex(abc);
  Map<String, Object?> one(String name, List<int> bytes, String sha) => {
    'name': name,
    'bytes': base64Encode(bytes),
    'sha256': sha,
    'matches': AudioDigest.matches(bytes, sha),
  };
  final long = List<int>.generate(4096, (i) => (i * 31 + 7) & 0xff);
  return {
    'note': _note,
    'digests': [
      one('FIPS 180-2 example', abc, digest),
      one('nothing at all', const [], AudioDigest.sha256Hex(const [])),
      one('four kilobytes', long, AudioDigest.sha256Hex(long)),
      one('one bit changed', _flipped(abc, 1), digest),
      one('one byte short', abc.sublist(0, 2), digest),
      one('one byte long', [...abc, 0], digest),
      one('upper-case digest', abc, digest.toUpperCase()),
      one('short digest', abc, digest.substring(0, 63)),
      one('empty digest', abc, ''),
    ],
    'clip_urls': [
      for (final id in ['parked-car-before-clinic', 'sunday-dread'])
        {
          'clip_id': id,
          'sha256': digest,
          'url': AudioAsset.urlFor(clipId: id, sha256: digest),
        },
    ],
  };
}

Future<Object?> _validEdition(Ed25519Signer signer) async {
  final edition = Edition.fromJson(samplePayload());
  final envelope = await SignedEditionEnvelope.sign(
    edition,
    keyId: 'test-key',
    signer: signer,
  );
  return {
    'note': _note,
    'now': _now,
    'trusted_keys': {'test-key': base64Encode(signer.publicKey)},
    'envelope_text': jsonEncode(envelope.toJson()),
    'payload_sha256': AudioDigest.sha256Hex(envelope.payload),
    'payload': edition.toJson(),
    'later_fields': _laterFields(),
  };
}

/// Fields that version 1 does not have. A reader has to skip them, so that a
/// later edition can carry something new without breaking an older app.
List<Map<String, Object?>> _laterFields() => [
  for (final (name, path, value) in <(String, List<Object>, Object?)>[
    ('the edition', [], 'text'),
    ('a weekly card', ['weekly_drop', 0], true),
    ('a takeaway', ['weekly_drop', 0, 'key_takeaways', 0], 4),
    ('a source', ['weekly_drop', 0, 'primary_source'], 0.5),
    ('an audit', ['weekly_drop', 0, 'audit'], <Object?>[]),
    ('a program', ['lifelines', 0], <String, Object?>{}),
    ('a reset', ['resets', 0], 'text'),
    ('a haptic pattern', ['resets', 0, 'haptic_pattern'], 250),
    ('a recording', ['resets', 0, 'audio'], 'text'),
    ('a text', ['shield_scripts', 0], 'text'),
    ('a prompt', ['still_us_prompts', 0], 'text'),
    ('a helpline', ['crisis_helplines', 0], 'text'),
  ])
    {
      'name': name,
      'path': [...path, 'a_later_field'],
      'value': value,
    },
];

Future<Object?> _invalidEditions(Ed25519Signer signer) async {
  Future<Map<String, Object?>> envelope(Object? payload) async {
    final bytes = utf8.encode(jsonEncode(payload));
    return SignedEditionEnvelope(
      keyId: 'test-key',
      payload: bytes,
      signature: await signer.sign(bytes),
    ).toJson();
  }

  final good = await envelope(Edition.fromJson(samplePayload()).toJson());
  final goodSha = AudioDigest.sha256Hex(
    base64Decode(good['payload']! as String),
  );
  final tiny = await envelope({'hello': 'there'});
  final payload = base64Decode(tiny['payload']! as String);
  final signature = base64Decode(tiny['signature']! as String);

  Map<String, Object?> one(
    String name,
    Object? document,
    EditionFailure expect, {
    String? lastPublishedAt,
    String? lastSha,
  }) => {
    'name': name,
    'text': document is String ? document : jsonEncode(document),
    'expect': expect.wire,
    if (lastPublishedAt != null)
      'watermark': {
        'last_published_at': lastPublishedAt,
        'last_payload_sha256': lastSha,
      },
  };

  const malformed = EditionFailure.malformedEnvelope;
  final notJson = utf8.encode('not json');
  return {
    'note': _note,
    'now': _now,
    'trusted_keys': {'test-key': base64Encode(signer.publicKey)},
    'envelopes': [
      one('not JSON', 'hello', malformed),
      one('an empty file', '', malformed),
      one('a list', '[]', malformed),
      one('another format', {...tiny, 'format': 'other'}, malformed),
      one('a later version', {...tiny, 'version': 2}, malformed),
      one('version as text', {...tiny, 'version': '1'}, malformed),
      one('no key id', {...tiny}..remove('key_id'), malformed),
      one('payload not base64', {...tiny, 'payload': '%%%%'}, malformed),
      one('payload without padding', {
        ...tiny,
        'payload': base64Encode([1]).replaceAll('=', ''),
      }, malformed),
      one('payload with a line break', {
        ...tiny,
        'payload': '${tiny['payload']! as String}\n',
      }, malformed),
      one('empty payload', {...tiny, 'payload': ''}, malformed),
      one('signature too short', {
        ...tiny,
        'signature': base64Encode(signature.sublist(0, 63)),
      }, malformed),
      one('a key nobody trusts', {
        ...tiny,
        'key_id': '2031-09',
      }, EditionFailure.unknownKey),
      one('one payload bit changed', {
        ...tiny,
        'payload': base64Encode(_flipped(payload, 2)),
      }, EditionFailure.badSignature),
      one('one signature bit changed', {
        ...tiny,
        'signature': base64Encode(_flipped(signature, 10)),
      }, EditionFailure.badSignature),
      one('signed, but not an edition', tiny, EditionFailure.malformedPayload),
      one('signed, but not JSON', {
        ...tiny,
        'payload': base64Encode(notJson),
        'signature': base64Encode(await signer.sign(notJson)),
      }, EditionFailure.malformedPayload),
      one(
        'older than the last one shown',
        good,
        EditionFailure.stale,
        lastPublishedAt: '2027-01-18T11:13:03Z',
        lastSha: goodSha,
      ),
      one(
        'same time, other contents',
        good,
        EditionFailure.stale,
        lastPublishedAt: '2027-01-18T11:13:02Z',
        lastSha: '0' * 64,
      ),
      one(
        'dated two days and a second ahead',
        await envelope(
          Edition.fromJson(
            samplePayload()..['published_at'] = '2027-01-20T12:00:01Z',
          ).toJson(),
        ),
        EditionFailure.fromTheFuture,
      ),
    ],
    'payload_patches': _patches(),
  };
}

List<Map<String, Object?>> _patches() {
  final out = <Map<String, Object?>>[];
  String locate(List<Object> path) => path.fold(
    r'$',
    (text, step) => step is int ? '$text[$step]' : '$text.$step',
  );
  void set(String name, List<Object> path, Object? value, [String? at]) =>
      out.add({
        'name': name,
        'path': path,
        'value': value,
        'expect_path': at ?? locate(path),
      });
  void remove(String name, List<Object> path) => out.add({
    'name': name,
    'path': path,
    'remove': true,
    'expect_path': locate(path),
  });

  const lifeline = ['lifelines', 0];
  const reset = ['resets', 0];
  const drop = ['weekly_drop', 0];
  final sample = samplePayload();
  Object? copy(String key) => (sample[key]! as List<Object?>).first;

  set('another format', ['format'], 'steadyish.envelope');
  set('a later version', ['version'], 2);
  set('version as a fraction', ['version'], 1.5);
  set('a day that does not exist', ['edition_date'], '2027-02-30');
  set('a leap day in a common year', ['edition_date'], '2027-02-29');
  set('a day in another order', ['edition_date'], '01/18/2027');
  set('a time with an offset', ['published_at'], '2027-01-18T11:13:02+01:00');
  set('a time with fractions', ['published_at'], '2027-01-18T11:13:02.500Z');
  set('an hour that does not exist', ['published_at'], '2027-01-18T24:13:02Z');
  set(
    'five weekly cards',
    ['weekly_drop'],
    [
      for (var i = 0; i < 5; i++)
        {...copy('weekly_drop')! as Map<String, Object?>, 'id': 'card-$i'},
    ],
  );
  set('a card kind nobody knows', [...drop, 'kind'], 'horoscope');
  set(
    'one takeaway',
    [...drop, 'key_takeaways'],
    [
      const {'label': 'The catch', 'text': 'Only one line.'},
    ],
  );
  set('a blank headline', [...drop, 'headline'], '   ');
  set('a source without https', [
    ...drop,
    'primary_source',
    'url',
  ], 'http://example.org/a');
  set('one auditor', [...drop, 'audit', 'auditor_models'], ['only-one']);
  set('no rules passed', [...drop, 'audit', 'rules_passed'], 0);
  set('no programs', ['lifelines'], <Object?>[]);
  set('programs as an object', ['lifelines'], <String, Object?>{});
  set(
    'the same program twice',
    ['lifelines'],
    [copy('lifelines'), copy('lifelines')],
    r'$.lifelines[1].id',
  );
  set('an id with capitals', [...lifeline, 'id'], 'Cleaning-For-A-Reason');
  remove('no catch', [...lifeline, 'the_catch']);
  set('a blank catch', [...lifeline, 'the_catch'], '');
  set('a category nobody knows', [...lifeline, 'category'], 'crystals');
  set('a status nobody knows', [...lifeline, 'live_status'], 'probably_open');
  set('kids flag as a number', [...lifeline, 'kids_only'], 1);
  set('minutes as text', [...lifeline, 'apply_minutes'], '5');
  set('zero minutes', [...lifeline, 'apply_minutes'], 0);
  set('a link with a login', [
    ...lifeline,
    'url',
  ], 'https://user:pass@example.org/');
  set('a link with an odd port', [
    ...lifeline,
    'url',
  ], 'https://example.org:8443/');
  set('a link to a bare host', [...lifeline, 'url'], 'https://localhost/');
  set('a link that is not a link', [...lifeline, 'url'], 'click here');
  set('checked at null', [...lifeline, 'last_checked_at'], null);
  set('a situation with hyphens', [...reset, 'situation'], 'parked-car');
  set('a mechanism nobody knows', [
    ...reset,
    'evidence_mechanism',
  ], 'moonlight');
  set('a reset that is too short', [...reset, 'duration_seconds'], 59);
  set('a reset that is too long', [...reset, 'duration_seconds'], 261);
  set(
    'two breaths',
    [...reset, 'haptic_pattern', 'cycles'],
    2,
    r'$.resets[0].haptic_pattern',
  );
  set(
    'a buzz instead of a breath',
    [...reset, 'haptic_pattern', 'intensity_milli'],
    900,
    r'$.resets[0].haptic_pattern',
  );
  set(
    'no rest',
    [...reset, 'haptic_pattern', 'pause_ms'],
    0,
    r'$.resets[0].haptic_pattern',
  );
  set('a clip on another server', [
    ...reset,
    'audio',
    'url',
  ], 'https://example.org/audio/v1/parked-car-before-clinic.a1b2c3d4e5f6.m4a');
  set(
    'a clip named after another hash',
    [...reset, 'audio', 'sha256'],
    'b' * 64,
    r'$.resets[0].audio.url',
  );
  set('a clip hash in capitals', [...reset, 'audio', 'sha256'], 'A' * 64);
  set('a clip over the size limit', [...reset, 'audio', 'bytes'], 1500001);
  set('another codec', [...reset, 'audio', 'codec'], 'mp3');
  remove('no transcript', [...reset, 'transcript']);
  set('a script kind nobody knows', [
    'shield_scripts',
    0,
    'category',
  ], 'passive_aggressive');
  set('a prompt that takes an hour', ['still_us_prompts', 0, 'minutes'], 60);
  set('a phone number with letters', [
    'crisis_helplines',
    0,
    'phone_or_sms',
  ], '988 now');
  set(
    'no 988',
    ['crisis_helplines'],
    [(sample['crisis_helplines']! as List<Object?>).last],
  );
  set('retired and still listed', ['retired_ids'], ['cleaning-for-a-reason']);
  return out;
}

Object? _haptics(DesignTokens tokens, Edition seed) {
  final patterns = <String, HapticPattern>{
    for (final r in seed.resets) r.id: r.hapticPattern,
    'smallest allowed': const HapticPattern(
      cycles: HapticPatternValidator.minCycles,
      inhaleMs: HapticPatternValidator.minSegmentMs,
      topUpInhaleMs: 0,
      exhaleMs: HapticPatternValidator.minSegmentMs,
      pauseMs: HapticPatternValidator.minSegmentMs,
      intensityMilli: HapticPatternValidator.minIntensityMilli,
    ),
  };
  Map<String, Object?> frame(HapticPattern pattern, int ms) {
    final f = PacerFrame.at(pattern, ms);
    return {
      'ms': ms,
      'phase': f.phase.wire,
      'breath': f.breath,
      'phase_progress_milli': f.phaseProgressMilli,
      'fullness_milli': f.fullnessMilli,
      'still_milli': f.stillMilli,
      'finished': f.finished,
    };
  }

  Map<String, Object?> valid(String name, HapticPattern pattern) {
    final score = HapticScore.build(pattern, tokens.haptics);
    final total = pattern.totalMs;
    return {
      'name': name,
      'pattern': pattern.toJson(),
      'total_ms': total,
      'swells': [
        for (final s in score.swells)
          {
            'start_ms': s.startMs,
            'duration_ms': s.durationMs,
            'intensity_milli': s.intensityMilli,
            'points': [
              for (final (ms, level) in s.points) [ms, level],
            ],
          },
      ],
      'taps': [
        for (final t in score.taps)
          [t.atMs, t.intensityMilli, t.sharpnessMilli],
      ],
      'frames': [
        for (final ms in {
          -1,
          0,
          pattern.inhaleMs - 1,
          pattern.inhaleMs,
          pattern.inhaleMs + pattern.topUpInhaleMs,
          pattern.cycleMs - 1,
          pattern.cycleMs,
          total ~/ 3,
          total ~/ 2,
          total - 1,
          total,
          total + 5000,
        })
          frame(pattern, ms),
      ],
    };
  }

  const base = HapticPattern(
    cycles: 9,
    inhaleMs: 2000,
    topUpInhaleMs: 1000,
    exhaleMs: 6000,
    pauseMs: 1000,
    intensityMilli: 550,
  );
  Map<String, Object?> invalid(String name, Map<String, int> change) {
    final json = {...base.toJson(), ...change};
    final pattern = HapticPattern.fromReader(JsonReader(json, r'$'));
    return {
      'name': name,
      'pattern': json,
      'fields': [
        for (final i in HapticPatternValidator.validate(pattern)) i.field,
      ],
    };
  }

  return {
    'note': _note,
    'valid': [
      for (final MapEntry(:key, :value) in patterns.entries) valid(key, value),
    ],
    'invalid': [
      invalid('too few breaths', {'cycles': 2}),
      invalid('too many breaths', {'cycles': 25}),
      invalid('a gasp', {'inhale_ms': 499}),
      invalid('a very long inhale', {'inhale_ms': 8001}),
      invalid('a twitch on top', {'top_up_inhale_ms': 200}),
      invalid('no rest', {'pause_ms': 0}),
      invalid('too faint', {'intensity_milli': 199}),
      invalid('too strong', {'intensity_milli': 851}),
      invalid('two things wrong', {'cycles': 0, 'exhale_ms': 9000}),
    ],
  };
}

Object? _scripts() {
  Map<String, Object?> fill(
    String name,
    String body,
    Map<ScriptToken, String> values,
  ) {
    final out = ScriptFill.fill(body, values);
    return {
      'name': name,
      'body': body,
      'values': {
        for (final MapEntry(:key, :value) in values.entries) key.wire: value,
      },
      'text': out.text,
      'missing': [for (final t in out.missing) t.wire],
    };
  }

  const name = ScriptToken.name;
  const partner = ScriptToken.partner;
  const day = ScriptToken.day;
  const all = 'Hi [Name]. [Partner] is resting. Try [Day], [Name].';
  return {
    'note': _note,
    'fills': [
      fill('everything filled', all, {
        name: 'Dana',
        partner: 'Sam',
        day: 'Tuesday',
      }),
      fill('nothing filled', all, const {}),
      fill('one blank left', all, {name: 'Dana', partner: 'Sam'}),
      fill('a value that looks like a blank', '[Name], [Partner].', {
        name: '[Partner]',
        partner: 'Sam',
      }),
      fill('only spaces typed', 'Hi [Name].', {name: ' \u00A0 '}),
      fill('hidden direction marks', 'Hi [Name].', {name: 'Da\u202Ena\u2069'}),
      fill('a pasted line break', 'Hi [Name].', {name: 'Dana\nLee'}),
      fill('other scripts', '[Name] / [Partner]', {name: '李雷', partner: 'Zoë'}),
      fill('a dollar sign and a backslash', 'Hi [Name].', {name: r'$1 \1 $&'}),
      fill('brackets that are not blanks', 'See [link] and [name].', {
        name: 'Dana',
      }),
      fill('no blanks at all', 'All good.', {name: 'Dana'}),
    ],
    'cleaned': [
      for (final value in [
        '',
        '  Dana   Lee ',
        'Da\u200Bna',
        'A\u3000B\u2003C',
        'x' * 60,
        '${'x' * 38}\u{1F469}\u200D\u{1F467}',
        '\u{1F469}\u200D\u{1F467}\u200D\u{1F466}',
        'Tab\tNew\r\nLine\u0000End',
        '${'y' * 39} zzz',
      ])
        {'value': value, 'cleaned': ScriptFill.clean(value)},
    ],
  };
}

Iterable<Object?> _contrast(SteadyishPalette palette) sync* {
  final colors = palette.colors;
  for (final pair in palette.contrastPairs) {
    final front = colors[pair.foreground]!;
    final back = colors[pair.background]!;
    yield {
      'palette': palette.id.wire,
      'foreground': pair.foreground,
      'background': pair.background,
      'foreground_color': front.hex,
      'background_color': back.hex,
      'ratio_centi': (front.contrastWith(back) * 100).floor(),
      'minimum': pair.minimum,
    };
  }
}

int _centi(double value) => (value * 100).round();

Object? _wordFit(
  double room,
  double normal,
  double narrowest,
  int normalWidth,
  int narrowestWidth,
) {
  final fit = LayoutRules.fitWord(
    roomPt: room,
    normalPt: normal,
    narrowestPt: narrowest,
    normalWidth: normalWidth,
    narrowestWidth: narrowestWidth,
  );
  return {
    'room_pt': room.round(),
    'normal_pt': normal.round(),
    'narrowest_pt': narrowest.round(),
    'normal_width': normalWidth,
    'narrowest_width': narrowestWidth,
    'letter_width': fit.letterWidth.round(),
    'share_milli': (fit.share * 1000).round(),
  };
}

Object? _lineFit(int room, int atHundred) {
  final fit = LayoutRules.fitLine(
    roomPt: room.toDouble(),
    narrowestWidth: 50,
    widestWidth: 150,
    measure: (letterWidth) => atHundred * letterWidth / 100,
  );
  return {
    'room_pt': room,
    'length_at_100_pt': atHundred,
    'letter_width': fit.letterWidth.round(),
    'share_milli': (fit.share * 1000).round(),
  };
}

Object? _stoneSize(int room, int height, int scale) {
  final isBeside = LayoutRules.stoneIsBeside(
    roomPt: room.toDouble(),
    heightPt: height.toDouble(),
    scaleMilli: scale,
  );
  return {
    'room_pt': room,
    'height_pt': height,
    'scale_milli': scale,
    'beside': isBeside,
    'subtitle_above': LayoutRules.subtitleIsAbove(
      heightPt: height.toDouble(),
      scaleMilli: scale,
    ),
    'stone_centi_pt': _centi(
      LayoutRules.stonePt(
        roomPt: room.toDouble(),
        heightPt: height.toDouble(),
        scaleMilli: scale,
        isBeside: isBeside,
      ),
    ),
  };
}

Object? _relief(int step, int fullness) {
  final relief = StoneShape.relief(step, fullnessMilli: fullness);
  return {
    'step': step,
    'fullness_milli': fullness,
    'lift_milli': (relief.lift * 1000).round(),
    'warmth_milli': (relief.warmth * 1000).round(),
  };
}

Object? _design(DesignTokens tokens) => {
  'note': _note,
  'contrast': [
    for (final palette in tokens.palettes.values) ..._contrast(palette),
  ],
  'blue_ceiling': [
    for (final hex in {
      '#BFD4EE',
      '#2A2440',
      '#808080',
      for (final palette in tokens.palettes.values)
        for (final color in palette.colors.values) color.hex,
    })
      {'color': hex, 'too_blue': SrgbColor.parse(hex).isHospitalBlue},
  ],
  'text_scale': [
    for (final type in [500, 823, 1000, 1118, 1235, 1786, 2353, 3118])
      for (final comfort in ComfortSettings.scales)
        {
          'dynamic_type_milli': type,
          'comfort_milli': comfort,
          'scale_milli': LayoutRules.textScaleMilli(
            dynamicTypeMilli: type,
            comfortMilli: comfort,
          ),
        },
  ],
  'type': [
    for (final (basePt, stopsAtPt) in {
      for (final style in tokens.type.styles.values)
        (style.sizePt, style.stopsAtPt),
    })
      for (final scale in [850, 1000, 1500, 2100, 3100])
        {
          'base_pt': basePt,
          'stops_at_pt': stopsAtPt,
          'scale_milli': scale,
          'size_centi_pt': _centi(
            LayoutRules.typePt(
              basePt: basePt,
              scaleMilli: scale,
              stopsAtPt: stopsAtPt,
            ),
          ),
        },
  ],
  'window': [
    for (final (width, height) in [
      (320, 568),
      (375, 667),
      (393, 852),
      (440, 956),
      (479, 479),
      (480, 479),
      (480, 480),
      (699, 900),
      (700, 900),
      (852, 393),
      (1032, 1376),
      (1376, 1032),
    ])
      {
        'width_pt': width,
        'height_pt': height,
        'rail': LayoutRules.usesRail(widthPt: width, heightPt: height),
        'painted_title_centi_pt': _centi(
          LayoutRules.paintedTitlePt(widthPt: width, heightPt: height),
        ),
        for (final scale in [1000, 3100])
          'dock_tab_at_${scale}_centi_pt': _centi(
            LayoutRules.dockTabWidthPt(widthPt: width, scaleMilli: scale),
          ),
      },
  ],
  'glyphs': [
    for (final glyph in Glyph.values)
      {
        'name': glyph.name,
        'steps': [for (final step in glyph.steps) step.command].join(),
        'ends_at': [
          for (final step in glyph.steps)
            if (step.points.isNotEmpty) step.points.last,
        ].map((at) => [at.$1, at.$2]).last,
      },
  ],
  'margin': [
    for (final width in [320, 393, 699, 700, 1272])
      for (final scale in [1000, 2000, 2001, 3100])
        {
          'width_pt': width,
          'scale_milli': scale,
          'margin_pt': LayoutRules.marginPt(widthPt: width, scaleMilli: scale),
        },
  ],
  'stamp': [
    for (final room in [96.0, 151.0, 169.0, 224.0, 900.0])
      for (final scale in [1000, 1190, 1191, 1400, 1500, 1501])
        {
          'room_pt': room,
          'scale_milli': scale,
          'on_top': LayoutRules.stampIsOnTop(roomPt: room, scaleMilli: scale),
        },
  ],
  'dock_bottom': [
    for (final inset in [0.0, 21.0, 34.0])
      for (final margin in [12.0, 16.0, 28.0])
        {
          'inset_pt': inset,
          'margin_pt': margin,
          'bottom_pt': LayoutRules.dockBottomPt(
            insetPt: inset,
            marginPt: margin,
          ),
        },
  ],
  'stone_size': [
    for (final (room, height) in [
      (288, 484),
      (288, 300),
      (343, 583),
      (361, 639),
      (361, 640),
      (361, 695),
      (598, 372),
      (608, 980),
      (759, 1322),
      (760, 1322),
      (1180, 940),
    ])
      for (final scale in [1000, 1200, 1500, 1501])
        _stoneSize(room, height, scale),
  ],
  'sheet_title': [
    for (final (room, height) in [(361, 852), (296, 568), (524, 640)])
      for (final scale in [850, 1000, 1200, 3100])
        {
          'room_pt': room,
          'height_pt': height,
          'scale_milli': scale,
          'size_centi_pt': _centi(
            LayoutRules.sheetTitlePt(
              roomPt: room.toDouble(),
              heightPt: height.toDouble(),
              scaleMilli: scale,
            ),
          ),
        },
  ],
  'stage_title': [
    for (final (room, height) in [(361, 759), (296, 548), (632, 1000)])
      for (final scale in [850, 1000, 1300, 3100])
        {
          'room_pt': room,
          'height_pt': height,
          'scale_milli': scale,
          'size_centi_pt': _centi(
            LayoutRules.stageTitlePt(
              roomPt: room.toDouble(),
              heightPt: height.toDouble(),
              scaleMilli: scale,
            ),
          ),
        },
  ],
  'pieces': [
    for (final text in [
      'disaster-movie brain',
      'Call 888-793-9355',
      'skills\u00A0· Not',
      'one\n\ntwo -',
    ])
      {'text': text, 'pieces': LayoutRules.pieces(text)},
  ],
  'title_lines': [
    for (final (words, room) in [
      ([300], 200),
      ([120, 120], 200),
      ([120, 150], 200),
      ([139, 35, 126, 181, 142, 150], 296),
      ([139, 35, 126, 181, 142, 150], 524),
      ([90, 40, 40, 90], 120),
    ])
      {
        'words_pt': words,
        'gap_pt': 10,
        'room_pt': room,
        'words_in_line': LayoutRules.titleLines(
          wordsPt: [for (final word in words) word.toDouble()],
          gapPt: 10,
          roomPt: room.toDouble(),
        ),
      },
  ],
  'heading_width': [
    for (final (normal, room, size, scale) in [
      (100, 361, 30, 1000),
      (78, 140, 21, 1000),
      (100, 361, 54, 1800),
      (88, 331, 40, 1800),
      (100, 604, 56, 3100),
      (100, 296, 56, 3100),
    ])
      {
        'normal_width': normal,
        'room_pt': room,
        'size_pt': size,
        'scale_milli': scale,
        'letter_width': LayoutRules.headingWidth(
          normalWidth: normal,
          roomPt: room.toDouble(),
          sizePt: size.toDouble(),
          scaleMilli: scale,
        ),
      },
  ],
  'reading_width': [
    for (final (room, size) in [
      (361, 17),
      (296, 24),
      (296, 30),
      (296, 40),
      (296, 53),
      (143, 13),
    ])
      {
        'room_pt': room,
        'size_pt': size,
        'letter_width': LayoutRules.readingWidth(
          roomPt: room.toDouble(),
          sizePt: size.toDouble(),
        ),
      },
  ],
  'line_fit': [
    // A line that is [atHundred] points long at 100 percent.
    for (final (room, atHundred) in [
      (400, 400),
      (503, 400),
      (900, 400),
      (201, 400),
      (100, 400),
    ])
      _lineFit(room, atHundred),
  ],
  'columns': [
    for (final width in [288, 339, 340, 361, 598, 716, 720, 928, 1180])
      for (final scale in [850, 1000, 1400, 1500, 1501, 3100])
        {
          'width_pt': width,
          'scale_milli': scale,
          'single_column': LayoutRules.singleColumn(
            widthPt: width,
            scaleMilli: scale,
          ),
          'resets': LayoutRules.columns(
            widthPt: width,
            scaleMilli: scale,
            cellPt: LayoutRules.resetCellPt,
            atLeast: 2,
            atMost: 4,
          ),
          'cards': LayoutRules.columns(
            widthPt: width,
            scaleMilli: scale,
            cellPt: LayoutRules.cardCellPt,
            atLeast: 1,
            atMost: 3,
          ),
        },
  ],
  'word_fit': [
    for (final (room, normal, narrowest, width, thinnest) in [
      (300.0, 300.0, 200.0, 100, 50),
      (299.0, 300.0, 200.0, 100, 50),
      (250.0, 300.0, 200.0, 100, 50),
      (200.0, 300.0, 200.0, 100, 50),
      (160.0, 300.0, 200.0, 100, 50),
      (160.0, 200.0, 200.0, 75, 75),
    ])
      _wordFit(room, normal, narrowest, width, thinnest),
  ],
  'stone_relief': [
    for (var step = 0; step < StoneShape.steps; step++)
      for (final fullness in [0, 143, 500, 857, 929, 1000])
        _relief(step, fullness),
  ],
  'stone_outline': [
    for (final side in ThumbSide.values)
      for (final index in [0, 3, 7])
        {
          'thumb_side': side.name,
          'step': index,
          'points': [
            for (final (x, y) in StoneShape.step(
              index,
              thumbSide: side,
            ).outline(8))
              [(x * 10000).round(), (y * 10000).round()],
          ],
        },
  ],
  'palette_choice': [
    for (final choice in [null, ...PaletteId.values])
      for (final dark in [false, true])
        for (final strong in [false, true])
          {
            'choice': choice?.wire,
            'system_dark': dark,
            'system_high_contrast': strong,
            'palette': ComfortSettings(palette: choice)
                .resolvePalette(systemDark: dark, systemHighContrast: strong)
                .wire,
          },
  ],
};

Object? _state(Edition seed) {
  AppState run(List<AppEvent> events) =>
      events.fold(const AppState(), SteadyishStateMachine.reduce);
  Map<String, Object?> one(String name, List<AppEvent> events) => {
    'name': name,
    'events': [for (final e in events) e.toJson()],
    'state': run(events).toJson(),
  };
  Map<String, Object?> view(String name, List<AppEvent> events) {
    final state = run(events);
    final categories = AppView.categories(state);
    return {
      'name': name,
      'events': [for (final e in events) e.toJson()],
      'categories': [for (final v in categories) v.wire],
      'category_counts': {
        'all': AppView.lifelineCount(seed, state, null),
        for (final v in categories)
          v.wire: AppView.lifelineCount(seed, state, v),
      },
      'open_lifeline_count': AppView.openLifelineCount(seed, state),
      'scoped_lifeline_count': AppView.scopedLifelineCount(seed, state),
      'active_filter_count': AppView.activeFilterCount(state),
      'lifelines': [for (final l in AppView.lifelines(seed, state)) l.id],
      'saved': [for (final l in AppView.savedLifelines(seed, state)) l.id],
      'saved_filtered': [
        for (final l in AppView.filteredSavedLifelines(seed, state)) l.id,
      ],
      'saved_status_counts': {
        'all': AppView.savedLifelineCount(seed, state, null),
        for (final p in LifelineProgress.values)
          p.wire: AppView.savedLifelineCount(seed, state, p),
      },
      'resets': [for (final r in AppView.resets(seed, state)) r.id],
      'caught_up': AppView.caughtUp(seed, state),
    };
  }

  Map<String, Object?> restore(String name, Object? stored) => {
    'name': name,
    'stored': stored,
    'personal': PersonalState.fromJson(stored).toJson(),
  };

  const kids = LifelineCategory.kidsAtHome;
  return {
    'note': _note,
    'cases': [
      one('first launch', const []),
      one('open Shield', const [SelectTab(AppTab.shield)]),
      one('open Resets, then Lifelines', const [
        SelectTab(AppTab.resets),
        SelectTab(AppTab.lifelines),
      ]),
      one('filter and clear', const [
        SelectCategory(LifelineCategory.moneyAndBills),
        SelectCategory(null),
      ]),
      one('field guide search and filters', const [
        SetSearchQuery('  rent\n'),
        SetOpenOnly(openOnly: true),
        SetMaxApplyTime(ApplyTimeFilter.tenMinutes),
        SelectCategory(LifelineCategory.moneyAndBills),
      ]),
      one('clear field guide filters keeps kids setting', const [
        SetIncludeKids(include: true),
        SetSearchQuery('meals'),
        SetOpenOnly(openOnly: true),
        SetMaxApplyTime(ApplyTimeFilter.twentyMinutes),
        SelectCategory(LifelineCategory.houseAndMeals),
        ClearFieldGuideFilters(),
      ]),
      one('order resets', const [
        SelectResetOrder(ResetOrder.shortestFirst),
        SelectResetOrder(ResetOrder.twoMinutesOrLess),
        SelectResetOrder(ResetOrder.all),
      ]),
      one('kids filter while hidden', const [SelectCategory(kids)]),
      one('kids filter while shown', const [
        SetIncludeKids(include: true),
        SelectCategory(kids),
      ]),
      one('kids switched off while filtered', const [
        SetIncludeKids(include: true),
        SelectCategory(kids),
        SetIncludeKids(include: false),
      ]),
      one('save two, let one go', const [
        ToggleSavedLifeline('dollar-for'),
        ToggleSavedLifeline('family-reach'),
        ToggleSavedLifeline('dollar-for'),
      ]),
      one('track progress on a saved program', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        SetLifelineProgress('dollar-for', LifelineProgress.waiting),
        SetLifelineProgress('dollar-for', LifelineProgress.notAFit),
        SetLifelineProgress('not-saved', LifelineProgress.applied),
      ]),
      one('unsaving clears progress', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        SetLifelineNote('dollar-for', 'Called intake desk'),
        ToggleSavedLifeline('dollar-for'),
      ]),
      one('set, clip, and clear a lifeline note', [
        const ToggleSavedLifeline('dollar-for'),
        const ToggleSavedLifeline('family-reach'),
        const SetLifelineNote('not-saved', 'Ignored'),
        SetLifelineNote('dollar-for', 'Line one\nline two\u0007 ${'x' * 140}'),
        const SetLifelineNote('family-reach', 'Sarah Chen - check Jan 4'),
        const SetLifelineNote('family-reach', '   '),
      ]),
      one('filter saved programs by status', const [
        ToggleSavedLifeline('dollar-for'),
        SelectSavedStatusFilter(LifelineProgress.waiting),
        SelectSavedStatusFilter(null),
      ]),
      one('keep a reset on top', const [ToggleFavoriteReset('sunday-dread')]),
      one('read, unread', const [
        ToggleDropRead('one'),
        ToggleDropRead('two'),
        ToggleDropRead('one'),
      ]),
      one('fill the card', const [
        EditUrgent(0, 'Refill the script'),
        EditUrgent(1, 'Call about the claim '),
        EditUrgent(2, 'A third thing'),
        ToggleUrgent(0),
        ToggleUrgent(2),
        EditDelegate('Laundry'),
        ToggleDelegate(),
        EditLeaveUndone('The lawn'),
      ]),
      one('empty a finished line', const [
        EditUrgent(0, 'Refill'),
        ToggleUrgent(0),
        EditUrgent(0, ' '),
      ]),
      one('paste a messy paragraph', [
        EditUrgent(0, 'Line one\nline two\u0007\u202E ${'long ' * 40}'),
      ]),
      one('reset for tomorrow', const [
        EditUrgent(0, 'Refill'),
        ResetForTomorrow(),
      ]),
      one('reset, then undo', const [
        EditUrgent(0, 'Refill'),
        ToggleUrgent(0),
        ResetForTomorrow(),
        UndoReset(),
      ]),
      one('reset, type, undo does nothing', const [
        EditUrgent(0, 'Refill'),
        ResetForTomorrow(),
        EditUrgent(0, 'New'),
        UndoReset(),
      ]),
      one('reset, fields repeat their emptied text, undo', const [
        EditUrgent(0, 'Refill'),
        EditDelegate('Laundry'),
        EditLeaveUndone('The lawn'),
        ResetForTomorrow(),
        EditUrgent(0, ''),
        EditUrgent(1, ''),
        EditDelegate(''),
        EditLeaveUndone(''),
        UndoReset(),
      ]),
      one('fill the blanks', const [
        SetFillValue(ScriptToken.partner, 'Sam'),
        SetFillValue(ScriptToken.day, 'Tuesday'),
        SetFillValue(ScriptToken.day, ''),
      ]),
      one('clear the blanks', const [
        SetFillValue(ScriptToken.name, 'Dana'),
        SetFillValue(ScriptToken.partner, 'Sam'),
        SetFillValue(ScriptToken.day, 'Tuesday'),
        ClearFillValues(),
      ]),
      one('comfort', const [
        SetPalette(PaletteId.eveningHighContrast),
        SetScale(1400),
        SetScale(5000),
        SetThumbSide(ThumbSide.left),
        SetHapticsEnabled(enabled: false),
      ]),
      one('toggle haptics', const [
        SetHapticsEnabled(enabled: false),
        SetHapticsEnabled(enabled: true),
      ]),
      one('back to the device palette', const [
        SetPalette(PaletteId.evening),
        SetPalette(null),
      ]),
      one('a retired program', const [
        ToggleSavedLifeline('old-fund'),
        SetLifelineProgress('old-fund', LifelineProgress.waiting),
        SetLifelineNote('old-fund', 'Waiting on letter'),
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        SetLifelineNote('dollar-for', 'Sent hospital bill'),
        ToggleFavoriteReset('old-reset'),
        ToggleDropRead('one'),
        ToggleDropRead('two'),
        ApplyEdition(dropIds: ['two'], retiredIds: ['old-fund', 'old-reset']),
      ]),
      one('notice dismissed', const [
        ToggleSavedLifeline('old-fund'),
        ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
        DismissRetiredNotice(),
      ]),
      one('unsave, then undo restores progress and index', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        SetLifelineNote('dollar-for', 'Called intake desk'),
        ToggleSavedLifeline('family-reach'),
        SetLifelineProgress('family-reach', LifelineProgress.waiting),
        ToggleSavedLifeline('dollar-for'),
        UndoUnsaveLifeline(),
      ]),
      one('second unsave replaces undo snapshot', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.waiting),
        ToggleSavedLifeline('family-reach'),
        SetLifelineProgress('family-reach', LifelineProgress.notAFit),
        ToggleSavedLifeline('dollar-for'),
        ToggleSavedLifeline('family-reach'),
        UndoUnsaveLifeline(),
      ]),
      one('dismiss removed lifeline clears undo snapshot', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        ToggleSavedLifeline('dollar-for'),
        DismissRemovedLifeline(),
        UndoUnsaveLifeline(),
      ]),
      one('re-saving same lifeline directly clears undo snapshot', const [
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.applied),
        ToggleSavedLifeline('family-reach'),
        ToggleSavedLifeline('dollar-for'),
        ToggleSavedLifeline('dollar-for'),
      ]),
      one('retiring recently unsaved lifeline clears undo snapshot', const [
        ToggleSavedLifeline('old-fund'),
        SetLifelineProgress('old-fund', LifelineProgress.applied),
        ToggleSavedLifeline('old-fund'),
        ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
        UndoUnsaveLifeline(),
      ]),
      one('undo clamps index when saved list shrinks before undo', const [
        ToggleSavedLifeline('old-fund'),
        ToggleSavedLifeline('dollar-for'),
        ToggleSavedLifeline('family-reach'),
        SetLifelineProgress('family-reach', LifelineProgress.waiting),
        ToggleSavedLifeline('family-reach'),
        ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
        UndoUnsaveLifeline(),
      ]),
    ],
    'restores': [
      restore('nothing stored', null),
      restore('nonsense', 'x'),
      restore('one damaged field', {
        'include_kids': true,
        'saved_lifelines': ['dollar-for', 7, 'NOT A SLUG', 'dollar-for'],
        'favorite_resets': 'gone',
        'triage': {
          'urgent': [
            {'text': 'Refill', 'done': true},
          ],
          'delegate': 5,
          'leave_undone': 'Lawn',
        },
        'fill_values': {'partner': 'Sam', 'day': ' ', 'stranger': 'x'},
      }),
      restore('a blank made of hidden characters', {
        'fill_values': {'name': '\u202E\u200B', 'partner': 'Sam\u200B'},
      }),
      restore('a third urgent line', {
        'triage': {
          'urgent': [
            {'text': 'a', 'done': false},
            {'text': '', 'done': true},
            {'text': 'c', 'done': false},
          ],
        },
      }),
      restore('legacy saved list without progress', {
        'saved_lifelines': ['dollar-for', 'family-reach'],
      }),
      restore('damaged progress values and unsaved entries', {
        'saved_lifelines': ['dollar-for', 'family-reach'],
        'lifeline_progress': {
          'dollar-for': 'applied',
          'family-reach': 'not_a_real_status',
          'unsaved-program': 'waiting',
        },
      }),
      restore('progress field has wrong type', {
        'saved_lifelines': ['dollar-for'],
        'lifeline_progress': 'corrupted',
      }),
      restore('legacy saved list without notes', {
        'saved_lifelines': ['dollar-for', 'family-reach'],
        'lifeline_progress': {'dollar-for': 'applied'},
      }),
      restore('damaged note values and unsaved entries', {
        'saved_lifelines': ['dollar-for', 'family-reach'],
        'lifeline_notes': {
          'dollar-for': 'Sarah Chen\nJan 4\u200B',
          'family-reach': '  \u202E  ',
          'unsaved-program': 'Should drop',
        },
      }),
      restore('notes field has wrong type', {
        'saved_lifelines': ['dollar-for'],
        'lifeline_notes': 'corrupted',
      }),
    ],
    'views': [
      view('first launch', const []),
      view('work and legal', const [
        SelectCategory(LifelineCategory.workAndLegal),
      ]),
      view('kids at home', const [
        SetIncludeKids(include: true),
        SelectCategory(kids),
      ]),
      view('search open quick programs', const [
        SetSearchQuery('rent'),
        SetOpenOnly(openOnly: true),
        SetMaxApplyTime(ApplyTimeFilter.tenMinutes),
      ]),
      view('twenty minutes or less with kids', const [
        SetIncludeKids(include: true),
        SetMaxApplyTime(ApplyTimeFilter.twentyMinutes),
      ]),
      view('saved and kept', const [
        ToggleSavedLifeline('kesem'),
        ToggleSavedLifeline('dollar-for'),
        ToggleSavedLifeline('gone'),
        ToggleFavoriteReset('sunday-dread'),
        ToggleFavoriteReset('before-sleep'),
      ]),
      view('saved filtered by status', const [
        ToggleSavedLifeline('family-reach'),
        SetLifelineProgress('family-reach', LifelineProgress.applied),
        ToggleSavedLifeline('dollar-for'),
        SetLifelineProgress('dollar-for', LifelineProgress.waiting),
        ToggleSavedLifeline('culinary-care'),
        SelectSavedStatusFilter(LifelineProgress.waiting),
      ]),
      view('saved filtered with zero matches', const [
        ToggleSavedLifeline('family-reach'),
        SetLifelineProgress('family-reach', LifelineProgress.applied),
        SelectSavedStatusFilter(LifelineProgress.notAFit),
      ]),
      view('resets shortest first', const [
        ToggleFavoriteReset('waiting-on-scan-results'),
        SelectResetOrder(ResetOrder.shortestFirst),
      ]),
      view('resets two minutes or less', const [
        ToggleFavoriteReset('waiting-on-scan-results'),
        ToggleFavoriteReset('snapped-over-dishes'),
        SelectResetOrder(ResetOrder.twoMinutesOrLess),
      ]),
    ],
  };
}
