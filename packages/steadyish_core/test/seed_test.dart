import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

/// Papers that were opened on PubMed before they were cited.
const _checkedPapers = {
  'https://doi.org/10.1016/j.xcrm.2022.100895',
  'https://doi.org/10.1038/s41598-025-07280-3',
  'https://doi.org/10.1186/s12912-026-04584-1',
  'https://doi.org/10.1017/s1478951520001017',
  'https://doi.org/10.1177/15347354221098984',
  'https://doi.org/10.1016/j.ctcp.2022.101676',
  'https://doi.org/10.3389/fpsyg.2020.594015',
};

void main() {
  final publishedAt = DateTime.utc(2027, 1, 4, 11, 13);
  SeedContent load() => SeedContent.fromConfig(
    lifelines: readJson('config/lifelines_seed.json'),
    resets: readJson('config/resets_seed.json'),
    shield: readJson('config/shield_seed.json'),
  );
  final edition = load().toEdition(publishedAt: publishedAt);

  group('seed edition', () {
    test('fills all three tabs', () {
      expect(edition.lifelines, hasLength(24));
      expect(edition.resets, hasLength(12));
      expect(edition.shieldScripts.length, greaterThanOrEqualTo(12));
      expect(edition.stillUsPrompts.length, greaterThanOrEqualTo(12));
      expect(edition.weeklyDrop, isEmpty);
      expect(
        edition.lifelines.map((l) => l.category).toSet(),
        LifelineCategory.values.toSet(),
      );
      expect(
        edition.shieldScripts.map((s) => s.category).toSet(),
        ScriptCategory.values.toSet(),
      );
      expect(
        edition.resets.map((r) => r.evidenceMechanism).toSet(),
        EvidenceMechanism.values.toSet(),
      );
    });

    test('passes every editorial rule', () {
      expect(
        RuleEngine.checkEdition(edition).map((f) => f.toString()),
        isEmpty,
      );
    });

    test('survives a trip through the wire format', () {
      expect(Edition.fromJson(edition.toJson()).toJson(), edition.toJson());
    });

    test('carries the date and time it is given, and nothing live', () {
      expect(edition.publishedAt, publishedAt);
      expect(edition.editionDate, '2027-01-04');
      expect(edition.retiredIds, isEmpty);
      expect(edition.resets.map((r) => r.audio), everyElement(isNull));
    });

    test('has transcripts in short paragraphs, and loses no word of them', () {
      for (final reset in edition.resets) {
        expect(reset.paragraphs.join('\n\n'), reset.transcript);
        expect(
          reset.paragraphs.map((p) => p.length),
          everyElement(inInclusiveRange(1, 400)),
          reason: reset.id,
        );
      }
    });
  });

  group('lifelines', () {
    test('never claim to be open before the live check has run', () {
      for (final item in edition.lifelines) {
        expect(item.liveStatus, LiveStatus.verifyOnSite, reason: item.id);
        expect(item.statusNote, contains('Check the site'), reason: item.id);
      }
    });

    test('hide family programs, and only those, behind the toggle', () {
      for (final item in edition.lifelines) {
        expect(
          item.kidsOnly,
          item.category == LifelineCategory.kidsAtHome,
          reason: item.id,
        );
      }
    });

    test('live on 24 different sites', () {
      final hosts = edition.lifelines
          .map((l) => Uri.parse(l.url).host.replaceFirst('www.', ''))
          .toSet();
      expect(hosts, hasLength(24));
    });
  });

  group('resets', () {
    test('cite only papers someone opened and read', () {
      expect(edition.resets.map((r) => r.citationUrl).toSet(), _checkedPapers);
    });

    test('pace for as long as they promise', () {
      for (final item in edition.resets) {
        final gap = item.durationSeconds * 1000 - item.hapticPattern.totalMs;
        expect(gap, inInclusiveRange(-6000, 6000), reason: item.id);
      }
    });

    test('have scripts that fit their length at an unhurried speed', () {
      for (final item in edition.resets) {
        final perSecond =
            TextMetrics.wordCount(item.transcript) / item.durationSeconds;
        expect(perSecond, inInclusiveRange(1.3, 2.3), reason: item.id);
      }
    });

    test('say so when the study was not about cancer caregivers', () {
      for (final item in edition.resets) {
        if (item.citationUrl.contains('xcrm.2022.100895')) {
          expect(
            item.skepticNote,
            anyOf(
              contains('not cancer caregivers'),
              contains('not specifically'),
            ),
            reason: item.id,
          );
        }
        if (item.citationUrl.contains('ctcp.2022.101676')) {
          expect(item.skepticNote, contains('patient'), reason: item.id);
        }
      }
    });

    test('keep pause directions out of the words people read', () {
      for (final item in edition.resets) {
        expect(item.transcript, isNot(contains('<')), reason: item.id);
      }
    });
  });

  group('crisis card', () {
    test('has 988, 24/7 text support, and honest weekday helpline hours', () {
      expect(crisisHelplines.map((l) => l.phoneOrSms), [
        '988',
        '741741',
        '888-793-9355',
      ]);
      expect(crisisHelplines.first.availability, contains('24/7'));
      expect(crisisHelplines.first.chatUrl, 'https://988lifeline.org/chat/');
      expect(crisisHelplines.first.supportsSms, isTrue);
      expect(crisisHelplines.first.reassurance, isNotNull);
      expect(crisisHelplines[1].availability, contains('24/7'));
      expect(crisisHelplines[1].supportsSms, isTrue);
      expect(crisisHelplines[1].smsBody, 'HOME');
      expect(crisisHelplines.last.availability, contains('not overnight'));
      expect(crisisHelplines.last.supportsSms, isFalse);
      expect(
        edition.crisisHelplines.map((l) => l.toJson()),
        crisisHelplines.map((l) => l.toJson()),
      );
    });
  });
}
