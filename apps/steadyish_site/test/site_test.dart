import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_site/steadyish_site.dart';
import 'package:test/test.dart';

const pages = {
  '/': 'index.html',
  '/field-guide': 'field-guide.html',
  '/methodology': 'methodology.html',
  '/about': 'about.html',
  '/corrections': 'corrections.html',
  '/accessibility': 'accessibility.html',
  '/privacy': 'privacy.html',
  '/support': 'support.html',
  '/404.html': '404.html',
};

/// One made-up card of weekly news.
final news = WeeklyDropItem.fromReader(
  JsonReader({
    'id': 'drop-0123456789ab',
    'kind': 'caregiver_study',
    'badge': 'STUDY',
    'headline': 'A phone call helped, a little',
    'why_this_helps_at_40': 'You can ask for one.',
    'key_takeaways': [
      {'label': 'What they did', 'text': 'Six calls over twelve weeks.'},
      {'label': 'The catch', 'text': 'One hospital, 80 couples.'},
    ],
    'skeptic_note': 'Small study.',
    'primary_source': {
      'title': 'Telephone support for partners',
      'publisher': 'A journal',
      'url': 'https://doi.org/10.1000/xyz',
      'published_on': '2027-01-05',
    },
    'audit': {
      'rules_passed': 56,
      'drafter_model': 'gemini-helium',
      'auditor_models': ['one', 'two'],
    },
  }, 'card'),
);

void main() {
  late SiteInputs inputs;
  late Map<String, Uint8List> files;
  late Map<String, Document> documents;
  late Document guideWithNews;

  String text(String path) => utf8.decode(files[path]!);

  setUpAll(() async {
    inputs = SiteInputs.read(findRepositoryRoot());
    files = await buildSite(inputs);
    documents = {
      for (final MapEntry(key: route, value: path) in pages.entries)
        route: parse(text(path)),
    };
    final withNews = await buildSite(
      inputs.withEdition(
        inputs.seed.toEdition(
          publishedAt: DateTime.utc(2027, 1, 19),
          weeklyDrop: [news],
        ),
      ),
    );
    guideWithNews = parse(utf8.decode(withNews['field-guide.html']!));
  });

  /// Runs [body] once for every page, naming the page in a failure.
  void onEveryPage(String name, void Function(String, Document) body) {
    test(name, () => documents.forEach(body));
  }

  group('files', () {
    test('nine pages and what they need, nothing else', () {
      final css = files.keys.singleWhere((p) => p.endsWith('.css'));
      expect(css, matches(RegExp(r'^assets/site\.[0-9a-f]{12}\.css$')));
      expect(
        files.keys,
        unorderedEquals([
          ...pages.values,
          css,
          'fonts/Besley-Display.woff2',
          'fonts/AtkinsonHyperlegibleNext.woff2',
          'fonts/AtkinsonHyperlegibleMono.woff2',
          'icon.svg',
          'apple-touch-icon.png',
          'social-card.png',
          'sitemap.xml',
          'robots.txt',
          '.well-known/security.txt',
        ]),
      );
    });

    test('the same input always gives the same bytes', () async {
      final again = await buildSite(inputs);
      expect(again.keys, files.keys);
      for (final MapEntry(:key, :value) in again.entries) {
        expect(value, files[key], reason: key);
      }
    });

    test('pages stay light', () {
      for (final path in pages.values) {
        expect(files[path]!.length, lessThan(140 * 1024), reason: path);
      }
      final css = files.entries.singleWhere((e) => e.key.endsWith('.css'));
      expect(css.value.length, lessThan(60 * 1024));
    });

    test('the sitemap lists every page but the error page', () {
      final sitemap = text('sitemap.xml');
      for (final route in pages.keys) {
        final loc = '<loc>https://readsteadyish.com$route</loc>';
        expect(sitemap.contains(loc), route != '/404.html', reason: route);
      }
      expect(
        text('robots.txt'),
        contains('Sitemap: https://readsteadyish.com/sitemap.xml'),
      );
    });

    test('security.txt says who to write to and until when', () {
      final security = text('.well-known/security.txt');
      expect(security, contains('Contact: mailto:security@readsteadyish.com'));
      expect(security, contains('Expires: 2027-12-01T00:00:00Z'));
      expect(
        security,
        contains(
          'Canonical: https://readsteadyish.com/.well-known/security.txt',
        ),
      );
    });

    test('the social card is an opaque 1200 by 630 PNG', () {
      final png = ByteData.sublistView(files['social-card.png']!);
      expect(png.getUint32(16), 1200);
      expect(png.getUint32(20), 630);
      expect(png.getUint8(25), 2, reason: 'RGB, no transparency');
    });
  });

  group('every page', () {
    onEveryPage('has no script, inline style or event handler', (route, page) {
      expect(page.querySelectorAll('script, style, iframe, form'), isEmpty);
      for (final element in page.querySelectorAll('*')) {
        for (final name in element.attributes.keys) {
          final label = '$route <${element.localName} $name>';
          expect('$name', isNot('style'), reason: label);
          expect('$name', isNot(startsWith('on')), reason: label);
        }
      }
      expect(page.outerHtml.toLowerCase(), isNot(contains('javascript:')));
    });

    onEveryPage('has one h1 and no skipped heading', (route, page) {
      final levels = [
        for (final h in page.querySelectorAll('h1, h2, h3, h4, h5, h6'))
          int.parse(h.localName!.substring(1)),
      ];
      expect(levels.where((l) => l == 1), hasLength(1), reason: route);
      expect(levels.first, 1, reason: route);
      for (var i = 1; i < levels.length; i++) {
        expect(
          levels[i] - levels[i - 1],
          lessThanOrEqualTo(1),
          reason: '$route $levels',
        );
      }
    });

    onEveryPage('has language, landmarks, a skip link and metadata', (
      route,
      page,
    ) {
      expect(page.documentElement!.attributes['lang'], 'en');
      expect(page.querySelectorAll('main#main'), hasLength(1), reason: route);
      expect(page.querySelectorAll('body > header'), hasLength(1));
      expect(page.querySelectorAll('body > footer'), hasLength(1));
      expect(
        page.querySelector('body > a')!.attributes['href'],
        '#main',
        reason: route,
      );
      final description = page.querySelector('meta[name=description]');
      expect(
        description!.attributes['content']!.length,
        inInclusiveRange(50, 160),
        reason: route,
      );
      expect(
        page.querySelector('title')!.text.length,
        inInclusiveRange(10, 65),
        reason: route,
      );
      expect(
        page.querySelector('meta[property="og:image"]')!.attributes['content'],
        'https://readsteadyish.com/social-card.png',
      );
      expect(page.querySelector('[itemscope][itemtype]'), isNotNull);
    });

    test('titles and descriptions are not repeated', () {
      final titles = {
        for (final d in documents.values) d.querySelector('title')!.text,
      };
      final descriptions = {
        for (final d in documents.values)
          d.querySelector('meta[name=description]')!.attributes['content'],
      };
      expect(titles, hasLength(pages.length));
      expect(descriptions, hasLength(pages.length));
    });

    onEveryPage('only the error page asks to stay out of search', (
      route,
      page,
    ) {
      final robots = page.querySelector('meta[name=robots]');
      final canonical = page.querySelector('link[rel=canonical]');
      if (route == '/404.html') {
        expect(robots!.attributes['content'], 'noindex');
        expect(canonical, isNull);
      } else {
        expect(robots, isNull, reason: route);
        expect(
          canonical!.attributes['href'],
          'https://readsteadyish.com$route',
        );
      }
    });

    onEveryPage('links go somewhere real', (route, page) {
      final routes = {
        for (final MapEntry(:key, :value) in pages.entries) key: value,
        for (final path in files.keys) '/$path': path,
      };
      for (final element in page.querySelectorAll('[href], [src]')) {
        final target = element.attributes['href'] ?? element.attributes['src']!;
        final where = '$route -> $target';
        final uri = Uri.parse(target);
        if (uri.hasScheme) {
          expect(
            ['https', 'mailto', 'tel', 'sms'],
            contains(uri.scheme),
            reason: where,
          );
          final loads =
              element.attributes.containsKey('src') ||
              (element.localName == 'link' &&
                  element.attributes['rel'] != 'canonical');
          expect(loads, isFalse, reason: '$where loads from another site');
          continue;
        }
        final path = uri.path.isEmpty ? route : uri.path;
        expect(routes, contains(path), reason: where);
        if (uri.hasFragment) {
          final there = parse(text(routes[path]!));
          expect(there.getElementById(uri.fragment), isNotNull, reason: where);
        }
      }
    });

    onEveryPage('links say where they go', (route, page) {
      for (final a in page.querySelectorAll('a')) {
        final name = (a.attributes['aria-label'] ?? a.text).trim();
        expect(name.length, greaterThan(1), reason: '$route ${a.outerHtml}');
        expect(
          ['here', 'click here', 'read more', 'link', 'more'],
          isNot(contains(name.toLowerCase())),
          reason: route,
        );
      }
    });

    onEveryPage('ids are unique and every control has a label', (route, page) {
      final ids = [for (final e in page.querySelectorAll('[id]')) e.id];
      expect(ids.toSet(), hasLength(ids.length), reason: route);
      for (final input in page.querySelectorAll('input')) {
        expect(
          page.querySelector('label[for="${input.id}"]'),
          isNotNull,
          reason: '$route ${input.outerHtml}',
        );
      }
      for (final group in page.querySelectorAll('fieldset')) {
        expect(group.querySelector('legend'), isNotNull, reason: route);
      }
      for (final e in page.querySelectorAll('[aria-labelledby]')) {
        expect(ids, contains(e.attributes['aria-labelledby']), reason: route);
      }
      for (final picture in page.querySelectorAll('svg, img')) {
        expect(
          picture.attributes['aria-hidden'] == 'true' ||
              picture.attributes.containsKey('alt') ||
              picture.attributes.containsKey('aria-label'),
          isTrue,
          reason: route,
        );
      }
    });

    onEveryPage('offers a person and says what this is not', (route, page) {
      final footer = page.querySelector('body > footer')!;
      expect(footer.text, contains('988'), reason: route);
      expect(footer.text, contains(AppCopy.disclaimer), reason: route);
      expect(footer.querySelector('a[href="/support#crisis"]'), isNotNull);
    });

    onEveryPage('the copy obeys its own rules', (route, page) {
      final copy = page.clone(true);
      // Boundary texts and the rule list have to be able to name the nonsense.
      for (final quoted in copy.querySelectorAll('[data-quoted], head')) {
        quoted.remove();
      }
      const blocks = 'p, li, dt, dd, h1, h2, h3, h4, summary, label, td, th';
      for (final block in copy.querySelectorAll(blocks)) {
        if (block.querySelector(blocks) != null) continue;
        final words = block.text.replaceAll(RegExp(r'[ \n]+'), ' ').trim();
        expect(
          RuleEngine.checkSentence(words).map((f) => f.rule.name),
          isEmpty,
          reason: '$route: $words',
        );
      }
    });
  });

  group('content', () {
    test('the field guide shows all 24 programs, catch included', () {
      final guide = documents['/field-guide']!;
      expect(guide.querySelectorAll('article'), hasLength(24));
      for (final lifeline in inputs.edition.lifelines) {
        final card = guide.getElementById(lifeline.id)!;
        for (final words in [
          lifeline.name,
          lifeline.tagline,
          lifeline.whatItActuallyIs,
          lifeline.whoReallyQualifies,
          lifeline.theCatch,
          lifeline.statusNote,
          lifeline.liveStatus.label,
          '${lifeline.applyMinutes} min',
        ]) {
          expect(card.text, contains(words), reason: lifeline.id);
        }
        expect(card.querySelector('a[href="${lifeline.url}"]'), isNotNull);
      }
    });

    test('the guide explains every status with an icon and words', () {
      final guide = documents['/field-guide']!;
      final legend = guide.getElementById('statuses')!;
      for (final status in LiveStatus.values) {
        expect(legend.text, contains(status.label));
      }
      for (final pill in guide.querySelectorAll('.status')) {
        expect(pill.querySelector('svg'), isNotNull);
        expect(pill.text.trim(), isNotEmpty);
      }
    });

    test('a live edition changes the statuses, and must be signed', () async {
      final signer = await Ed25519Signer.fromSeed(
        List.generate(32, (i) => i + 1),
      );
      final keyring = EditionKeyring(
        activeKeyId: 'test-1',
        nextKeyId: 'test-1',
        keys: {'test-1': signer.publicKey},
      );
      final now = DateTime.utc(2027, 1, 20);
      final seed = inputs.edition.lifelines;
      final live = inputs.seed.toEdition(
        publishedAt: now,
        lifelines: [
          seed.first.withStatus(
            status: LiveStatus.open,
            note: 'Taking applications today.',
            checkedAt: now,
          ),
          ...seed.skip(1),
        ],
      );
      final bytes = utf8.encode(
        jsonEncode(
          (await SignedEditionEnvelope.sign(
            live,
            keyId: 'test-1',
            signer: signer,
          )).toJson(),
        ),
      );
      final updated = await inputs.withLiveEdition(
        bytes,
        keyring: keyring,
        now: now,
      );
      final guide = parse(
        utf8.decode((await buildSite(updated))['field-guide.html']!),
      );
      final card = guide.getElementById(seed.first.id)!;
      expect(card.text, contains('Open'));
      expect(card.text, contains('Taking applications today.'));
      expect(card.text, contains('January 20, 2027'));

      await expectLater(
        inputs.withLiveEdition(bytes, now: now),
        throwsA(isA<EditionVerificationException>()),
      );
    });

    test('news cards show up with their source and their limit', () {
      expect(documents['/field-guide']!.querySelector('.drop'), isNull);
      final drop = guideWithNews.querySelector('.drop')!;
      for (final words in [
        news.headline,
        'Six calls over twelve weeks.',
        'Small study.',
        'January 5, 2027',
        AppCopy.verificationFooter,
      ]) {
        expect(drop.text, contains(words));
      }
      expect(
        drop.querySelector('a[href="${news.primarySource.url}"]'),
        isNotNull,
      );
    });

    test('methodology prints every rule and the real models and caps', () {
      final page = documents['/methodology']!;
      final rules = page.getElementById('rules')!;
      expect(rules.querySelectorAll('li'), hasLength(56));
      for (final rule in RuleId.values) {
        expect(rules.text, contains(rule.summary), reason: rule.name);
      }
      final models = inputs.models;
      for (final id in [
        models.draft.modelId,
        models.voice.modelId,
        models.auditQuotes.primary.modelId,
        models.auditSkepticSafety.primary.modelId,
      ]) {
        expect(page.body!.text, contains(id));
      }
      expect(page.body!.text, contains(r'$10'));
      expect(page.body!.text, contains('55 days'));
      expect(page.body!.text, contains('has not run yet'));
    });

    test('about carries the dedication and the companion', () {
      final about = documents['/about']!.body!.text;
      expect(about, contains(AppCopy.dedicationHeader));
      expect(about, contains(AppCopy.dedicationBody));
      expect(about, contains('Chairside'));
      expect(
        documents['/about']!.querySelector(
          'a[href="https://readchairside.com"]',
        ),
        isNotNull,
      );
      // The dedication is a quiet note, so it stays off the front page.
      expect(documents['/']!.body!.text, isNot(contains('Amanda')));
    });

    test('support puts people first, with links a phone can use', () {
      final support = documents['/support']!;
      final crisis = support.getElementById('crisis')!;
      expect(crisis.text, contains(AppCopy.crisisPrimary));
      expect(crisis.text, contains(AppCopy.crisisSecondary));
      for (final href in ['tel:988', 'sms:988', 'tel:+18887939355']) {
        expect(crisis.querySelector('a[href="$href"]'), isNotNull);
      }
      expect(
        support.querySelectorAll('main h2').first.parent!.id,
        'crisis',
        reason: 'the first section',
      );
    });

    test('corrections are listed, newest first', () async {
      expect(documents['/corrections']!.body!.text, contains('Nothing yet'));
      final corrected = inputs.withCorrections([
        const Correction(
          on: '2027-02-01',
          title: 'A wrong age limit',
          detail: 'We said 40. The page says 45.',
        ),
        const Correction(
          on: '2027-03-01',
          title: 'A closed fund',
          detail: 'We called it open for two days after it closed.',
        ),
      ]);
      final page = parse(
        utf8.decode((await buildSite(corrected))['corrections.html']!),
      );
      final titles = page.querySelectorAll('article h2').map((h) => h.text);
      expect(titles, ['A closed fund', 'A wrong age limit']);
      expect(page.body!.text, contains('March 1, 2027'));
    });
  });

  test('the front page only offers the app once there is a store page', () {
    final note = documents['/']!.querySelector('.app-note')!;
    if (inputs.site.appStoreUrl case final url?) {
      expect(note.querySelector('a')!.attributes['href'], url);
    } else {
      expect(note.text, contains('not in the App Store yet'));
      expect(note.querySelector('a'), isNull);
    }
  });

  group('the device studio', () {
    late Element studio;
    setUp(() => studio = documents['/']!.querySelector('.studio')!);

    test('switches tabs and light with real radio buttons', () {
      final tabs = studio.querySelectorAll('input[name=tab]');
      expect(tabs.map((t) => t.id), [
        'tab-lifelines',
        'tab-resets',
        'tab-shield',
      ]);
      expect(studio.querySelectorAll('input[name=light]').map((t) => t.id), [
        'light-daylight',
        'light-evening',
      ]);
      for (final name in ['tab', 'light']) {
        expect(
          studio.querySelectorAll('input[name=$name][checked]'),
          hasLength(1),
        );
      }
    });

    test('shows real entries, scripts and prompts', () {
      final seed = inputs.edition;
      expect(
        studio.querySelectorAll('.panel-lifelines .entry').length,
        greaterThanOrEqualTo(3),
      );
      for (final script in studio.querySelectorAll('.script-text')) {
        expect(
          seed.shieldScripts.map((s) => s.body),
          contains(script.text.trim()),
        );
      }
      expect(studio.querySelectorAll('.script-text'), hasLength(4));
      for (final prompt in studio.querySelectorAll('.prompt-text')) {
        expect(
          seed.stillUsPrompts.map((p) => p.body),
          contains(prompt.text.trim()),
        );
      }
      expect(studio.querySelectorAll('.prompt-text'), hasLength(3));
    });

    test('the breath preview keeps time with the app', () {
      final reset = inputs.edition.resets.first;
      final css = text(files.keys.singleWhere((p) => p.endsWith('.css')));
      final p = reset.hapticPattern;
      expect(css, contains('--breath: ${p.cycleMs}ms'));
      expect(css, contains('--breaths: ${p.cycles}'));
      final steps = studio.querySelector('.panel-resets')!.text;
      expect(steps, contains('In for 2 seconds'));
      expect(steps, contains('out for 6'));
    });
  });

  group('the stylesheet', () {
    late String css;
    late String authored;
    setUp(() {
      css = text(files.keys.singleWhere((p) => p.endsWith('.css')));
      authored = inputs.css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
    });

    test('uses only colors from the design tokens', () {
      expect(
        RegExp(r'#[0-9a-fA-F]{3,8}\b|rgba?\(|hsla?\(').allMatches(authored),
        isEmpty,
      );
    });

    test('defines every variable it uses', () {
      final used = {
        for (final m in RegExp(r'var\((--[a-z0-9-]+)').allMatches(css)) m[1],
      };
      final defined = {
        for (final m in RegExp(r'(--[a-z0-9-]+)\s*:').allMatches(css)) m[1],
      };
      expect(used.difference(defined), isEmpty);
    });

    test('styles every class in the pages, and no other', () {
      final used = <String>{
        for (final page in [...documents.values, guideWithNews])
          for (final element in page.querySelectorAll('[class]'))
            ...element.classes,
      };
      final styled = {
        for (final m in RegExp(
          r'\.(-?[a-z][a-z0-9-]*)',
        ).allMatches(authored.replaceAll(RegExp(r'url\([^)]*\)'), '')))
          m[1]!,
      };
      expect(used.difference(styled), isEmpty, reason: 'classes without CSS');
      expect(styled.difference(used), isEmpty, reason: 'CSS without classes');
    });

    test('nothing moves for people who asked for less motion', () {
      final safe = RegExp(
        r'@media \(prefers-reduced-motion: no-preference\) \{',
      );
      var depth = 0;
      var inSafe = false;
      for (final line in const LineSplitter().convert(authored)) {
        if (depth == 0) inSafe = safe.hasMatch(line);
        if (!inSafe) {
          expect(
            line,
            isNot(matches(RegExp(r'^\s*(animation|transition)[a-z-]*:'))),
          );
        }
        depth += '{'.allMatches(line).length - '}'.allMatches(line).length;
      }
    });
  });
}
