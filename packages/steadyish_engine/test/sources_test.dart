import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/feeds.dart';

final _today = DateTime.utc(2027, 1, 19);

void main() {
  late FakeCloud cloud;
  late SourceReader reader;

  setUp(() async {
    cloud = await FakeCloud.start(migrated: false);
    reader = SourceReader(cloud, today: _today);
  });

  SourceConfig source(String id) => repo.sources.singleWhere((s) => s.id == id);

  test('the config lists all eight sources', () {
    expect(repo.sources, hasLength(8));
    expect(repo.sources.where((s) => s.isFeed).map((s) => s.id), [
      'triage_cancer_rss',
      'pubmed_psycho_oncology',
      'pubmed_caregiver_supportive',
      'europe_pmc_caregiver_oa',
      'nci_caregiver_updates',
    ], reason: 'the other three belong to the Monday sweep');
  });

  group('plain text', () {
    test('drops markup and evens out odd characters', () {
      expect(
        cleanText(
          '<p>A &amp; B\u00a0said \u201cyes\u201d \u2013 it\u2019s '
          'P&lt;0.05.</p><script>bad()</script><p>Next.</p>',
        ),
        'A & B said "yes" - it\'s P<0.05. Next.',
      );
    });

    test('reads extremely nested pages without overflowing the stack', () {
      const depth = 12000;
      final markup =
          '${'<div>' * depth}<p>Apply now for assistance.</p>${'</div>' * depth}';
      expect(pageText(markup), 'Apply now for assistance.');
    });
  });

  group('RSS', () {
    test(
      'skips one item with a malformed link instead of the whole feed',
      () async {
        cloud.on(
          'triagecancer.org',
          (_) => textReply(
            rss([
              (
                title: 'Broken item',
                link: 'https://triagecancer.org:badport/x',
                date: 'Fri, 15 Jan 2027 09:30:00 -0800',
                body: '<p>${'Good text but broken address. ' * 20}</p>',
              ),
              (
                title: 'Working item',
                link: 'https://triagecancer.org/good-leave',
                date: 'Fri, 15 Jan 2027 09:30:00 -0800',
                body: '<p>${'Partners can now file online. ' * 30}</p>',
              ),
            ]),
          ),
        );
        final found = await reader.read(source('triage_cancer_rss'));
        expect(found.map((c) => c.title), ['Working item']);
      },
    );

    test('reads what a feed says about each story', () async {
      cloud.on(
        'triagecancer.org',
        (_) => textReply(
          rss([
            (
              title: 'Paid leave rules change in Nevada',
              link: 'https://triagecancer.org/nevada-leave',
              date: 'Fri, 15 Jan 2027 09:30:00 -0800',
              body: '<p>${'Partners can now file online. ' * 30}</p>',
            ),
          ]),
        ),
      );
      final found = await reader.read(source('triage_cancer_rss'));
      final story = found.single;
      expect(story.title, 'Paid leave rules change in Nevada');
      expect(story.url, 'https://triagecancer.org/nevada-leave');
      expect(story.publishedOn, DateTime.utc(2027, 1, 15, 17, 30));
      expect(story.kind, SourceKind.policy);
      expect(story.publisher, 'Triage Cancer');
      expect(story.text, startsWith('Partners can now file online.'));
      expect(cloud.calls, hasLength(1), reason: 'the feed text was enough');
    });

    test('opens the page when the feed only teases', () async {
      cloud.on(
        'www.cancer.gov',
        (call) => call.url.path.endsWith('.rss')
            ? textReply(
                rss([
                  (
                    title: 'Helping a caregiver sleep',
                    link: 'https://www.cancer.gov/blog/sleep',
                    date: 'Tue, 12 Jan 2027 12:00:00 +0000',
                    body: 'A short teaser about caregiver sleep.',
                  ),
                ]),
              )
            : textReply(
                '<html><body><nav>Menu</nav><article><h1>Helping</h1>'
                '<p>${'A real sentence about caregivers. ' * 20}</p></article>'
                '<footer>Contact</footer></body></html>',
              ),
      );
      final story = (await reader.read(source('nci_caregiver_updates'))).single;
      expect(story.text, contains('A real sentence about caregivers.'));
      expect(story.text, isNot(contains('Menu')));
      expect(story.text, isNot(contains('Contact')));
    });

    test('keeps only stories on topic, and skips known links', () async {
      cloud.on(
        'www.cancer.gov',
        (_) => textReply(
          rss([
            (
              title: 'A new telescope for tumors',
              link: 'https://www.cancer.gov/blog/telescope',
              date: 'Tue, 12 Jan 2027 12:00:00 +0000',
              body: 'Nothing about people at home.',
            ),
            (
              title: 'Caregiver news you saw already',
              link: 'https://www.cancer.gov/blog/seen?utm_source=rss',
              date: 'Tue, 12 Jan 2027 12:00:00 +0000',
              body: 'A caregiver story.',
            ),
          ]),
        ),
      );
      final found = await reader.read(
        source('nci_caregiver_updates'),
        seenUrls: {'https://cancer.gov/blog/seen'},
      );
      expect(found, isEmpty);
      expect(cloud.calls, hasLength(1), reason: 'no page was opened');
    });

    test('never opens a page on another site', () async {
      cloud.on(
        'www.cancer.gov',
        (_) => textReply(
          rss([
            (
              title: 'Caregiver offer',
              link: 'https://ads.example.com/x',
              date: 'Tue, 12 Jan 2027 12:00:00 +0000',
              body: 'A caregiver teaser.',
            ),
          ]),
        ),
      );
      expect(await reader.read(source('nci_caregiver_updates')), isEmpty);
    });

    test('fetches teaser pages concurrently up to cap, preserves order, and falls back on error', () async {
      var inFlight = 0;
      var maxInFlight = 0;
      cloud.on('www.cancer.gov', (call) async {
        if (call.url.path.endsWith('.rss')) {
          return textReply(
            rss([
              for (var i = 0; i < 5; i++)
                (
                  title: 'Caregiver story $i',
                  link: 'https://www.cancer.gov/blog/story-$i',
                  date: 'Tue, 12 Jan 2027 12:00:00 +0000',
                  body: 'Teaser $i for caregivers.',
                ),
            ]),
          );
        }
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        try {
          // Make earlier pages finish slower than later pages to verify
          // original feed order is preserved.
          final delayMs = switch (call.url.path) {
            '/blog/story-0' => 45,
            '/blog/story-1' => 30,
            '/blog/story-2' => 15,
            '/blog/story-3' => 10,
            _ => 5,
          };
          await Future<void>.delayed(Duration(milliseconds: delayMs));
          if (call.url.path == '/blog/story-2') {
            return textReply('server error', status: 503);
          }
          if (call.url.path == '/blog/story-3') {
            throw const HttpProblem(HttpProblemKind.timeout, 'www.cancer.gov');
          }
          return textReply(
            '<html><body><article><p>Full text for ${call.url.path}. '
            '${'Caregiver guidance sentence. ' * 25}</p></article></body></html>',
          );
        } finally {
          inFlight--;
        }
      });

      final found = await reader.read(source('nci_caregiver_updates'));
      expect(maxInFlight, SourceReader.defaultMaxConcurrentPages);
      expect(found.map((c) => c.title), [
        'Caregiver story 0',
        'Caregiver story 1',
        'Caregiver story 2',
        'Caregiver story 3',
        'Caregiver story 4',
      ]);
      expect(found[0].text, contains('Full text for /blog/story-0.'));
      expect(found[1].text, contains('Full text for /blog/story-1.'));
      expect(found[2].text, 'Teaser 2 for caregivers.');
      expect(found[3].text, 'Teaser 3 for caregivers.');
      expect(found[4].text, contains('Full text for /blog/story-4.'));
    });
  });

  group('PubMed', () {
    test('asks for recent studies and reads each abstract', () async {
      cloud.on(
        'eutils.ncbi.nlm.nih.gov',
        (call) => call.url.path.endsWith('esearch.fcgi')
            ? jsonReply({
                'esearchresult': {
                  'idlist': ['101', '102'],
                },
              })
            : textReply(pubmedXml),
      );
      final found = await reader.read(source('pubmed_psycho_oncology'));
      final search = cloud.calls.first.url.queryParameters;
      expect(search['reldate'], '30');
      expect(search['retmax'], '25');
      expect(search['term'], contains('caregiver[tiab]'));
      expect(cloud.calls.last.url.queryParameters['id'], '101,102');

      final study = found.first;
      expect(study.title, 'A sleep program for partners of people with cancer');
      expect(study.url, 'https://doi.org/10.1002/pon.70001');
      expect(study.doi, '10.1002/pon.70001');
      expect(study.publisher, 'Psycho-Oncology');
      expect(study.publishedOn, DateTime.utc(2027, 1, 9));
      expect(study.kind, SourceKind.study);
      expect(study.text, startsWith('BACKGROUND: Partners sleep badly.'));
      expect(study.text, contains('RESULTS: Partners slept 32 minutes more'));

      final review = found.last;
      expect(review.publisher, 'Cancer Nursing', reason: 'no long subtitle');
      expect(review.kind, SourceKind.review);
      expect(review.url, 'https://pubmed.ncbi.nlm.nih.gov/102/');
      expect(review.retracted, isTrue);
      expect(review.publishedOn, DateTime.utc(2027, 1, 11));
    });

    test('no hits means no second request', () async {
      cloud.on(
        'eutils.ncbi.nlm.nih.gov',
        (_) => jsonReply({
          'esearchresult': {'idlist': <String>[]},
        }),
      );
      expect(await reader.read(source('pubmed_psycho_oncology')), isEmpty);
      expect(cloud.calls, hasLength(1));
    });
  });

  test('Europe PMC results become studies', () async {
    cloud.on('www.ebi.ac.uk', (_) => jsonReply(europePmc));
    final found = await reader.read(source('europe_pmc_caregiver_oa'));
    final query = cloud.calls.single.url.queryParameters;
    expect(query['query'], contains('FIRST_PDATE:[2026-12-20 TO 2027-01-19]'));
    expect(query['resultType'], 'core');
    final study = found.single;
    expect(study.url, 'https://doi.org/10.1007/s00520-027-00001-1');
    expect(study.publisher, 'Supportive Care in Cancer');
    expect(study.publishedOn, DateTime.utc(2027, 1, 8));
    expect(study.text, startsWith('Background Couples were asked'));
    expect(study.licenseTier, 'open_access');
  });

  test('Europe PMC skips a result with a bad date', () async {
    cloud.on(
      'www.ebi.ac.uk',
      (_) => jsonReply({
        'resultList': {
          'result': [
            {
              'pmid': '999',
              'title': 'Bad date',
              'abstractText': 'Skipped.',
              'firstPublicationDate': 'not-a-date',
              'journalInfo': {
                'journal': {'title': 'Journal'},
              },
            },
            ...(europePmc['resultList']! as Map<String, Object?>)['result']!
                as List<Object?>,
          ],
        },
      }),
    );
    final found = await reader.read(source('europe_pmc_caregiver_oa'));
    expect(found.single.url, 'https://doi.org/10.1007/s00520-027-00001-1');
  });

  test('a source that is down is a problem the run can survive', () async {
    cloud.on('www.ebi.ac.uk', (_) => textReply('busy', status: 503));
    await expectLater(
      reader.read(source('europe_pmc_caregiver_oa')),
      throwsA(isA<SourceProblem>()),
    );
    cloud.on('www.ebi.ac.uk', (_) => textReply('<html>not json'));
    await expectLater(
      reader.read(source('europe_pmc_caregiver_oa')),
      throwsA(isA<SourceProblem>()),
    );
  });

  group('Crossref', () {
    Future<Integrity> check(Object? message, {int status = 200}) {
      cloud.on(
        'api.crossref.org',
        (_) => jsonReply({'message': message}, status: status),
      );
      return CrossrefCheck(cloud, sleep: (_) async {}).check('10.1/x');
    }

    test('knows a retraction when it sees one', () async {
      expect(
        await check({
          'updated-by': [
            {'type': 'correction'},
            {'type': 'retraction'},
          ],
        }),
        Integrity.retracted,
      );
      expect(
        await check({
          'updated-by': [
            {'type': 'expression_of_concern'},
          ],
        }),
        Integrity.retracted,
      );
      expect(await check({'title': <String>[]}), Integrity.sound);
      expect(
        await check({
          'updated-by': [
            {'type': 'correction'},
          ],
        }),
        Integrity.sound,
      );
    });

    test('an unknown DOI is sound, and an outage is unknown', () async {
      expect(await check(null, status: 404), Integrity.sound);
      expect(await check(null, status: 503), Integrity.unknown);
      cloud.on(
        'api.crossref.org',
        (_) => throw const HttpProblem(HttpProblemKind.timeout, 'x'),
      );
      expect(
        await CrossrefCheck(cloud, sleep: (_) async {}).check('10.1/x'),
        Integrity.unknown,
      );
    });

    test('waits its turn when Crossref is busy', () async {
      final waits = <Duration>[];
      cloud.on(
        'api.crossref.org',
        (_) => cloud.calls.length < 3
            ? jsonReply(null, status: 429)
            : jsonReply({'message': <String, Object?>{}}),
      );
      final check = CrossrefCheck(cloud, sleep: (d) async => waits.add(d));
      expect(
        await check.check('10.1016/S0140-6736(97)11096-0'),
        Integrity.sound,
      );
      expect(waits, hasLength(2));
      expect(waits.last, greaterThan(waits.first));
      expect(
        '${cloud.calls.last.url}',
        'https://api.crossref.org/works/10.1016/S0140-6736(97)11096-0',
      );
    });

    test('finds the DOI in a link', () {
      expect(doiIn('https://doi.org/10.1002/pon.70001'), '10.1002/pon.70001');
      expect(doiIn('https://pubmed.ncbi.nlm.nih.gov/102/'), isNull);
    });
  });
}
