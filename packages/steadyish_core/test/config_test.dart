import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

void main() {
  group('config/site.json', () {
    test('holds the agreed names and addresses', () {
      final site = SiteConfig.fromJson(readJson('config/site.json'));
      expect(site.appName, AppCopy.appName);
      expect(site.appStoreName, 'Steadyish: Caregiver Reset');
      expect(site.appStoreSubtitle, 'Lifelines & calm for skeptics');
      expect(
        site.editionFeedUrl,
        'https://readsteadyish.com/edition/v1/latest.json',
      );
      expect(site.iosBundleId, 'com.readsteadyish.app');
      expect(site.companionUrl, 'https://readchairside.com');
      expect(AppCopy.companionNod, contains('readchairside.com'));
      expect(
        site.cloudflare.d1DatabaseId,
        'fc261345-08e9-4b28-996d-ee11d4a0d070',
      );
    });

    test('the store link stays empty until there is a store page', () {
      final json = readJsonObject('config/site.json');
      expect(json, contains('app_store_url'));
      const url = 'https://apps.apple.com/us/app/id1';
      expect(
        SiteConfig.fromJson({...json, 'app_store_url': url}).appStoreUrl,
        url,
      );
      expect(
        SiteConfig.fromJson({...json, 'app_store_url': null}).appStoreUrl,
        isNull,
      );
    });

    test('refuses a feed on another origin and an over-long store name', () {
      for (final (key, value) in [
        ('edition_feed_url', 'https://example.org/edition/v1/latest.json'),
        ('audio_url_prefix', 'https://example.org/audio/v1/'),
        ('app_store_name', 'Steadyish: a name far past thirty letters'),
      ]) {
        final json = readJsonObject('config/site.json')..[key] = value;
        expect(
          () => SiteConfig.fromJson(json),
          throwsA(
            isA<WireFormatException>().having(
              (e) => e.path,
              'path',
              r'$.' + key,
            ),
          ),
        );
      }
    });
  });

  group('config/app_store_listing.json', () {
    final listing = readJsonObject('config/app_store_listing.json');

    test('sends a reviewer only to controls that exist', () {
      final notes = listing['review_notes']! as String;
      final named = [
        for (final match in RegExp('"([^"]+)"').allMatches(notes)) match[1],
      ];
      expect(named, contains(UiText.downloadAndPlay.text));
      expect(
        named,
        everyElement(isIn([for (final text in UiText.values) text.text])),
      );
    });

    test('describes the stone as it is', () {
      for (final MapEntry(:key, :value) in listing.entries) {
        expect(
          value,
          isNot(matches(RegExp(r'\b(?:ring|bubble|round stone)\b'))),
          reason: key,
        );
      }
    });
  });
}
