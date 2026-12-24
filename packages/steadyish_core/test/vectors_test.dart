import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

/// Runs the Dart code against the committed vectors. The Swift tests read the
/// same files, so both sides are held to one set of answers.
Map<String, Object?> _load(String name) =>
    readJsonObject('test_vectors/$name.json');

List<Map<String, Object?>> _cases(Object? list) =>
    (list! as List<Object?>).cast<Map<String, Object?>>();

Map<String, Object?> _object(Object? value) => value! as Map<String, Object?>;

Map<String, Uint8List> _keys(Object? json) => {
  for (final MapEntry(:key, :value) in _object(json).entries)
    key: base64Decode(value! as String),
};

Object? _patched(Object? root, Map<String, Object?> patch) {
  final path = patch['path']! as List<Object?>;
  dynamic node = root;
  for (final step in path.take(path.length - 1)) {
    // ignore: avoid_dynamic_calls
    node = node[step];
  }
  if (patch['remove'] == true) {
    (node as Map<String, Object?>).remove(path.last);
  } else {
    // ignore: avoid_dynamic_calls
    node[path.last] = patch['value'];
  }
  return root;
}

void main() {
  test('Ed25519', () async {
    final cases = _cases(_load('ed25519_rfc8032')['cases']);
    expect(cases.where((c) => c['valid'] == true), hasLength(3));
    expect(cases.where((c) => c['valid'] == false).length, greaterThan(5));
    for (final c in cases) {
      expect(
        await Ed25519Verifier.verify(
          message: base64Decode(c['message']! as String),
          signature: base64Decode(c['signature']! as String),
          publicKey: base64Decode(c['public_key']! as String),
        ),
        c['valid'],
        reason: c['name']! as String,
      );
    }
  });

  test('audio digests and clip names', () {
    final json = _load('audio_sha256_vectors');
    for (final c in _cases(json['digests'])) {
      expect(
        AudioDigest.matches(
          base64Decode(c['bytes']! as String),
          c['sha256']! as String,
        ),
        c['matches'],
        reason: c['name']! as String,
      );
    }
    for (final c in _cases(json['clip_urls'])) {
      expect(
        AudioAsset.urlFor(
          clipId: c['clip_id']! as String,
          sha256: c['sha256']! as String,
        ),
        c['url'],
      );
    }
  });

  test('a good edition verifies', () async {
    final json = _load('edition_valid_triad');
    final verified =
        await EditionVerifier(trustedKeys: _keys(json['trusted_keys'])).verify(
          utf8.encode(json['envelope_text']! as String),
          watermark: const WatermarkGuard(),
          now: DateTime.parse(json['now']! as String),
        );
    expect(verified.payloadSha256, json['payload_sha256']);
    expect(verified.edition.toJson(), json['payload']);
  });

  test('fields added later change nothing', () {
    final json = _load('edition_valid_triad');
    final additions = _cases(json['later_fields']);
    expect(additions.length, greaterThan(8));
    final envelope = _object(jsonDecode(json['envelope_text']! as String));
    expect(
      SignedEditionEnvelope.fromJson({...envelope, 'a_later_field': true})
          .payload,
      base64Decode(envelope['payload']! as String),
    );
    for (final c in additions) {
      final payload = _patched(jsonDecode(jsonEncode(json['payload'])), c);
      expect(payload, isNot(json['payload']), reason: c['name']! as String);
      expect(
        Edition.fromJson(payload).toJson(),
        json['payload'],
        reason: c['name']! as String,
      );
    }
  });

  test('every bad edition is refused for the stated reason', () async {
    final json = _load('edition_invalid_cases');
    final verifier = EditionVerifier(trustedKeys: _keys(json['trusted_keys']));
    final envelopes = _cases(json['envelopes']);
    for (final c in envelopes) {
      final mark = c['watermark'] as Map<String, Object?>?;
      await expectLater(
        verifier.verify(
          utf8.encode(c['text']! as String),
          watermark: WatermarkGuard(
            lastPublishedAt: mark == null
                ? null
                : DateTime.parse(mark['last_published_at']! as String),
            lastPayloadSha256: mark?['last_payload_sha256'] as String?,
          ),
          now: DateTime.parse(json['now']! as String),
        ),
        throwsA(
          isA<EditionVerificationException>().having(
            (e) => e.reason.wire,
            'reason',
            c['expect'],
          ),
        ),
        reason: c['name']! as String,
      );
    }
    expect(
      envelopes.map((c) => c['expect']).toSet(),
      EditionFailure.values.map((f) => f.wire).toSet(),
    );
  });

  test('every damaged payload is refused where it is damaged', () {
    final base = _load('edition_valid_triad')['payload'];
    final patches = _cases(_load('edition_invalid_cases')['payload_patches']);
    expect(patches.length, greaterThan(40));
    for (final c in patches) {
      final payload = _patched(jsonDecode(jsonEncode(base)), c);
      expect(
        () => Edition.fromJson(payload),
        throwsA(
          isA<WireFormatException>().having(
            (e) => e.path,
            'path',
            c['expect_path'],
          ),
        ),
        reason: c['name']! as String,
      );
    }
  });

  test('haptic patterns, scores and the pacer clock', () {
    final json = _load('haptic_pattern_vectors');
    final envelope = DesignTokens.fromJson(
      readJson('config/design_tokens.json'),
    ).haptics;
    HapticPattern read(Map<String, Object?> c) =>
        HapticPattern.fromReader(JsonReader(c['pattern'], r'$'));
    for (final c in _cases(json['valid'])) {
      final pattern = read(c);
      final name = c['name']! as String;
      expect(HapticPatternValidator.validate(pattern), isEmpty, reason: name);
      expect(pattern.totalMs, c['total_ms'], reason: name);
      final score = HapticScore.build(pattern, envelope);
      expect(
        [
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
        c['swells'],
        reason: name,
      );
      expect(
        [
          for (final t in score.taps)
            [t.atMs, t.intensityMilli, t.sharpnessMilli],
        ],
        c['taps'],
        reason: name,
      );
      for (final f in _cases(c['frames'])) {
        final frame = PacerFrame.at(pattern, f['ms']! as int);
        expect(
          {
            'ms': f['ms'],
            'phase': frame.phase.wire,
            'breath': frame.breath,
            'phase_progress_milli': frame.phaseProgressMilli,
            'turn_milli': frame.turnMilli,
            'finished': frame.finished,
          },
          f,
          reason: '$name at ${f['ms']}',
        );
      }
    }
    for (final c in _cases(json['invalid'])) {
      expect(
        HapticPatternValidator.validate(read(c)).map((i) => i.field),
        c['fields'],
        reason: c['name']! as String,
      );
    }
  });

  test('script filling', () {
    final json = _load('script_interpolation_vectors');
    ScriptToken token(Object? wire) =>
        ScriptToken.values.firstWhere((t) => t.wire == wire);
    for (final c in _cases(json['fills'])) {
      final out = ScriptFill.fill(c['body']! as String, {
        for (final MapEntry(:key, :value) in _object(c['values']).entries)
          token(key): value! as String,
      });
      expect(out.text, c['text'], reason: c['name']! as String);
      expect(out.missing.map((t) => t.wire), c['missing']);
    }
    for (final c in _cases(json['cleaned'])) {
      expect(ScriptFill.clean(c['value']! as String), c['cleaned']);
    }
  });

  test('contrast and layout', () {
    final json = _load('design_wcag_vectors');
    for (final c in _cases(json['contrast'])) {
      final ratio = SrgbColor.parse(c['foreground']! as String)
          .contrastWith(SrgbColor.parse(c['background']! as String));
      expect((ratio * 100).floor(), c['ratio_centi']);
      expect(ratio, greaterThanOrEqualTo(c['minimum']! as num));
    }
    for (final c in _cases(json['blue_ceiling'])) {
      expect(
        SrgbColor.parse(c['color']! as String).isHospitalBlue,
        c['too_blue'],
      );
    }
    for (final c in _cases(json['text_scale'])) {
      expect(
        LayoutRules.textScaleMilli(
          dynamicTypeMilli: c['dynamic_type_milli']! as int,
          comfortMilli: c['comfort_milli']! as int,
        ),
        c['scale_milli'],
      );
    }
    for (final c in _cases(json['layout'])) {
      final width = c['width_pt']! as int;
      final scale = c['scale_milli']! as int;
      expect({
        'width_pt': width,
        'scale_milli': scale,
        'single_column': LayoutRules.singleColumn(
          widthPt: width,
          scaleMilli: scale,
        ),
        'utilities_in_flow': LayoutRules.utilitiesInFlow(scaleMilli: scale),
        'one_bar': LayoutRules.oneBar(widthPt: width),
        'headline_centi_pt':
            (LayoutRules.headlinePt(basePt: 34, scaleMilli: scale) * 100)
                .round(),
        'dock_label_centi_pt':
            (LayoutRules.dockLabelPt(basePt: 16, scaleMilli: scale) * 100)
                .round(),
        'dock_tab_centi_pt': (LayoutRules.dockTabWidthPt(widthPt: width) * 100)
            .round(),
      }, c);
    }
    for (final c in _cases(json['palette_choice'])) {
      expect(
        ComfortSettings.fromJson({'palette': c['choice']})
            .resolvePalette(
              systemDark: c['system_dark']! as bool,
              systemHighContrast: c['system_high_contrast']! as bool,
            )
            .wire,
        c['palette'],
      );
    }
  });

  test('app state', () {
    final json = _load('state_machine_vectors');
    final seen = <String>{};
    for (final c in _cases(json['cases'])) {
      var state = const AppState();
      for (final raw in _cases(c['events'])) {
        seen.add(raw['type']! as String);
        state = SteadyishStateMachine.reduce(state, AppEvent.fromJson(raw));
      }
      expect(state.toJson(), c['state'], reason: c['name']! as String);
    }
    expect(seen, AppEvent.types);
    for (final c in _cases(json['restores'])) {
      expect(
        PersonalState.fromJson(c['stored']).toJson(),
        c['personal'],
        reason: c['name']! as String,
      );
    }
    final edition = Edition.fromJson(
      readJson('ios/Steadyish/Resources/seed_edition.json'),
    );
    for (final c in _cases(json['views'])) {
      var state = const AppState();
      for (final raw in _cases(c['events'])) {
        state = SteadyishStateMachine.reduce(state, AppEvent.fromJson(raw));
      }
      expect({
        'name': c['name'],
        'events': c['events'],
        'categories': [for (final v in AppView.categories(state)) v.wire],
        'lifelines': [for (final l in AppView.lifelines(edition, state)) l.id],
        'saved': [for (final l in AppView.savedLifelines(edition, state)) l.id],
        'resets': [for (final r in AppView.resets(edition, state)) r.id],
        'caught_up': AppView.caughtUp(edition, state),
      }, c);
    }
  });
}
