import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

void main() {
  group('color math', () {
    test('matches the WCAG reference ratios', () {
      final white = SrgbColor.parse('#FFFFFF');
      final black = SrgbColor.parse('#000000');
      final grey = SrgbColor.parse('#767676');
      expect(white.contrastWith(black), closeTo(21, 0.001));
      expect(white.contrastWith(grey), closeTo(4.54, 0.01));
      expect(grey.contrastWith(white), white.contrastWith(grey));
    });

    test('refuses anything but six hex digits', () {
      for (final bad in ['#FFF', 'FFFFFF', '#GGGGGG', '#FFFFFFFF', '']) {
        expect(() => SrgbColor.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test('flags hospital blue and keeps warm greys', () {
      expect(SrgbColor.parse('#DCE8F5').isHospitalBlue, isFalse);
      expect(SrgbColor.parse('#BFD4EE').isHospitalBlue, isTrue);
      expect(SrgbColor.parse('#1D1A22').isHospitalBlue, isFalse);
    });
  });

  group('app copy', () {
    test('keeps the dedication and the companion line word for word', () {
      expect(
        AppCopy.dedicationBody,
        'For Amanda, and for everyone sitting in the second chair trying to '
        'hold the whole house together.',
      );
      expect(
        AppCopy.companionNod,
        'Looking for plain-language cancer research updates instead? Visit '
        'our companion project, Chairside, at readchairside.com.',
      );
      expect(AppCopy.dedicationHeader, 'A quiet note');
    });

    test('keeps the crisis lines word for word', () {
      expect(
        AppCopy.crisisPrimary,
        'Call or text 988 (Suicide & Crisis Lifeline, free, 24/7, US)',
      );
      expect(
        AppCopy.crisisSecondary,
        'Cancer Support Helpline: 888-793-9355 (free navigation, US)',
      );
    });

    test('never lets a wrapped line start with the dot', () {
      for (final MapEntry(:key, :value) in AppCopy.all.entries) {
        expect(value, isNot(contains(' \u00B7')), reason: key);
      }
      expect(
        AppCopy.disclaimer,
        'Educational resources and everyday coping skills\u00A0\u00B7 '
        'Not medical advice or therapy',
      );
      expect(
        AppCopy.verificationFooter,
        'Source-checked by code and cross-family AI audit\u00A0\u00B7 '
        'Not medical advice or therapy',
      );
    });

    test('has the 23 frozen keys and passes its own tone rules', () {
      expect(AppCopy.all, hasLength(23));
      for (final MapEntry(:key, :value) in AppCopy.all.entries) {
        expect(
          RuleEngine.checkSentence(value).map((f) => f.toString()),
          isEmpty,
          reason: key,
        );
      }
    });
  });
}
