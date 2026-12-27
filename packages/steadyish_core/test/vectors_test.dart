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
            'fullness_milli': frame.fullnessMilli,
            'still_milli': frame.stillMilli,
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
    final palettes = DesignTokens.fromJson(
      readJson('config/design_tokens.json'),
    ).palettes;
    for (final c in _cases(json['contrast'])) {
      final palette = palettes.values.firstWhere(
        (p) => p.id.wire == c['palette'],
      );
      final front = SrgbColor.parse(c['foreground_color']! as String);
      final back = SrgbColor.parse(c['background_color']! as String);
      expect(palette.colors[c['foreground']], front);
      expect(palette.colors[c['background']], back);
      final ratio = front.contrastWith(back);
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
    for (final c in _cases(json['type'])) {
      expect(
        (LayoutRules.typePt(
                  basePt: c['base_pt']! as int,
                  scaleMilli: c['scale_milli']! as int,
                  stopsAtPt: c['stops_at_pt'] as int?,
                ) *
                100)
            .round(),
        c['size_centi_pt'],
      );
    }
    for (final c in _cases(json['window'])) {
      final width = c['width_pt']! as int;
      final height = c['height_pt']! as int;
      expect({
        'width_pt': width,
        'height_pt': height,
        'rail': LayoutRules.usesRail(widthPt: width, heightPt: height),
        'painted_title_centi_pt':
            (LayoutRules.paintedTitlePt(widthPt: width, heightPt: height) * 100)
                .round(),
        for (final scale in [1000, 3100])
          'dock_tab_at_${scale}_centi_pt':
              (LayoutRules.dockTabWidthPt(widthPt: width, scaleMilli: scale) *
                      100)
                  .round(),
      }, c);
    }
    for (final c in _cases(json['stamp'])) {
      expect(
        LayoutRules.stampIsOnTop(
          roomPt: (c['room_pt']! as num).toDouble(),
          scaleMilli: c['scale_milli']! as int,
        ),
        c['on_top'],
      );
    }
    for (final c in _cases(json['dock_bottom'])) {
      expect(
        LayoutRules.dockBottomPt(
          insetPt: (c['inset_pt']! as num).toDouble(),
          marginPt: (c['margin_pt']! as num).toDouble(),
        ),
        c['bottom_pt'],
      );
    }
    for (final c in _cases(json['glyphs'])) {
      final glyph = Glyph.values.byName(c['name']! as String);
      expect(glyph.steps.map((step) => step.command).join(), c['steps']);
      final (x, y) = glyph.steps
          .lastWhere((step) => step.points.isNotEmpty)
          .points
          .last;
      expect([x, y], c['ends_at']);
    }
    for (final c in _cases(json['margin'])) {
      expect(
        LayoutRules.marginPt(
          widthPt: c['width_pt']! as int,
          scaleMilli: c['scale_milli']! as int,
        ),
        c['margin_pt'],
      );
    }
    for (final c in _cases(json['stone_size'])) {
      final room = (c['room_pt']! as num).toDouble();
      final height = (c['height_pt']! as num).toDouble();
      expect(
        LayoutRules.stoneIsBeside(
          roomPt: room,
          heightPt: height,
          scaleMilli: c['scale_milli']! as int,
        ),
        c['beside'],
      );
      expect(
        LayoutRules.subtitleIsAbove(
          heightPt: height,
          scaleMilli: c['scale_milli']! as int,
        ),
        c['subtitle_above'],
      );
      final size = LayoutRules.stonePt(
        roomPt: room,
        heightPt: height,
        scaleMilli: c['scale_milli']! as int,
        isBeside: c['beside']! as bool,
      );
      expect((size * 100).round(), c['stone_centi_pt']);
    }
    for (final c in _cases(json['sheet_title'])) {
      final size = LayoutRules.sheetTitlePt(
        roomPt: (c['room_pt']! as num).toDouble(),
        heightPt: (c['height_pt']! as num).toDouble(),
        scaleMilli: c['scale_milli']! as int,
      );
      expect((size * 100).round(), c['size_centi_pt']);
    }
    for (final c in _cases(json['stage_title'])) {
      final size = LayoutRules.stageTitlePt(
        roomPt: (c['room_pt']! as num).toDouble(),
        heightPt: (c['height_pt']! as num).toDouble(),
        scaleMilli: c['scale_milli']! as int,
      );
      expect((size * 100).round(), c['size_centi_pt']);
    }
    for (final c in _cases(json['pieces'])) {
      expect(LayoutRules.pieces(c['text']! as String), c['pieces']);
    }
    for (final c in _cases(json['title_lines'])) {
      expect(
        LayoutRules.titleLines(
          wordsPt: [
            for (final word in c['words_pt']! as List<Object?>)
              (word! as num).toDouble(),
          ],
          gapPt: (c['gap_pt']! as num).toDouble(),
          roomPt: (c['room_pt']! as num).toDouble(),
        ),
        c['words_in_line'],
      );
    }
    for (final c in _cases(json['heading_width'])) {
      expect(
        LayoutRules.headingWidth(
          normalWidth: c['normal_width']! as int,
          roomPt: (c['room_pt']! as num).toDouble(),
          sizePt: (c['size_pt']! as num).toDouble(),
          scaleMilli: c['scale_milli']! as int,
        ),
        c['letter_width'],
      );
    }
    for (final c in _cases(json['reading_width'])) {
      expect(
        LayoutRules.readingWidth(
          roomPt: (c['room_pt']! as num).toDouble(),
          sizePt: (c['size_pt']! as num).toDouble(),
        ),
        c['letter_width'],
      );
    }
    for (final c in _cases(json['line_fit'])) {
      final atHundred = c['length_at_100_pt']! as int;
      final fit = LayoutRules.fitLine(
        roomPt: (c['room_pt']! as num).toDouble(),
        narrowestWidth: 50,
        widestWidth: 150,
        measure: (letterWidth) => atHundred * letterWidth / 100,
      );
      expect(fit.letterWidth.round(), c['letter_width']);
      expect((fit.share * 1000).round(), c['share_milli']);
    }
    for (final c in _cases(json['columns'])) {
      final width = c['width_pt']! as int;
      final scale = c['scale_milli']! as int;
      int fit(int cellPt, int atLeast, int atMost) => LayoutRules.columns(
        widthPt: width,
        scaleMilli: scale,
        cellPt: cellPt,
        atLeast: atLeast,
        atMost: atMost,
      );
      expect({
        'width_pt': width,
        'scale_milli': scale,
        'single_column': LayoutRules.singleColumn(
          widthPt: width,
          scaleMilli: scale,
        ),
        'resets': fit(LayoutRules.resetCellPt, 2, 4),
        'cards': fit(LayoutRules.cardCellPt, 1, 3),
      }, c);
    }
    for (final c in _cases(json['word_fit'])) {
      final fit = LayoutRules.fitWord(
        roomPt: (c['room_pt']! as num).toDouble(),
        normalPt: (c['normal_pt']! as num).toDouble(),
        narrowestPt: (c['narrowest_pt']! as num).toDouble(),
        normalWidth: c['normal_width']! as int,
        narrowestWidth: c['narrowest_width']! as int,
      );
      expect(fit.letterWidth.round(), c['letter_width']);
      expect((fit.share * 1000).round(), c['share_milli']);
    }
    for (final c in _cases(json['stone_relief'])) {
      final relief = StoneShape.relief(
        c['step']! as int,
        fullnessMilli: c['fullness_milli']! as int,
      );
      expect((relief.lift * 1000).round(), c['lift_milli']);
      expect((relief.warmth * 1000).round(), c['warmth_milli']);
    }
    for (final c in _cases(json['stone_outline'])) {
      final step = StoneShape.step(
        c['step']! as int,
        thumbSide: ThumbSide.values.byName(c['thumb_side']! as String),
      );
      expect([
        for (final (x, y) in step.outline(8))
          [(x * 10000).round(), (y * 10000).round()],
      ], c['points']);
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
      final categories = AppView.categories(state);
      expect({
        'name': c['name'],
        'events': c['events'],
        'categories': [for (final v in categories) v.wire],
        'category_counts': {
          'all': AppView.lifelineCount(edition, state, null),
          for (final v in categories)
            v.wire: AppView.lifelineCount(edition, state, v),
        },
        'open_lifeline_count': AppView.openLifelineCount(edition, state),
        'scoped_lifeline_count': AppView.scopedLifelineCount(edition, state),
        'active_filter_count': AppView.activeFilterCount(state),
        'lifelines': [for (final l in AppView.lifelines(edition, state)) l.id],
        'saved': [for (final l in AppView.savedLifelines(edition, state)) l.id],
        'saved_filtered': [
          for (final l in AppView.filteredSavedLifelines(edition, state)) l.id,
        ],
        'saved_status_counts': {
          'all': AppView.savedLifelineCount(edition, state, null),
          for (final p in LifelineProgress.values)
            p.wire: AppView.savedLifelineCount(edition, state, p),
        },
        'resets': [for (final r in AppView.resets(edition, state)) r.id],
        'caught_up': AppView.caughtUp(edition, state),
      }, c);
    }
  });
}
