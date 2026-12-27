import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'rule_fixtures.dart';

Set<RuleId> _sentence(String text) =>
    RuleEngine.checkSentence(text).map((f) => f.rule).toSet();

void main() {
  group('tone rules leave honest sentences alone', () {
    for (final text in [
      'My wife was diagnosed in March.',
      'This does not treat depression, and it does not replace therapy.',
      'The flight attendant is right: put your own oxygen mask on first in a cabin.',
      'Medicare Part D rarely applies if you are under 65.',
      'The team changed the diagnosis code on the claim.',
      'Battery at four percent, parking stub in your teeth.',
      'Ask the pharmacist what to do about a missed dose.',
      'A gift card for gas is worth more than a casserole.',
      'The coffee is strong and the wifi is not.',
      'She has the energy for one errand today.',
      'The trip takes an hour each way.',
      'It gives you time to call the plan back.',
    ]) {
      test(text, () => expect(_sentence(text), isEmpty));
    }
  });

  group('tone rules catch the sneaky versions', () {
    for (final (text, rule) in [
      ('Stay positive, it helps.', RuleId.toxicPositivityReason),
      ('This happened for a reason.', RuleId.toxicPositivityReason),
      ('Maybe it all happens for a reason.', RuleId.toxicPositivityReason),
      ('A blessing in disguise, honestly.', RuleId.toxicPositivityReason),
      ('She is losing her battle.', RuleId.toxicHeroWarrior),
      ('Put on your own oxygen mask first.', RuleId.patronizingSelfCareCliche),
      ('Just relax and breathe.', RuleId.patronizingSelfCareCliche),
      ('Your cancer journey is a gift.', RuleId.toxicPositivityReason),
      ('We are with you on this journey.', RuleId.patronizingSelfCareCliche),
      ('Stay strong for him.', RuleId.toxicPositivityReason),
      ("Hang in there, you've got this.", RuleId.toxicPositivityReason),
      ('You are such a brave caregiver.', RuleId.toxicHeroWarrior),
      ('So inspiring how you do it all.', RuleId.toxicHeroWarrior),
      ('Remember to practice self-care.', RuleId.patronizingSelfCareCliche),
      ('You cannot pour from an empty cup.', RuleId.patronizingSelfCareCliche),
      ('Take some me time to recharge.', RuleId.patronizingSelfCareCliche),
      ('Trust the universe.', RuleId.wooManifestOrEnergy),
      ('Send her positive energy.', RuleId.wooManifestOrEnergy),
      ('Healing crystals can help.', RuleId.wooManifestOrEnergy),
      (
        'Skip tonight\'s dose if you are tired.',
        RuleId.unsolicitedMedicalAdvice,
      ),
      ("Pick tonight's two essential meds.", RuleId.unsolicitedMedicalAdvice),
      ('Flush toxins with alkaline water.', RuleId.wooManifestOrEnergy),
      ('This cures anxiety.', RuleId.therapyOrDiagnosisClaim),
      ('Use it to diagnose yourself.', RuleId.therapyOrDiagnosisClaim),
      ('Badge unlocked. Keep your streak.', RuleId.formStreakOrGuiltCopy),
      ('Wait \u2013 there is more.', RuleId.formLongDash),
      ('Say \u201Cno\u201D today.', RuleId.formCurlyQuote),
      ('Call {{name}} now.', RuleId.formPlaceholder),
    ]) {
      test(text, () => expect(_sentence(text), contains(rule)));
    }
  });

  group('source prefilters', () {
    Set<RuleId> check(SourceCandidate c) =>
        SourceRules.check(c, today: today).map((f) => f.rule).toSet();

    test('keep a caregiver study that mentions mortality in passing', () {
      expect(
        check(
          source(
            title: 'Mortality salience and family caregiver distress: a trial',
          ),
        ),
        isEmpty,
      );
    });

    test('use a different age limit for each kind of source', () {
      SourceCandidate aged(SourceKind kind, int days) => source(
        kind: kind,
        publishedOn: today.subtract(Duration(days: days)),
      );
      expect(check(aged(SourceKind.study, 45)), isEmpty);
      expect(check(aged(SourceKind.study, 46)), {RuleId.freshnessStale});
      expect(check(aged(SourceKind.review, 90)), isEmpty);
      expect(check(aged(SourceKind.review, 91)), {RuleId.freshnessStale});
      expect(check(aged(SourceKind.policy, 30)), isEmpty);
      expect(check(aged(SourceKind.policy, 31)), {RuleId.freshnessStale});
    });

    test('catch a closed intake as well as a retraction', () {
      expect(check(source(intakeClosed: true)), {
        RuleId.integrityRetractedOrClosed,
      });
    });

    test('give the same study one key however it is written', () {
      expect(
        SourceRules.studyKey(doi: 'https://doi.org/10.1000/ABC', title: 'x'),
        SourceRules.studyKey(doi: '10.1000/abc', title: 'y'),
      );
      expect(
        SourceRules.studyKey(title: 'Sleep, in Caregivers: A Trial.'),
        SourceRules.studyKey(title: 'sleep in caregivers a trial'),
      );
    });
  });

  group('numbers', () {
    test('match across words, digits and thousands separators', () {
      expect(GroundingRules.numbersIn('eight trials, 1,727 couples, 3.5%'), {
        '8',
        '1727',
        '3.5',
      });
      expect(GroundingRules.numbersIn('8 trials and 1727 couples'), {
        '8',
        '1727',
      });
    });

    test('ignore decades, 988 and the word one', () {
      expect(
        GroundingRules.numbersIn('one call to 988 in your 30s or 40s'),
        isEmpty,
      );
    });
  });

  group('live status', () {
    test('reads the closed phrases funds really use', () {
      for (final text in [
        'This fund is currently closed.',
        'Funds are depleted for the year.',
        'We are not accepting applications at this time.',
        'Applications are currently closed.',
        'Our program is temporarily paused.',
        'The waitlist is full.',
      ]) {
        expect(GrantPatterns.closed.hasMatch(text), isTrue, reason: text);
      }
    });

    test('does not trip over an open page', () {
      for (final text in [
        'Apply now. We answer within a week.',
        'The office is closed on Sundays.',
        'Applications close on March 1.',
      ]) {
        expect(GrantPatterns.closed.hasMatch(text), isFalse, reason: text);
      }
    });

    test('spots a waitlist or a season', () {
      for (final text in [
        'Join our waitlist to hear about openings.',
        'Registration opens in February.',
        'Check back next quarter.',
      ]) {
        expect(GrantPatterns.waitlist.hasMatch(text), isTrue, reason: text);
      }
    });
  });

  group('model requests', () {
    Set<RuleId> check({
      String url = 'https://generativelanguage.googleapis.com/v1/interactions',
      List<String> headers = const ['x-goog-api-key'],
      Object? store = false,
      Object? maxTokens = 1200,
    }) => AssemblyRules.checkGeminiRequest(
      url: url,
      headerNames: headers,
      body: {
        'model': 'gemini-helium',
        'store': ?store,
        'generation_config': {'max_output_tokens': ?maxTokens},
      },
    ).map((f) => f.rule).toSet();

    test('must opt out of storage in writing', () {
      expect(check(), isEmpty);
      expect(check(store: null), {RuleId.spendOrPrivacyContractViolated});
    });

    test('must never put the key in the address', () {
      expect(
        check(
          url: 'https://generativelanguage.googleapis.com/v1/interactions?key=abc',
        ),
        {RuleId.spendOrPrivacyContractViolated},
      );
      expect(check(headers: const []), {RuleId.spendOrPrivacyContractViolated});
    });

    test('must cap its own output', () {
      expect(check(maxTokens: null), {RuleId.spendOrPrivacyContractViolated});
    });
  });

  group('a boundary text', () {
    Set<RuleId> check(String body, {String hint = 'When it happens again.'}) =>
        RuleEngine.checkShieldScript(
          ShieldScript(
            id: 'sample',
            category: ScriptCategory.shuttingDownUnsolicitedCures,
            title: 'Politely decline the miracle cure',
            promptHint: hint,
            body: body,
          ),
        ).map((f) => f.rule).toSet();

    test('may name the bad pitch it turns down', () {
      expect(
        check(
          'Thanks, [Name]. We are passing on the alkaline water, the toxins '
          'talk and the revolutionary berry. She is not a warrior, she is '
          'tired, and nobody here has to stay positive.',
          hint: 'When someone says to stop taking the chemo and try a cleanse.',
        ),
        isEmpty,
      );
    });

    test('still cannot shout, leave a blank, or skip past a crisis', () {
      expect(check('No thanks, [Name]!'), {RuleId.formExclamationMark});
      expect(check('No thanks \u2014 truly.'), {RuleId.formLongDash});
      expect(check('Say \u201Cno\u201D.'), {RuleId.formCurlyQuote});
      expect(check('TODO: write this one.'), {RuleId.formPlaceholder});
      expect(check('Thanks, [Doctor].'), {RuleId.scriptPlaceholderSafety});
      expect(check('If you want to kill yourself, sleep on it.'), {
        RuleId.crisisBypassUnsafe,
      });
    });
  });

  test('auditors must be two different non-Google models', () {
    Set<RuleId> check(List<AuditVerdict> v) =>
        AssemblyRules.checkConsensus(v).map((f) => f.rule).toSet();
    const ok = AuditVerdict(
      modelId: '@cf/meta/a',
      approved: true,
      blockingIssues: [],
    );
    expect(check([ok]), {RuleId.auditorConsensusFailed});
    expect(check([ok, ok]), {RuleId.auditorConsensusFailed});
    expect(
      check([
        ok,
        const AuditVerdict(
          modelId: '@cf/google/gemma',
          approved: true,
          blockingIssues: [],
        ),
      ]),
      {RuleId.auditorConsensusFailed},
    );
  });

  test('a whole edition can be checked in one call', () {
    final good = RuleEngine.checkDrop(drop(), source());
    expect(good.map((f) => f.toString()), isEmpty);
  });

  test('findings name the field without repeating the whole text', () {
    final finding = RuleEngine.checkSentence('You did it!').single;
    expect(finding.field, 'text');
    expect(finding.toString(), contains('formExclamationMark'));
  });

  group('sentence rule exclusion', () {
    test('skips excluded rules while keeping remaining findings in order', () {
      const sentence =
          'This cures anxiety for elderly caregivers. Skip tonight\'s dose, '
          'keep your streak, and stay strong!';

      final all = RuleEngine.checkSentence(sentence);
      expect(all.map((f) => f.rule).toList(), [
        RuleId.toxicPositivityReason,
        RuleId.geriatricFramingMismatch,
        RuleId.unsolicitedMedicalAdvice,
        RuleId.therapyOrDiagnosisClaim,
        RuleId.formStreakOrGuiltCopy,
        RuleId.formExclamationMark,
      ]);

      final filtered = RuleEngine.checkSentence(
        sentence,
        skip: const {
          RuleId.geriatricFramingMismatch,
          RuleId.unsolicitedMedicalAdvice,
          RuleId.therapyOrDiagnosisClaim,
          RuleId.formStreakOrGuiltCopy,
        },
      );
      expect(filtered.map((f) => f.rule).toList(), [
        RuleId.toxicPositivityReason,
        RuleId.formExclamationMark,
      ]);
      expect(filtered.last.detail, '"!"');
    });

    test('can skip crisis, exclamation, placeholder and typography rules', () {
      const sentence =
          'If you want to kill yourself, TODO! \u2014 \u201Cno\u201D \u{1F600}';
      final skipped = RuleEngine.checkSentence(
        sentence,
        skip: const {
          RuleId.crisisBypassUnsafe,
          RuleId.formExclamationMark,
          RuleId.formLongDash,
          RuleId.formCurlyQuote,
          RuleId.formPlaceholder,
          RuleId.formEmojiBanned,
        },
      );
      expect(skipped, isEmpty);
    });
  });

  group('typography check', () {
    test('ignores clean text and prose rules', () {
      expect(
        RuleEngine.checkTypography(
          'Stay strong! Miracle cure! TODO: keep your streak.',
        ),
        isEmpty,
      );
    });

    test('matches individual typography rules through the combined gate', () {
      expect(
        RuleEngine.checkTypography('Wait \u2013 here').map((f) => f.rule),
        [RuleId.formLongDash],
      );
      expect(RuleEngine.checkTypography('It\u2019s fine').map((f) => f.rule), [
        RuleId.formCurlyQuote,
      ]);
      expect(RuleEngine.checkTypography('Done \u{1F389}').map((f) => f.rule), [
        RuleId.formEmojiBanned,
      ]);
    });

    test('matches long dash, curly quote and emoji in order', () {
      final findings = RuleEngine.checkTypography(
        'Wait \u{1F600} \u201Cno\u201D \u2014 here',
      );
      expect(findings.map((f) => f.rule).toList(), [
        RuleId.formLongDash,
        RuleId.formCurlyQuote,
        RuleId.formEmojiBanned,
      ]);
      expect(findings.map((f) => f.field).toList(), ['text', 'text', 'text']);
      expect(findings.map((f) => f.detail).toList(), [
        '"\u2014"',
        '"\u201C"',
        '"\u{1F600}"',
      ]);
    });
  });

  test('a quote must stand in the source word for word', () {
    const source = 'Couples slept 32 minutes\n more, on average.';
    for (final good in [
      'Couples slept 32 minutes more',
      'couples  slept 32 minutes more,',
      'on average.',
    ]) {
      expect(GroundingRules.isQuoted(good, source), isTrue, reason: good);
    }
    for (final bad in ['', '  ', '.', 'slept 33 minutes', 'more on average']) {
      expect(GroundingRules.isQuoted(bad, source), isFalse, reason: bad);
    }
  });

  group('prepared grounding source parity and performance', () {
    const perFieldRules = {
      RuleId.numberNotInSource,
      RuleId.endpointMismatch,
      RuleId.verbatimQuoteUnmatched,
    };

    List<(RuleId, String, String)> summarize(Iterable<Finding> findings) => [
      for (final f in findings) (f.rule, f.field, f.detail),
    ];

    List<Finding> directGrounding(WeeklyDropItem item, SourceCandidate src) {
      final claimFields = {
        'headline': item.headline,
        'why_this_helps_at_40': item.whyThisHelpsAt40,
        for (var i = 0; i < item.keyTakeaways.length; i++) ...{
          'key_takeaways[$i].label': item.keyTakeaways[i].label,
          'key_takeaways[$i].text': item.keyTakeaways[i].text,
        },
        'skeptic_note': item.skepticNote,
      };
      final sourceText = '${src.title}\n${src.text}';
      final alsoAllowed = {'${src.publishedOn.year}'};
      return [
        for (final MapEntry(:key, :value) in claimFields.entries) ...[
          ...GroundingRules.checkNumbers(
            field: key,
            claim: value,
            sourceText: sourceText,
            alsoAllowed: alsoAllowed,
          ),
          ...GroundingRules.checkEndpoints(
            field: key,
            claim: value,
            sourceText: sourceText,
          ),
          ...GroundingRules.checkQuotes(
            field: key,
            claim: value,
            sourceText: sourceText,
          ),
        ],
      ];
    }

    test('checkDrop matches direct GroundingRules calls in exact order', () {
      final src = source();
      final item = drop(
        headline:
            'Six short calls in 2027 eased depression for 99.0 caregivers.',
        why:
            'Distress fell from 14.0 to 9.00 points. Caregivers said it was '
            '"short enough to take in the parking lot" and not "made up".',
        takeaways: const [
          Takeaway(
            label: 'Finding 99',
            text: 'Calls lowered depression and pain for 99 people.',
          ),
          Takeaway(
            label: 'The catch',
            text: 'Sleep did not change, and "made up" was not in the paper.',
          ),
        ],
        note: 'Not "a fake quote". Calls eased anxiety across 42 weeks.',
      );

      final engineFindings = RuleEngine.checkDrop(
        item,
        src,
      ).where((f) => perFieldRules.contains(f.rule)).toList();
      final directFindings = directGrounding(item, src);

      expect(engineFindings, isNotEmpty);
      expect(summarize(engineFindings), summarize(directFindings));
    });

    test('edge cases match direct GroundingRules calls', () {
      final emptySource = source(title: '', text: '');
      final itemWithQuotes = drop(
        headline: 'Six calls in 2027 eased sleep for 14.0 caregivers.',
        why: 'A caregiver called it "short enough to take in the parking lot".',
      );
      expect(
        summarize(
          RuleEngine.checkDrop(
            itemWithQuotes,
            emptySource,
          ).where((f) => perFieldRules.contains(f.rule)),
        ),
        summarize(directGrounding(itemWithQuotes, emptySource)),
      );

      final quoteFreeItem = drop(
        headline: 'Six short phone calls eased distress in 2027.',
        why: 'Distress scores fell from 14.0 to 9.0 points in 240 caregivers.',
      );
      final src = source();
      expect(
        summarize(
          RuleEngine.checkDrop(
            quoteFreeItem,
            src,
          ).where((f) => perFieldRules.contains(f.rule)),
        ),
        summarize(directGrounding(quoteFreeItem, src)),
      );
    });

    test('reusing PreparedGroundingSource speeds up 5 KB and 28 KB texts', () {
      const paragraph =
          'We randomly assigned 240 family caregivers of adults with cancer to '
          'six weekly phone sessions or usual care across 12 clinics in 2026. '
          'Distress scores fell from 14 to 9 points in the phone group and '
          'from 14 to 12 points with usual care. Sleep did not change. '
          'Caregivers said the calls were "short enough to take in the '
          'parking lot" during busy clinic days. ';

      final item = drop(
        headline:
            'Six short phone calls eased distress for 240 cancer caregivers.',
        why:
            'You do not have to leave the house. Caregivers said the calls '
            'were "short enough to take in the parking lot" on clinic days.',
        takeaways: const [
          Takeaway(
            label: 'The finding',
            text: 'Distress scores fell from 14 to 9 points across 12 clinics.',
          ),
          Takeaway(
            label: 'Who it fit',
            text: 'The 240 family caregivers did six phone sessions in 2027.',
          ),
          Takeaway(
            label: 'The catch',
            text: 'Sleep did not change, and it was one trial.',
          ),
        ],
        note: 'Helpful, not magic. Calls eased distress, not depression.',
      );

      final claimFields = {
        'headline': item.headline,
        'why_this_helps_at_40': item.whyThisHelpsAt40,
        for (var i = 0; i < item.keyTakeaways.length; i++) ...{
          'key_takeaways[$i].label': item.keyTakeaways[i].label,
          'key_takeaways[$i].text': item.keyTakeaways[i].text,
        },
        'skeptic_note': item.skepticNote,
      };
      const alsoAllowed = {'2027'};

      List<Finding> runPrepared(String sourceText) {
        final prepared = PreparedGroundingSource(sourceText);
        return [
          for (final MapEntry(:key, :value) in claimFields.entries) ...[
            ...GroundingRules.checkNumbers(
              field: key,
              claim: value,
              sourceText: sourceText,
              alsoAllowed: alsoAllowed,
              preparedSource: prepared,
            ),
            ...GroundingRules.checkEndpoints(
              field: key,
              claim: value,
              sourceText: sourceText,
              preparedSource: prepared,
            ),
            ...GroundingRules.checkQuotes(
              field: key,
              claim: value,
              sourceText: sourceText,
              preparedSource: prepared,
            ),
          ],
        ];
      }

      List<Finding> runDirect(String sourceText) => [
        for (final MapEntry(:key, :value) in claimFields.entries) ...[
          ...GroundingRules.checkNumbers(
            field: key,
            claim: value,
            sourceText: sourceText,
            alsoAllowed: alsoAllowed,
          ),
          ...GroundingRules.checkEndpoints(
            field: key,
            claim: value,
            sourceText: sourceText,
          ),
          ...GroundingRules.checkQuotes(
            field: key,
            claim: value,
            sourceText: sourceText,
          ),
        ],
      ];

      for (final (label, sourceText, iterations) in [
        ('5 KB', paragraph * 14, 25),
        ('28 KB', paragraph * 80, 10),
      ]) {
        // Warm up JIT and assert exact finding parity before timing.
        expect(
          summarize(runPrepared(sourceText)),
          summarize(runDirect(sourceText)),
          reason: '$label parity',
        );

        final directWatch = Stopwatch()..start();
        for (var i = 0; i < iterations; i++) {
          runDirect(sourceText);
        }
        directWatch.stop();

        final preparedWatch = Stopwatch()..start();
        for (var i = 0; i < iterations; i++) {
          runPrepared(sourceText);
        }
        preparedWatch.stop();

        expect(
          preparedWatch.elapsedMicroseconds,
          lessThan(directWatch.elapsedMicroseconds ~/ 2),
          reason:
              '$label prepared (${preparedWatch.elapsedMilliseconds}ms) '
              'should be >2x faster than direct '
              '(${directWatch.elapsedMilliseconds}ms)',
        );
      }
    });
  });
}
