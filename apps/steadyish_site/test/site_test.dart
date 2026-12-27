import 'dart:convert';
import 'dart:io' show gzip;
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

/// Two made-up mistakes, the older one first.
const mistakes = [
  Correction(
    on: '2027-02-01',
    title: 'A wrong age limit',
    detail: 'We said 40. The page says 45.',
  ),
  Correction(
    on: '2027-03-01',
    title: 'A closed fund',
    detail: 'We called it open for two days after it closed.',
  ),
];

void main() {
  late SiteInputs inputs;
  late Map<String, Uint8List> files;
  late Map<String, Document> documents;
  late Document guideWithNews;
  late Document correctionsWithMistakes;

  String text(String path) => utf8.decode(files[path]!);

  setUpAll(() async {
    inputs = SiteInputs.read(findRepositoryRoot());
    files = await buildSite(inputs);
    documents = {
      for (final MapEntry(key: route, value: path) in pages.entries)
        route: parse(text(path)),
    };
    final later = await buildSite(
      inputs
          .withEdition(
            inputs.seed.toEdition(
              publishedAt: DateTime.utc(2027, 1, 19),
              weeklyDrop: [news],
            ),
          )
          .withCorrections(mistakes),
    );
    guideWithNews = parse(utf8.decode(later['field-guide.html']!));
    correctionsWithMistakes = parse(utf8.decode(later['corrections.html']!));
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
          'fonts/Anybody.woff2',
          'fonts/RadioCanada.woff2',
          'fonts/MartianMono.woff2',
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

    test('pages travel light', () {
      int sent(String path) => gzip.encode(files[path]!).length;
      for (final path in pages.values) {
        expect(sent(path), lessThan(30 * 1024), reason: path);
      }
      final css = files.keys.singleWhere((path) => path.endsWith('.css'));
      expect(sent(css), lessThan(18 * 1024));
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

    test('the social card asks and answers what the front page does', () {
      final front = documents['/']!;
      final alt = front
          .querySelector('meta[property="og:image:alt"]')!
          .attributes['content']!;
      expect(alt, startsWith(front.querySelector('h1')!.text));
      final times = [
        for (final time in front.querySelectorAll('.ask-keys label .time'))
          time.querySelector('.number')!.text,
      ];
      expect(times, hasLength(3));
      expect(
        RegExp(r'\d+').allMatches(alt).map((m) => m[0]),
        times,
        reason: 'The numbers have changed. Draw the card again.',
      );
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

    onEveryPage('paints its title, and colors the browser to match the wall', (
      route,
      page,
    ) {
      final title = page.querySelector('h1.painted')!;
      expect(title.text, isNot(matches(RegExp(r'^ | $|  |\n'))), reason: route);
      final zone = switch (route) {
        '/' || '/field-guide' => PaintZone.lifelines,
        _ => PaintZone.house,
      };
      for (final (scheme, palette) in [
        ('light', PaletteId.daylight),
        ('dark', PaletteId.evening),
      ]) {
        final bar = page.querySelector(
          'meta[name=theme-color][media="(prefers-color-scheme: $scheme)"]',
        )!;
        expect(
          bar.attributes['content'],
          inputs.tokens.palettes[palette]!.zones[zone]!.field.fill.hex,
          reason: route,
        );
      }
    });

    onEveryPage('starts with one choice made in every group', (route, page) {
      final radios = page.querySelectorAll('input[type=radio]');
      for (final group in {for (final r in radios) r.attributes['name']}) {
        expect(
          radios.where(
            (radio) =>
                radio.attributes['name'] == group &&
                radio.attributes.containsKey('checked'),
          ),
          hasLength(1),
          reason: '$route $group',
        );
      }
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
        if (element.localName == 'source' &&
            element.attributes.containsKey('src') &&
            _sameOriginAudioPath.hasMatch(path)) {
          continue;
        }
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
        final legend = group.querySelector('legend');
        expect(legend, isNotNull, reason: route);
        expect(legend!.text.trim(), isNotEmpty, reason: route);
        expect(
          group.querySelectorAll('article, .case'),
          isEmpty,
          reason: '$route fieldset must not contain dossier or article panels',
        );
      }
      for (final e in page.querySelectorAll('[aria-labelledby]')) {
        expect(ids, contains(e.attributes['aria-labelledby']), reason: route);
      }
      for (final e in page.querySelectorAll('[aria-describedby]')) {
        expect(ids, contains(e.attributes['aria-describedby']), reason: route);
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
      final menu = page.querySelector('body > header details.help-menu')!;
      expect(menu.querySelector('summary.help')!.text, contains('988'));
      final panel = menu.querySelector('.help-panel')!;
      final footer = page.querySelector('body > footer')!;
      final footerKeys = footer.querySelector('.foot-help .keys')!;
      expect(footer.text, contains('988'), reason: route);
      expect(footer.text, contains(AppCopy.disclaimer), reason: route);
      for (final href in [
        'tel:988',
        'sms:988',
        'tel:+18887939355',
        '/support#crisis',
      ]) {
        expect(
          panel.querySelector('a[href="$href"]'),
          isNotNull,
          reason: '$route header $href',
        );
      }
      expect(
        footer.querySelector('a[href="/support#crisis"]'),
        isNotNull,
        reason: '$route footer /support#crisis',
      );
      for (final href in ['tel:988', 'sms:988', 'tel:+18887939355']) {
        expect(
          footerKeys.querySelector('a[href="$href"]'),
          isNotNull,
          reason: '$route footer $href',
        );
      }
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

    test('about points to the companion and ends on a quiet note', () {
      final about = documents['/about']!;
      expect(about.body!.text, contains('Chairside'));
      expect(
        about.querySelector('a[href="https://readchairside.com"]'),
        isNotNull,
      );
      final note = about.querySelector('main .quiet-note')!;
      expect(
        [for (final line in note.children) (line.localName, line.text.trim())],
        [('p', AppCopy.dedicationHeader), ('p', AppCopy.dedicationBody)],
      );
      expect(note.parent!.children.last, note);
      for (final MapEntry(key: route, value: page) in documents.entries) {
        if (route != '/about') {
          expect(page.body!.text, isNot(contains(AppCopy.dedicationBody)));
        }
      }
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

    test('corrections are listed, newest first', () {
      expect(documents['/corrections']!.body!.text, contains('Nothing yet'));
      final page = correctionsWithMistakes;
      final titles = page.querySelectorAll('article h2').map((h) => h.text);
      expect(titles, ['A closed fund', 'A wrong age limit']);
      expect(page.body!.text, contains('March 1, 2027'));
    });
  });

  group('the front page', () {
    late Element front;
    late String css;
    setUp(() {
      front = documents['/']!.querySelector('main')!;
      css = text(files.keys.singleWhere((p) => p.endsWith('.css')));
    });

    List<Element> choices(String name) =>
        front.querySelectorAll('input[type=radio][name=$name]');

    test('asks for a minute and answers with something real', () {
      final edition = inputs.edition;
      final times = choices('ask');
      expect(times.map((t) => t.id), [
        'ask-lifelines',
        'ask-resets',
        'ask-shield',
      ]);
      expect(times.map((t) => t.classes), [
        contains('paint-lifelines'),
        contains('paint-resets'),
        contains('paint-shield'),
      ]);
      final minutes = [for (final p in edition.lifelines) p.applyMinutes]
        ..sort();
      final program = edition.lifelines.firstWhere(
        (p) => p.applyMinutes == minutes.first,
      );
      final [first, second, third] = front.querySelectorAll('.answer');
      expect(first.text, contains(program.name));
      expect(first.text, contains(program.theCatch));
      expect(
        edition.resets.map((r) => r.title),
        contains(second.querySelector('h2')!.text),
      );
      expect(
        edition.shieldScripts.map((s) => s.body),
        contains(third.querySelector('.message')!.text),
      );
    });

    test('lists every program under its minutes, with the catch', () {
      final programs = inputs.edition.lifelines;
      expect(choices('program'), hasLength(programs.length));
      final floors = front.querySelectorAll('.floor');
      final minutes = [
        for (final floor in floors)
          int.parse(floor.querySelector('.number')!.text),
      ];
      expect(
        minutes,
        {for (final p in programs) p.applyMinutes}.toList()..sort(),
      );
      for (final (i, floor) in floors.indexed) {
        expect(
          floor.querySelectorAll('input + label').map((label) => label.text),
          [
            for (final p in programs)
              if (p.applyMinutes == minutes[i]) p.name,
          ],
        );
      }
      for (final program in programs) {
        final card = front.querySelector('#case-${program.id}')!;
        expect(
          css,
          contains('#program-${program.id}:checked) #case-${program.id}'),
        );
        for (final words in [
          program.name,
          program.tagline,
          program.theCatch,
          program.whoReallyQualifies,
          program.liveStatus.label,
        ]) {
          expect(card.text, contains(words), reason: program.id);
        }
        expect(
          card.querySelector('a[href="/field-guide#${program.id}"]'),
          isNotNull,
        );
        expect(card.querySelector('a[href="${program.url}"]'), isNotNull);
      }
    });

    test('draws the stone the apps draw', () {
      final outlines = front.querySelectorAll('.stone defs > path');
      expect(outlines, hasLength(StoneShape.steps));
      for (final (index, outline) in outlines.indexed) {
        final numbers = [
          for (final m in RegExp(
            r'-?\d+(\.\d+)?',
          ).allMatches(outline.attributes['d']!))
            double.parse(m[0]!) / 1000,
        ];
        final step = StoneShape.step(index, thumbSide: ThumbSide.right);
        final points = step.outline(numbers.length ~/ 2);
        expect(points.length, greaterThan(60));
        for (final (i, (x, y)) in points.indexed) {
          expect(numbers[2 * i], closeTo(x, 0.001), reason: '$index $i');
          expect(numbers[2 * i + 1], closeTo(y, 0.001), reason: '$index $i');
        }
      }
    });

    test('keeps the stone outlines compact with integer coordinates', () {
      final outlines = front.querySelectorAll('.stone defs > path');
      expect(outlines, hasLength(StoneShape.steps));
      var totalBytes = 0;
      for (final (index, outline) in outlines.indexed) {
        final d = outline.attributes['d']!;
        expect(
          d,
          matches(RegExp(r'^M-?\d+ -?\d+(?: -?\d+ -?\d+)*Z$')),
          reason: 'stone-$index',
        );
        totalBytes += utf8.encode(d).length;
      }
      expect(totalBytes, lessThan(4500));
    });

    test('moves the stone in the rhythm of the chosen moment', () {
      final resets = inputs.edition.resets;
      expect(choices('moment'), hasLength(resets.length));
      for (final reset in resets) {
        final pattern = reset.hapticPattern;
        final rhythm = [
          'breath',
          for (final (_, ms) in pattern.phases) ms,
        ].join('-');
        expect(
          front.querySelector('#moment-${reset.id}')!.classes,
          containsAll([rhythm, 'times-${pattern.cycles}']),
        );
        expect(front.querySelector('#moment-${reset.id}-run'), isNull);
        expect(css, contains('--breath:${pattern.cycleMs}ms'));
        expect(css, contains('--breaths:${pattern.cycles}'));

        // The keyframes say what the pacer in the apps says at the same time.
        final frames = _blockBody(css, '@keyframes $rhythm{');
        final full = {
          for (final m in RegExp(
            r'([\d.]+)%\s*\{[^}]*--full:\s*([\d.]+)',
          ).allMatches(frames))
            double.parse(m[1]!): double.parse(m[2]!),
        };
        final word = {
          for (final m in RegExp(
            r'([\d.]+)%\s*\{[^}]*--word:\s*(\d)',
          ).allMatches(frames))
            double.parse(m[1]!): int.parse(m[2]!),
        };
        for (var ms = 0; ms < pattern.cycleMs; ms += 250) {
          final frame = PacerFrame.at(pattern, ms);
          final percent = ms * 100 / pattern.cycleMs;
          expect(
            word.entries.lastWhere((e) => e.key <= percent + 0.001).value,
            frame.phase.index,
            reason: '$rhythm at $ms',
          );
          final from = full.entries.lastWhere((e) => e.key <= percent + 0.001);
          final to = full.entries.firstWhere(
            (e) => e.key > percent + 0.001,
            orElse: () => from,
          );
          final way = to.key == from.key
              ? 0.0
              : (percent - from.key) / (to.key - from.key);
          final eased = way * way * (3 - 2 * way);
          expect(
            from.value + (to.value - from.value) * eased,
            closeTo(frame.fullnessMilli / 1000, 0.004),
            reason: '$rhythm at $ms',
          );
        }
      }
      expect(css, contains('cubic-bezier(0.3333,0,0.6667,1)'));
    });

    test('the key under the stone has a word for each state', () {
      final breathe = front.querySelector('#breathe');
      expect(breathe, isNotNull);
      expect(breathe!.attributes['type'], 'checkbox');
      expect(breathe.classes, containsAll(['unseen', 'run']));
      expect(
        front.querySelector('.stage-hint')!.text,
        'Tap stone or press Start',
      );
      final stageKeys = front.querySelectorAll('label.stage-key');
      expect(stageKeys, hasLength(1));
      final stageKey = stageKeys.single;
      expect(stageKey.attributes['for'], 'breathe');
      expect(
        stageKey.querySelector('.when-off')!.text.trim(),
        UiText.startPacer.text,
      );
      expect(stageKey.querySelector('.when-on')!.text, 'Stop');
      expect(stageKey.querySelector('.when-done')!.text, 'Back to the start');
      final stoneHits = front.querySelectorAll('label.stone-hit');
      expect(stoneHits, hasLength(1));
      expect(stoneHits.single.attributes['for'], 'breathe');
      expect(stoneHits.single.attributes['aria-hidden'], 'true');
      expect(front.querySelectorAll('label[aria-label]'), isEmpty);
    });

    test('writes out what a moment says, and how to breathe', () {
      for (final reset in inputs.edition.resets) {
        final card = front.querySelector('#reset-${reset.id}')!;
        expect(
          css,
          contains('#moment-${reset.id}:checked) #reset-${reset.id}'),
        );
        for (final words in [
          reset.title,
          reset.subtitle,
          reset.skepticNote,
          ...reset.paragraphs,
        ]) {
          expect(card.text, contains(words), reason: reset.id);
        }
        expect(card.querySelector('a[href="${reset.citationUrl}"]'), isNotNull);
      }
      expect(
        front.querySelector('#reset-parked-car-before-clinic')!.text,
        contains(
          'In for 2 seconds, a little more for 1, out for 6, rest for 1.',
        ),
      );
      expect(
        front.querySelector('#reset-before-sleep')!.text,
        contains('In for 3.5 seconds, out for 7, rest for 1.5.'),
      );
      expect(front.querySelectorAll('.script audio'), isEmpty);
      expect(front.querySelectorAll('.script > figure'), isEmpty);
    });

    test(
      'renders an inline audio player when a reset carries a clip',
      () async {
        final digest = 'a' * 64;
        final resetsWithAudio = [
          for (final reset in inputs.edition.resets)
            reset.withAudio(
              AudioAsset(
                url: AudioAsset.urlFor(clipId: reset.id, sha256: digest),
                sha256: digest,
                durationSeconds: reset.durationSeconds,
                bytes: 320000,
                voiceId: 'steadyish-voice',
                codec: WireLimits.audioCodec,
              ),
            ),
        ];
        final liveFiles = await buildSite(
          inputs.withEdition(
            inputs.seed.toEdition(
              publishedAt: DateTime.utc(2027, 1, 20),
              resets: resetsWithAudio,
            ),
          ),
        );
        expect(
          gzip.encode(liveFiles['index.html']!).length,
          lessThan(30 * 1024),
        );
        final liveCss = liveFiles.keys.singleWhere((p) => p.endsWith('.css'));
        expect(gzip.encode(liveFiles[liveCss]!).length, lessThan(18 * 1024));

        final liveDoc = parse(utf8.decode(liveFiles['index.html']!));
        expect(
          liveDoc.querySelectorAll('script, style, iframe, form'),
          isEmpty,
        );
        for (final element in liveDoc.querySelectorAll('[src]')) {
          final target = element.attributes['src']!;
          final uri = Uri.parse(target);
          expect(uri.hasScheme, isFalse, reason: target);
          expect(
            liveFiles.containsKey(uri.path.substring(1)) ||
                (element.localName == 'source' &&
                    _sameOriginAudioPath.hasMatch(uri.path)),
            isTrue,
            reason: target,
          );
        }
        expect(
          RuleEngine.checkSentence('Listen to this reset')
              .map((f) => f.rule.name),
          isEmpty,
        );

        for (final reset in resetsWithAudio) {
          final card = liveDoc.getElementById('reset-${reset.id}')!;
          final children = card.children;
          final stampIndex = children.indexWhere(
            (e) => e.classes.contains('stamp'),
          );
          final figureIndex = children.indexWhere(
            (e) => e.localName == 'figure',
          );
          final detailsIndex = children.indexWhere(
            (e) => e.localName == 'details',
          );
          expect(figureIndex, greaterThan(stampIndex), reason: reset.id);
          expect(detailsIndex, greaterThan(figureIndex), reason: reset.id);

          final figure = children[figureIndex];
          final caption = figure.querySelector('figcaption')!;
          expect(caption.text, contains('Listen to this reset'));
          final expectedDuration =
              '${reset.durationSeconds ~/ 60}:'
              '${(reset.durationSeconds % 60).toString().padLeft(2, '0')}';
          expect(
            caption.querySelector('.stamp')!.text,
            expectedDuration,
            reason: reset.id,
          );

          final audio = figure.querySelector('audio')!;
          expect(audio.attributes, contains('controls'));
          expect(audio.attributes['preload'], 'none');
          expect(audio.attributes['aria-label'], 'Listen to ${reset.title}');

          final source = audio.querySelector('source')!;
          final src = source.attributes['src']!;
          expect(src, '/audio/v1/${reset.id}.${digest.substring(0, 12)}.m4a');
          expect(_sameOriginAudioPath.hasMatch(src), isTrue);
          expect(source.attributes['type'], 'audio/mp4');
        }
      },
    );

    test('shows all the texts by what they are for, blanks marked', () {
      final scripts = inputs.edition.shieldScripts;
      expect(choices('kind').map((kind) => kind.nextElementSibling!.text), [
        for (final kind in ScriptCategory.values) kind.label,
      ]);
      final messages = front.querySelectorAll('#shield .message');
      expect(messages.map((message) => message.text), [
        for (final kind in ScriptCategory.values)
          for (final script in scripts)
            if (script.category == kind) script.body,
      ]);
      for (final message in messages) {
        expect(message.querySelectorAll('.blank').map((blank) => blank.text), [
          for (final m in RegExp(r'\[\w+\]').allMatches(message.text)) m[0],
        ]);
      }
    });

    test('leads from each prompt to the next and back, all the way round', () {
      final prompts = inputs.edition.stillUsPrompts;
      final radioIds = [for (final prompt in prompts) 'prompt-${prompt.id}'];
      final cardIds = [
        for (final prompt in prompts) 'prompt-card-${prompt.id}',
      ];
      final radios = choices('prompt');
      expect(radios.map((radio) => radio.id), radioIds);
      expect(radios.first.attributes, contains('checked'));
      expect(radios.map((radio) => radio.nextElementSibling!.text), [
        for (var i = 1; i <= prompts.length; i++) '$i',
      ]);

      final cards = front.querySelectorAll('.prompts > article.prompt');
      expect(cards.map((card) => card.id), cardIds);
      for (final (i, prompt) in prompts.indexed) {
        expect(
          css,
          contains('#prompt-${prompt.id}:checked) #prompt-card-${prompt.id}'),
        );
        final card = cards[i];
        expect(card.querySelector('a'), isNull);
        expect(
          card.querySelector('.prompt-count')!.text,
          '${i + 1} of ${prompts.length}',
        );
        expect(card.querySelector('h4')!.text, prompt.title);
        expect(card.text, contains(prompt.body));
        final controls = card.querySelectorAll('.prompt-foot > label.key');
        expect(controls, hasLength(2));
        expect(controls[0].text, 'Previous');
        expect(
          controls[0].attributes['for'],
          radioIds[(i - 1 + prompts.length) % prompts.length],
        );
        expect(controls[1].text, UiText.anotherPrompt.text);
        expect(
          controls[1].attributes['for'],
          radioIds[(i + 1) % prompts.length],
        );
      }
    });

    test('switches between daylight and evening, and starts with yours', () {
      final lights = choices('light');
      expect(lights.map((light) => light.id), [
        'light-device',
        'light-daylight',
        'light-evening',
      ]);
      expect(lights.first.attributes, contains('checked'));
      for (final (id, scheme) in [('daylight', 'light'), ('evening', 'dark')]) {
        expect(
          css,
          contains(':root:has(#light-$id:checked){color-scheme:$scheme}'),
        );
      }
    });

    test('only offers the app once there is a store page', () {
      final note = front.querySelector('.app-note')!;
      if (inputs.site.appStoreUrl case final url?) {
        expect(note.querySelector('a')!.attributes['href'], url);
      } else {
        expect(note.text, contains('not in the App Store yet'));
        expect(note.querySelector('a'), isNull);
      }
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

    test('prunes unused design tokens and strips comment blocks', () {
      final tokenNames = {
        for (final m in RegExp(
          r'(--[a-z0-9-]+)\s*:',
        ).allMatches(inputs.tokenCss))
          m[1]!,
      };
      final used = {
        for (final m in RegExp(r'var\(\s*(--[a-z0-9-]+)').allMatches(css))
          m[1]!,
      };
      final declared = {
        for (final m in RegExp(r'(--[a-z0-9-]+)\s*:').allMatches(css)) m[1]!,
      };
      expect(tokenNames.intersection(declared).difference(used), isEmpty);
      expect(css, isNot(contains('/*')));
    });

    test('styles every class in the pages, and no other', () {
      final used = <String>{
        for (final page in [
          ...documents.values,
          guideWithNews,
          correctionsWithMistakes,
        ])
          for (final element in page.querySelectorAll('[class]'))
            ...element.classes,
      };
      Set<String> styledIn(String css) => {
        for (final m in RegExp(r'\.(-?[a-z][a-z0-9-]*)').allMatches(
          css
              .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
              .replaceAll(RegExp(r'url\([^)]*\)'), ''),
        ))
          m[1]!,
      };
      expect(
        used.difference(styledIn(css)),
        isEmpty,
        reason: 'classes without CSS',
      );
      expect(
        styledIn(authored).difference(used),
        isEmpty,
        reason: 'CSS without classes',
      );
    });

    test('view-switching radio groups describe their sibling landmarks', () {
      for (final (route, selector) in [
        ('/', 'fieldset.ask-keys'),
        ('/', 'fieldset.index'),
        ('/', 'fieldset.moments'),
        ('/', 'fieldset.kinds'),
        ('/', 'fieldset.prompt-choices'),
        ('/field-guide', 'fieldset.filter'),
      ]) {
        final page = documents[route]!;
        final group = page.querySelector(selector)!;
        final legend = group.querySelector('legend')!;
        expect(legend.text.trim(), isNotEmpty, reason: '$route $selector');
        final noteId = group.attributes['aria-describedby'];
        expect(noteId, isNotNull, reason: '$route $selector');
        final note = page.getElementById(noteId!);
        expect(note, isNotNull, reason: '$route $selector -> #$noteId');
        expect(note!.text.trim(), isNotEmpty, reason: '$route #$noteId');
      }

      // Every controlled panel container on / and /field-guide is a named
      // semantic region.
      for (final (route, selector) in [
        ('/', '.answers'),
        ('/', '.cases'),
        ('/', '.scripts'),
        ('/', '.texts'),
        ('/', '.prompts'),
        ('/field-guide', '[itemprop="mainEntity"]'),
        ('/field-guide', '.group'),
      ]) {
        final page = documents[route]!;
        final containers = page.querySelectorAll(selector);
        expect(containers, isNotEmpty, reason: '$route $selector');
        for (final container in containers) {
          final isRegion =
              container.localName == 'section' ||
              container.attributes['role'] == 'region';
          expect(isRegion, isTrue, reason: '$route $selector');
          final hasName =
              (container.attributes['aria-label']?.trim().isNotEmpty ??
                  false) ||
              (container.attributes['aria-labelledby']?.trim().isNotEmpty ??
                  false);
          expect(hasName, isTrue, reason: '$route $selector');
        }
      }

      // Field guide filter labels include per-category program counts.
      final guide = documents['/field-guide']!;
      final filterLabels = [
        for (final label in guide.querySelectorAll('fieldset.filter > label'))
          label.text.trim(),
      ];
      expect(
        filterLabels.first,
        '${UiText.allCategories.text} (${inputs.edition.lifelines.length})',
      );
      for (final label in filterLabels.skip(1)) {
        expect(label, matches(RegExp(r'\(\d+\)$')));
      }
    });

    test('mobile lifeline dossiers keep visible headings and plates above a bounded list', () {
      final mobileBlock = RegExp(
        r'@media \(max-width: (?:999|619)\.98px\)\s*\{([\s\S]*?)\n\}',
      ).allMatches(authored).map((m) => m[1]!).join('\n');
      final plateRule = RegExp(
        r'\.case\s*>\s*\.dossier\s*>\s*\.plate\s*\{([^}]*)\}',
      ).firstMatch(mobileBlock);
      if (plateRule != null) {
        expect(plateRule[1], isNot(contains('display: none')));
      }
      final headingRule = RegExp(
        r'\.case\s+\.dossier-body\s*>\s*h3\s*\{([^}]*)\}',
      ).firstMatch(mobileBlock);
      if (headingRule != null) {
        expect(headingRule[1], isNot(contains('display: none')));
        expect(headingRule[1], isNot(contains('clip-path: inset(50%)')));
      }

      final belowWideBlock = RegExp(
        r'@media \(max-width: 999\.98px\)\s*\{([\s\S]*?)\n\}',
      ).allMatches(authored).map((m) => m[1]!).join('\n');
      final mobileFloorsRule = RegExp(r'\.floors\s*\{([^}]*)\}')
          .firstMatch(belowWideBlock);
      expect(mobileFloorsRule, isNotNull);
      expect(mobileFloorsRule![1], contains('overflow-y: auto'));
      expect(mobileFloorsRule[1], contains('max-height:'));

      final desktopBlock = RegExp(
        r'@media \(min-width: 1000px\)\s*\{([\s\S]*?)\n\}',
      ).allMatches(authored).map((m) => m[1]!).join('\n');
      final desktopFloorsRule = RegExp(r'\.floors\s*\{([^}]*)\}')
          .firstMatch(desktopBlock);
      expect(desktopFloorsRule, isNotNull);
      expect(desktopFloorsRule![1], contains('display: contents'));

      final front = documents['/']!;
      final floors = front.querySelector('fieldset.index > .floors');
      expect(floors, isNotNull);
      expect(floors!.querySelector('legend'), isNull);
      expect(floors.querySelectorAll('.floor'), hasLength(6));
    });

    test('with less motion the words keep time and the stone holds still', () {
      final calm = _withoutBlocks(
        authored,
        '@media (prefers-reduced-motion: no-preference) {',
      );
      final moving = [
        for (final rule in RegExp(r'([^{}]+)\{([^{}]*)\}').allMatches(calm))
          if (RegExp(r'\b(animation|transition)[a-z-]*:').hasMatch(rule[2]!))
            rule[1]!.trim(),
      ];
      expect(moving, [
        '.bench:has(.run:checked) .words',
        '.bench:has(.run:checked) .breaths::after',
        '.bench:has(.run:checked) .when-on',
        '.bench:has(.run:checked) .when-done',
      ]);
      expect(authored, contains('.bench:has(.run:checked) .stone {'));
    });

    test('fluid typography scales at least 2x at 200% root text size', () {
      final fluidPattern = RegExp(r'[\d.](cqi|vw|svh|vh|dvh|lvh|cqw|cqh)\b');
      final fluidDecls = <_FontSizeDecl>[];
      var checkedCount = 0;

      for (final decl in _fontSizeDeclarations(authored)) {
        final value = decl.value;
        if (!fluidPattern.hasMatch(value)) continue;
        checkedCount++;

        expect(
          value,
          startsWith('clamp('),
          reason:
              '${decl.selector} (${decl.media ?? "all"}) uses viewport/container '
              'units without a root-relative clamp(): $value',
        );

        final args = _splitTopLevelArgs(
          value.substring('clamp('.length, value.length - 1),
        );
        expect(args, hasLength(3), reason: '${decl.selector}: $value');
        fluidDecls.add(decl);
      }

      expect(checkedCount, greaterThan(0));

      const viewports = <(int vw, double cqi100, double cqi200)>[
        (320, 2.88, 2.56),
        (1280, 11.8784, 11.8784),
      ];
      for (final (vw, cqi100, cqi200) in viewports) {
        final activeBySelector = <String, _FontSizeDecl>{};
        for (final decl in fluidDecls) {
          if (decl.minWidthPx <= vw && decl.maxWidthPx >= vw) {
            activeBySelector[decl.selector] = decl;
          }
        }
        expect(activeBySelector, isNotEmpty);

        for (final decl in activeBySelector.values) {
          final value = decl.value;
          final args = _splitTopLevelArgs(
            value.substring('clamp('.length, value.length - 1),
          );
          final at100 = _evalClamp(
            args,
            remPx: 16,
            vwPx: vw / 100,
            cqiPx: cqi100,
          );
          final at200 = _evalClamp(
            args,
            remPx: 32,
            vwPx: vw / 100,
            cqiPx: cqi200,
          );
          final ratio = at200 / at100;
          expect(
            ratio,
            greaterThanOrEqualTo(1.999),
            reason:
                '${decl.selector} at ${vw}px scaled ${ratio.toStringAsFixed(2)}x '
                '(${at100.toStringAsFixed(2)}px -> ${at200.toStringAsFixed(2)}px) '
                'for $value',
          );
        }
      }
    });

    test('fluid display containers wrap cleanly without nowrap locks', () {
      for (final selector in [
        '.wall',
        '.painted',
        '.word',
        '.giant',
        '.giant-long',
        '.foot-number',
      ]) {
        final bodies = _ruleBodies(authored, selector);
        expect(
          bodies.any((b) => b.contains('overflow-wrap: break-word')),
          isTrue,
          reason: '$selector should declare overflow-wrap: break-word',
        );
      }
      for (final selector in ['.giant-long', '.painted > span']) {
        final bodies = _ruleBodies(authored, selector);
        expect(
          bodies.any((b) => b.contains('white-space: nowrap')),
          isFalse,
          reason: '$selector must not lock text with white-space: nowrap',
        );
      }
    });

    test('ask-key plates keep readable contrast in every palette', () {
      double mixPercent(String selector) {
        final bodies = _ruleBodies(authored, selector);
        expect(bodies, isNotEmpty, reason: 'missing rule for $selector');
        final match = RegExp(
          r'background\s*:\s*color-mix\(\s*in srgb\s*,\s*var\(--thick\)\s*([\d.]+)%\s*,\s*var\(--face\)\s*\)',
        ).firstMatch(bodies.join('\n'));
        expect(
          match,
          isNotNull,
          reason: '$selector must mix var(--thick) into var(--face)',
        );
        return double.parse(match![1]!);
      }

      final uncheckedMix = mixPercent('.ask-keys .plate');
      final checkedMix = mixPercent('.ask-keys :checked + label .plate');

      for (final id in PaletteId.values) {
        final palette = inputs.tokens.palettes[id]!;
        final floor = id.isHighContrast ? 7.0 : 4.5;
        for (final zone in const [
          PaintZone.lifelines,
          PaintZone.resets,
          PaintZone.shield,
        ]) {
          final paint = palette.zones[zone]!;
          for (final (state, button, percent) in [
            ('unchecked', paint.quiet, uncheckedMix),
            ('checked', paint.key, checkedMix),
          ]) {
            final plate = button.fill.mixedWith(button.thick, percent / 100);
            final ratio = button.text.contrastWith(plate);
            expect(
              ratio,
              greaterThanOrEqualTo(floor),
              reason:
                  '${id.wire} ${zone.wire} $state ask plate ($percent% mix) '
                  'has contrast ${ratio.toStringAsFixed(2)}:1, needs $floor:1',
            );
          }
        }
      }
    });

    test('prints the field guide cleanly with full application URLs', () {
      expect(css, contains('@page{'));
      expect(css, contains('@media print{'));
      final printBlock = _blockBody(css, '@media print{');
      expect(printBlock, contains('color-scheme:light'));
      expect(
        printBlock,
        contains(
          '.skip,.top .tray,.help,.help-menu,.filter,.drop,.foot-nav{display:none}',
        ),
      );
      expect(printBlock, contains('.dossier{break-inside:avoid;'));
      expect(printBlock, contains('.statuses{break-inside:avoid;'));
      expect(printBlock, contains('.group>h2{break-after:avoid;'));
      expect(
        printBlock,
        contains(
          '.dossier-foot>a.key[href^="http"]::after{'
          'content:" (" attr(href) ")";overflow-wrap:anywhere}',
        ),
      );
      final cssPath = files.keys.singleWhere((p) => p.endsWith('.css'));
      expect(gzip.encode(files[cssPath]!).length, lessThan(18 * 1024));
    });

    test(
      'reset cards reflow in a wrapping flexbox grid without horizontal scroll',
      () {
        final momentBodies = _ruleBodies(authored, '.moments');
        expect(momentBodies, isNotEmpty);
        expect(
          momentBodies.any((b) => b.contains('flex-wrap: nowrap')),
          isFalse,
          reason: '.moments must not declare flex-wrap: nowrap',
        );
        expect(
          momentBodies.any((b) => b.contains('overflow-x: auto')),
          isFalse,
          reason: '.moments must not declare overflow-x: auto',
        );
        expect(
          momentBodies.any((b) => b.contains('flex-wrap: wrap')),
          isTrue,
          reason: '.moments should keep flex-wrap: wrap enabled',
        );
        expect(
          momentBodies.any((b) => b.contains('overflow: visible')),
          isTrue,
          reason: '.moments should keep overflow: visible',
        );

        final labelBodies = _ruleBodies(authored, '.moments > label');
        expect(labelBodies, isNotEmpty);
        expect(
          labelBodies.any((b) => b.contains('min-width: 0')),
          isTrue,
          reason: '.moments > label should declare min-width: 0',
        );
        expect(
          labelBodies.any((b) => b.contains('overflow-wrap: break-word')),
          isTrue,
          reason: '.moments > label should declare overflow-wrap: break-word',
        );
      },
    );
  });
}

/// Same-origin path for a spoken Reset recording under `/audio/v1/`.
final _sameOriginAudioPath = RegExp(
  r'^/audio/v1/[a-z0-9-]+\.[0-9a-f]{12}\.m4a$',
);

/// [css] without the blocks that start with [opening].
String _withoutBlocks(String css, String opening) {
  final start = css.indexOf(opening);
  if (start < 0) return css;
  var end = start + opening.length;
  for (var depth = 1; depth > 0; end++) {
    if (css[end] == '{') depth++;
    if (css[end] == '}') depth--;
  }
  return css.substring(0, start) + _withoutBlocks(css.substring(end), opening);
}

/// The contents of the first block in [css] that starts with [opening].
String _blockBody(String css, String opening) {
  final start = css.indexOf(opening);
  if (start < 0) {
    throw StateError('Missing block: $opening');
  }
  final bodyStart = start + opening.length;
  var end = bodyStart;
  for (var depth = 1; depth > 0; end++) {
    if (css[end] == '{') depth++;
    if (css[end] == '}') depth--;
  }
  return css.substring(bodyStart, end - 1);
}

typedef _FontSizeDecl = ({
  String selector,
  String value,
  String? media,
  int minWidthPx,
  int maxWidthPx,
});

/// Extracts every `font-size` declaration from [css] along with its enclosing
/// `@media` width bounds.
List<_FontSizeDecl> _fontSizeDeclarations(String css) {
  final result = <_FontSizeDecl>[];
  void walk(String block, String? media, int minW, int maxW) {
    var i = 0;
    while (i < block.length) {
      final open = block.indexOf('{', i);
      if (open < 0) break;
      final header = block.substring(i, open).trim();
      var depth = 1;
      var end = open + 1;
      while (end < block.length && depth > 0) {
        if (block[end] == '{') depth++;
        if (block[end] == '}') depth--;
        end++;
      }
      final body = block.substring(open + 1, end - 1);
      if (header.startsWith('@')) {
        var nextMin = minW;
        var nextMax = maxW;
        final minMatch = RegExp(r'min-width:\s*([\d.]+)px').firstMatch(header);
        if (minMatch != null) {
          nextMin = double.parse(minMatch[1]!).ceil();
        }
        final maxMatch = RegExp(r'max-width:\s*([\d.]+)px').firstMatch(header);
        if (maxMatch != null) {
          nextMax = double.parse(maxMatch[1]!).floor();
        }
        walk(body, header, nextMin, nextMax);
      } else {
        for (final match in RegExp(
          r'font-size\s*:\s*([^;]+);',
        ).allMatches(body)) {
          result.add((
            selector: header.replaceAll(RegExp(r'\s+'), ' '),
            value: match[1]!.replaceAll(RegExp(r'\s+'), ' ').trim(),
            media: media,
            minWidthPx: minW,
            maxWidthPx: maxW,
          ));
        }
      }
      i = end;
    }
  }

  final stripped = css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  walk(stripped, null, 0, 99999);
  return result;
}

/// Returns all declaration block bodies whose selector matches [target].
List<String> _ruleBodies(String css, String target) {
  final bodies = <String>[];
  void walk(String block) {
    var i = 0;
    while (i < block.length) {
      final open = block.indexOf('{', i);
      if (open < 0) break;
      final header = block.substring(i, open).trim();
      var depth = 1;
      var end = open + 1;
      while (end < block.length && depth > 0) {
        if (block[end] == '{') depth++;
        if (block[end] == '}') depth--;
        end++;
      }
      final body = block.substring(open + 1, end - 1);
      if (header.startsWith('@')) {
        walk(body);
      } else {
        final selectors = header
            .split(',')
            .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim());
        if (selectors.contains(target)) {
          bodies.add(body);
        }
      }
      i = end;
    }
  }

  walk(css);
  return bodies;
}

List<String> _splitTopLevelArgs(String input) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (ch == '(') depth++;
    if (ch == ')') depth--;
    if (ch == ',' && depth == 0) {
      parts.add(input.substring(start, i).trim());
      start = i + 1;
    }
  }
  parts.add(input.substring(start).trim());
  return parts;
}

double _evalClamp(
  List<String> args, {
  required double remPx,
  required double vwPx,
  required double cqiPx,
}) {
  final minVal = _evalCssLength(
    args[0],
    remPx: remPx,
    vwPx: vwPx,
    cqiPx: cqiPx,
  );
  final midVal = _evalCssLength(
    args[1],
    remPx: remPx,
    vwPx: vwPx,
    cqiPx: cqiPx,
  );
  final maxVal = _evalCssLength(
    args[2],
    remPx: remPx,
    vwPx: vwPx,
    cqiPx: cqiPx,
  );
  return midVal < minVal ? minVal : (midVal > maxVal ? maxVal : midVal);
}

/// Evaluates simple CSS length arithmetic (`rem`, `vw`, `cqi`, `calc()`,
/// `var(--em)` treated as 1.0 since it cancels in ratios).
double _evalCssLength(
  String expr, {
  required double remPx,
  required double vwPx,
  required double cqiPx,
}) {
  var s = expr
      .replaceAll('var(--em)', '1')
      .replaceAll('calc(', '(')
      .replaceAllMapped(
        RegExp(r'([\d.]+)rem'),
        (m) => '${double.parse(m[1]!) * remPx}',
      )
      .replaceAllMapped(
        RegExp(r'([\d.]+)vw'),
        (m) => '${double.parse(m[1]!) * vwPx}',
      )
      .replaceAllMapped(
        RegExp(r'([\d.]+)cqi'),
        (m) => '${double.parse(m[1]!) * cqiPx}',
      );
  s = s.replaceAll(' ', '');
  var pos = 0;
  late double Function() parseExpr;

  double parseFactor() {
    if (s[pos] == '(') {
      pos++;
      final value = parseExpr();
      pos++; // ')'
      return value;
    }
    final start = pos;
    while (pos < s.length && RegExp(r'[\d.]').hasMatch(s[pos])) {
      pos++;
    }
    return double.parse(s.substring(start, pos));
  }

  double parseTerm() {
    var value = parseFactor();
    while (pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final rhs = parseFactor();
      value = op == '*' ? value * rhs : value / rhs;
    }
    return value;
  }

  parseExpr = () {
    var value = parseTerm();
    while (pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final rhs = parseTerm();
      value = op == '+' ? value + rhs : value - rhs;
    }
    return value;
  };

  return parseExpr();
}
