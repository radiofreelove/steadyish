import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/sample_edition.dart';

Matcher _failsAt(String path) => throwsA(
  isA<WireFormatException>().having((e) => e.path, 'path', contains(path)),
);

void main() {
  group('wire enums', () {
    test('match the frozen names and counts', () {
      expect(LifelineCategory.values.map((v) => v.wire), [
        'money_and_bills',
        'house_and_meals',
        'work_and_legal',
        'travel_and_flights',
        'resets_and_retreats',
        'peer_low_pressure',
        'kids_at_home',
      ]);
      expect(LiveStatus.values.map((v) => v.wire), [
        'open',
        'waitlist_or_seasonal',
        'paused',
        'verify_on_site',
      ]);
      expect(EvidenceMechanism.values.map((v) => v.wire), [
        'cyclic_sighing_rct',
        'act_cognitive_defusion',
        'threat_system_compassion',
        'dyadic_coping',
        'cbt_i_stimulus_control',
        'somatic_pmr',
      ]);
      expect(ScriptCategory.values.map((v) => v.wire), [
        'updates_no_interrogation',
        'concrete_errand_delegation',
        'shutting_down_unsolicited_cures',
        'holding_boundaries_rest',
      ]);
      expect(DropKind.values.map((v) => v.wire), [
        'grant_alert',
        'rights_or_policy',
        'caregiver_study',
      ]);
    });

    test('reject a name outside the frozen list', () {
      final json = sampleEditionJson();
      firstOf(json, 'lifelines')['live_status'] = 'probably_open';
      expect(
        () => Edition.fromJson(json),
        _failsAt(r'$.lifelines[0].live_status'),
      );
    });
  });

  group('edition codec', () {
    test('round trips every field', () {
      final json = sampleEditionJson();
      expect(Edition.fromJson(json).toJson(), equals(json));
    });

    test('reads values into typed models', () {
      final edition = Edition.fromJson(sampleEditionJson());
      expect(edition.publishedAt, DateTime.utc(2027, 1, 18, 11, 13, 2));
      expect(edition.lifelines.single.category, LifelineCategory.houseAndMeals);
      expect(edition.resets.first.hapticPattern.topUpInhaleMs, 1000);
      expect(edition.resets.first.audio!.bytes, 768412);
      expect(edition.resets.last.audio, isNull);
      expect(edition.crisisHelplines.first.phoneOrSms, '988');
    });

    test('ignores keys added by a later release', () {
      final json = sampleEditionJson()..['new_section'] = [1, 2, 3];
      expect(Edition.fromJson(json).lifelines, hasLength(1));
    });

    test('rejects a missing or empty required field', () {
      final missing = sampleEditionJson();
      firstOf(missing, 'lifelines').remove('the_catch');
      expect(
        () => Edition.fromJson(missing),
        _failsAt(r'$.lifelines[0].the_catch'),
      );
      final empty = sampleEditionJson();
      firstOf(empty, 'lifelines')['the_catch'] = '   ';
      expect(
        () => Edition.fromJson(empty),
        _failsAt(r'$.lifelines[0].the_catch'),
      );
    });

    test('rejects a wrong type instead of converting it', () {
      final json = sampleEditionJson();
      firstOf(json, 'lifelines')['apply_minutes'] = '5';
      expect(
        () => Edition.fromJson(json),
        _failsAt(r'$.lifelines[0].apply_minutes'),
      );
    });

    test('rejects the wrong format or version', () {
      expect(
        () => Edition.fromJson(sampleEditionJson()..['format'] = 'other'),
        _failsAt(r'$.format'),
      );
      expect(
        () => Edition.fromJson(sampleEditionJson()..['version'] = 2),
        _failsAt(r'$.version'),
      );
    });

    test('rejects impossible dates and times without a UTC marker', () {
      expect(
        () => Edition.fromJson(
          sampleEditionJson()..['edition_date'] = '2027-02-30',
        ),
        _failsAt(r'$.edition_date'),
      );
      expect(
        () => Edition.fromJson(
          sampleEditionJson()..['published_at'] = '2027-01-18T11:13:02',
        ),
        _failsAt(r'$.published_at'),
      );
    });

    test('rejects links that are not plain https', () {
      for (final url in [
        'http://cleaningforareason.org/',
        'https://user:pass@cleaningforareason.org/',
        'https://cleaningforareason.org:8443/',
        'javascript:alert(1)',
        'https://',
      ]) {
        final json = sampleEditionJson();
        firstOf(json, 'lifelines')['url'] = url;
        expect(
          () => Edition.fromJson(json),
          _failsAt(r'$.lifelines[0].url'),
          reason: url,
        );
      }
    });

    test('rejects more than four weekly drop cards', () {
      final json = sampleEditionJson();
      final card = firstOf(json, 'weekly_drop');
      json['weekly_drop'] = [
        for (var i = 0; i < 5; i++) {...card, 'id': 'card-$i'},
      ];
      expect(() => Edition.fromJson(json), _failsAt(r'$.weekly_drop'));
    });

    test('rejects duplicate ids and ids that were retired', () {
      final duplicate = sampleEditionJson();
      final reset = firstOf(duplicate, 'resets');
      duplicate['resets'] = [reset, reset];
      expect(() => Edition.fromJson(duplicate), _failsAt(r'$.resets[1].id'));

      final retired = sampleEditionJson()
        ..['retired_ids'] = ['cleaning-for-a-reason'];
      expect(() => Edition.fromJson(retired), _failsAt(r'$.retired_ids'));
    });

    test('rejects an edition without the 988 lifeline', () {
      final json = sampleEditionJson();
      json['crisis_helplines'] = [
        (json['crisis_helplines']! as List<Object?>).last,
      ];
      expect(() => Edition.fromJson(json), _failsAt(r'$.crisis_helplines'));
    });

    test('decodes legacy five-field version 1 crisis helplines', () {
      final json = sampleEditionJson();
      json['crisis_helplines'] = [
        {
          'name': '988 Suicide & Crisis Lifeline',
          'action_label': 'Call or text 988',
          'phone_or_sms': '988',
          'url': 'https://988lifeline.org',
          'availability': 'Free, confidential, 24/7 (US)',
        },
        {
          'name': 'Cancer Support Helpline',
          'action_label': 'Call 888-793-9355',
          'phone_or_sms': '888-793-9355',
          'url':
              'https://www.cancersupportcommunity.org/cancer-support-helpline',
          'availability': 'Free (US)',
        },
      ];
      final edition = Edition.fromJson(json);
      expect(edition.crisisHelplines, hasLength(2));
      for (final line in edition.crisisHelplines) {
        expect(line.chatUrl, isNull);
        expect(line.supportsSms, isNull);
        expect(line.smsBody, isNull);
        expect(line.reassurance, isNull);
      }
    });

    test('validates optional crisis helpline fields when present', () {
      final badChat = sampleEditionJson();
      firstOf(badChat, 'crisis_helplines')['chat_url'] =
          'http://988lifeline.org/chat/';
      expect(
        () => Edition.fromJson(badChat),
        _failsAt(r'$.crisis_helplines[0].chat_url'),
      );

      final badSmsFlag = sampleEditionJson();
      firstOf(badSmsFlag, 'crisis_helplines')['supports_sms'] = 'yes';
      expect(
        () => Edition.fromJson(badSmsFlag),
        _failsAt(r'$.crisis_helplines[0].supports_sms'),
      );

      final blankReassurance = sampleEditionJson();
      firstOf(blankReassurance, 'crisis_helplines')['reassurance'] = '   ';
      expect(
        () => Edition.fromJson(blankReassurance),
        _failsAt(r'$.crisis_helplines[0].reassurance'),
      );
    });
  });

  group('copies', () {
    test('a new check result changes three fields and nothing else', () {
      final json = firstOf(sampleEditionJson(), 'lifelines');
      final before = Lifeline.fromReader(JsonReader(json, 'x'));
      final after = before.withStatus(
        status: LiveStatus.paused,
        note: 'The intake form says it is closed.',
        checkedAt: DateTime.utc(2027, 2, 1, 14, 30),
      );
      expect(after.toJson(), {
        ...before.toJson(),
        'live_status': 'paused',
        'status_note': 'The intake form says it is closed.',
        'last_checked_at': '2027-02-01T14:30:00Z',
      });
    });

    test('audio can be attached and taken away without touching the rest', () {
      final json = firstOf(sampleEditionJson(), 'resets');
      final before = ResetItem.fromReader(JsonReader(json, 'x'));
      final silent = before.withAudio(null);
      expect(silent.toJson(), {...before.toJson(), 'audio': null});
      expect(silent.withAudio(before.audio).toJson(), before.toJson());
    });
  });

  group('audio asset', () {
    Map<String, Object?> withAudio(String key, Object? value) {
      final json = sampleEditionJson();
      final audio = firstOf(json, 'resets')['audio']! as Map<String, Object?>;
      audio[key] = value;
      return json;
    }

    test('must sit under the audio prefix with its own hash in the name', () {
      for (final url in [
        'https://evil.example/audio/v1/parked-car-before-clinic.a1b2c3d4e5f6.m4a',
        'https://readsteadyish.com/audio/v1/parked-car-before-clinic.ffffffffffff.m4a',
        'https://readsteadyish.com/audio/v1/other-clip.a1b2c3d4e5f6.m4a',
        'https://readsteadyish.com/audio/v1/../x/parked-car-before-clinic.a1b2c3d4e5f6.m4a',
      ]) {
        expect(
          () => Edition.fromJson(withAudio('url', url)),
          _failsAt(r'$.resets[0].audio.url'),
          reason: url,
        );
      }
    });

    test('must stay inside the size, length and digest limits', () {
      expect(
        () => Edition.fromJson(withAudio('bytes', 1500001)),
        _failsAt('audio.bytes'),
      );
      expect(
        () => Edition.fromJson(withAudio('duration_seconds', 261)),
        _failsAt('audio.duration_seconds'),
      );
      expect(
        () => Edition.fromJson(withAudio('sha256', 'A' * 64)),
        _failsAt('audio.sha256'),
      );
      expect(
        () => Edition.fromJson(withAudio('codec', 'mp3')),
        _failsAt('audio.codec'),
      );
    });
  });

  test('haptic patterns outside the safe range are refused', () {
    final json = sampleEditionJson();
    (firstOf(json, 'resets')['haptic_pattern']!
            as Map<String, Object?>)['intensity_milli'] =
        1000;
    expect(() => Edition.fromJson(json), _failsAt('haptic_pattern'));
  });

  group('JSON reader', () {
    test('lists its keys in file order', () {
      expect(JsonReader(<String, Object?>{'b': 1, 'a': 2}, r'$').keys, [
        'b',
        'a',
      ]);
    });

    test('reads a list of whole numbers inside a range', () {
      final r = JsonReader(<String, Object?>{
        'ok': [1, 5],
        'high': [1, 6],
        'mixed': [1, '5'],
        'fraction': [1.5],
        'none': <Object?>[],
      }, r'$');
      expect(r.integers('ok', min: 1, max: 5), [1, 5]);
      for (final key in ['high', 'mixed', 'fraction', 'none', 'missing']) {
        expect(
          () => r.integers(key, min: 1, max: 5),
          _failsAt('\$.$key'),
          reason: key,
        );
      }
    });
  });
}
