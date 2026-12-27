import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_github.dart';

final _monday = DateTime.utc(2027, 1, 18, 10, 17);

void main() {
  group('what a page says', () {
    PageVerdict judge(
      String text, {
      int status = 200,
      WatchPlan plan = const WatchPlan(),
      String asked = 'https://example.org/help',
      String? landed,
    }) => judgePage(
      asked: Uri.parse(asked),
      reply: textReply(
        '<html><body><p>$text</p><p>${'More about the program. ' * 20}</p>',
        status: status,
        url: Uri.parse(landed ?? asked),
      ),
      plan: plan,
    ).verdict;

    test('open needs an actual invitation', () {
      for (final yes in [
        'Apply now for help with rent.',
        'Applications are currently open.',
        'We are now accepting applications.',
        'Start your application today.',
        'Request a cleaning online.',
        'Fill out our form and we will call.',
        'Registration is now open.',
      ]) {
        expect(judge(yes), PageVerdict.open, reason: yes);
      }
      for (final no in [
        'We help families with cancer.',
        'Apply now to volunteer.',
        'Job applications are open for a bookkeeper.',
      ]) {
        expect(judge(no), PageVerdict.unclear, reason: no);
      }
    });

    test('closed and waitlist win over any invitation', () {
      expect(
        judge('Apply now. Applications are currently closed.'),
        PageVerdict.closed,
      );
      expect(
        judge('Start your application. Registration opens in spring.'),
        PageVerdict.waitlist,
      );
      expect(judge('Join our waitlist.'), PageVerdict.waitlist);
    });

    test('a page can bring its own words for closed', () {
      const plan = WatchPlan(closedPhrases: ['the kitchen is resting']);
      expect(
        judge('Apply now. The kitchen is resting.', plan: plan),
        PageVerdict.closed,
      );
    });

    test('one page with many funds is never called open or closed', () {
      const plan = WatchPlan(manyOffers: true);
      expect(judge('Apply now.', plan: plan), PageVerdict.manyOffers);
      expect(judge('This fund is closed.', plan: plan), PageVerdict.manyOffers);
    });

    test('a guarded page is blocked, not broken', () {
      for (final status in [401, 403, 429, 451, 503]) {
        expect(
          judge('', status: status),
          status == 503 ? PageVerdict.unreachable : PageVerdict.blocked,
        );
      }
      final challenge = judgePage(
        asked: Uri.parse('https://example.org/'),
        reply: textReply(
          '<title>Just a moment...</title>Verify you are human.',
          url: Uri.parse('https://example.org/'),
        ),
        plan: const WatchPlan(),
      );
      expect(challenge.verdict, PageVerdict.blocked);
    });

    test('gone pages and new owners are dead links', () {
      expect(judge('', status: 404), PageVerdict.dead);
      expect(judge('', status: 410), PageVerdict.dead);
      expect(
        judge('Apply now.', landed: 'https://casino.example.net/'),
        PageVerdict.dead,
      );
      expect(
        judge('Apply now.', landed: 'https://www.example.org/help/'),
        PageVerdict.open,
      );
    });

    test('words that a visitor cannot see do not count', () {
      final page = judgePage(
        asked: Uri.parse('https://example.org/'),
        reply: textReply(
          '<body><script>"applications are closed"</script>'
          '<p hidden>Fund is closed</p><p>Apply now.</p>'
          '<p>${'More words. ' * 30}</p></body>',
          url: Uri.parse('https://example.org/'),
        ),
        plan: const WatchPlan(),
      );
      expect(page.verdict, PageVerdict.open);
    });
  });

  group('robots.txt', () {
    bool allowed(String robots, String path) =>
        RobotsRules.parse(robots).allows(path);

    test('the longest matching rule decides', () {
      const robots = '''
User-agent: *
Disallow: /private
Allow: /private/help
Disallow: /*.pdf\$
''';
      expect(allowed(robots, '/help'), isTrue);
      expect(allowed(robots, '/private/x'), isFalse);
      expect(allowed(robots, '/private/help/form'), isTrue);
      expect(allowed(robots, '/files/a.pdf'), isFalse);
      expect(allowed('', '/x'), isTrue);
      expect(allowed('User-agent: *\nDisallow:', '/x'), isTrue);
    });

    test('rules for our own name replace the general ones', () {
      const robots = '''
User-agent: SteadyishWatch
Disallow: /

User-agent: *
Allow: /
''';
      expect(allowed(robots, '/help'), isFalse);
      expect(allowed('User-agent: OtherBot\nDisallow: /', '/help'), isTrue);
    });

    test(
      'handles anchor, wildcard, metacharacter, and tie-break edge cases',
      () {
        expect(allowed('User-agent: *\nDisallow: *\$', '/anything'), isFalse);
        expect(allowed('User-agent: *\nDisallow: /\$', '/'), isFalse);
        expect(allowed('User-agent: *\nDisallow: /\$', '/help'), isTrue);
        expect(allowed('User-agent: *\nDisallow: \$', ''), isFalse);
        expect(allowed('User-agent: *\nDisallow: \$', '/'), isTrue);
        expect(
          allowed(
            r'User-agent: *'
                '\n'
                r'Disallow: /a.b+c?d(e)[f]$',
            '/a.b+c?d(e)[f]',
          ),
          isFalse,
        );
        expect(
          allowed(
            r'User-agent: *'
                '\n'
                r'Disallow: /a.b+c?d(e)[f]$',
            '/axb+c?d(e)[f]',
          ),
          isTrue,
        );
        expect(
          allowed('User-agent: *\nDisallow: /same\nAllow: /same', '/same/page'),
          isTrue,
        );
        expect(
          allowed('User-agent: *\nAllow: /same\nDisallow: /same', '/same/page'),
          isTrue,
        );
        expect(allowed('User-agent: *\nDisallow: /a*a\$', '/a'), isTrue);
        expect(allowed('User-agent: *\nDisallow: /a*a\$', '/aa'), isFalse);
      },
    );

    test('evaluates consecutive and alternating wildcards in linear time', () {
      const path = '/get-help/financial-assistance/';
      for (final n in [4, 6, 8, 20]) {
        final robots = 'User-agent: *\nDisallow: /${'*' * n}z\$\n';
        final sw = Stopwatch()..start();
        final result = RobotsRules.parse(robots).allows(path);
        sw.stop();
        expect(result, isTrue);
        expect(sw.elapsedMilliseconds, lessThan(50));
      }

      const consecutive = 'User-agent: *\nDisallow: /****************z\$\n';
      final consecutiveSw = Stopwatch()..start();
      expect(allowed(consecutive, path), isTrue);
      expect(allowed(consecutive, '/get-help/z'), isFalse);
      consecutiveSw.stop();
      expect(consecutiveSw.elapsedMilliseconds, lessThan(50));

      const alternating =
          'User-agent: *\nDisallow: /*a*a*a*a*a*a*a*a*a*a*z\$\n';
      final repeatedPath = '/${'a' * 100}';
      final alternatingSw = Stopwatch()..start();
      expect(allowed(alternating, repeatedPath), isTrue);
      expect(allowed(alternating, '${repeatedPath}z'), isFalse);
      alternatingSw.stop();
      expect(alternatingSw.elapsedMilliseconds, lessThan(50));
    });

    test('bounds stored rule count and ignores oversized rules', () {
      final manyRules = StringBuffer('User-agent: *\n');
      for (var i = 0; i < RobotsRules.maxRules + 50; i++) {
        manyRules.writeln('Disallow: /blocked-$i\$');
      }
      final sw = Stopwatch()..start();
      final parsed = RobotsRules.parse(manyRules.toString());
      expect(parsed.allows('/blocked-0'), isFalse);
      expect(parsed.allows('/blocked-${RobotsRules.maxRules - 1}'), isFalse);
      expect(parsed.allows('/blocked-${RobotsRules.maxRules}'), isTrue);
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(100));

      final oversized = '/${'a' * RobotsRules.maxRuleLength}';
      expect(allowed('User-agent: *\nDisallow: $oversized', oversized), isTrue);
    });
  });

  group('the Monday sweep', () {
    late FakeCloud cloud;
    late FakeGitHub github;
    late StateStore store;
    late DateTime now;
    late List<String> lines;

    final cleaning = repo.seed.lifelines.first;
    final pan = repo.seed.lifelines.singleWhere(
      (l) => l.id == 'pan-foundation',
    );
    final host = Uri.parse(cleaning.url).host;

    setUp(() async {
      cloud = await FakeCloud.start();
      github = FakeGitHub(cloud);
      now = _monday;
      lines = [];
      store = StateStore(
        D1Client(cloud, repo.site.cloudflare, token: 't'),
        now: () => now,
      );
      await store.seedLifelines(repo.seed.lifelines, repo.watchPlans);
      cloud.calls.clear();
    });

    Future<LifelineState> sweep({List<Lifeline>? only}) async {
      final log = RunLog(lines.add);
      await GrantWatchdog(
        http: cloud,
        store: store,
        issues: GitHubIssues(
          cloud,
          log,
          repository: 'radiofreelove/steadyish',
          token: 'gh-secret',
        ),
        log: log,
        plans: repo.watchPlans,
        now: () => now,
        sleep: (_) async {},
      ).sweep(only ?? [cleaning]);
      return (await store.lifelineStates())[(only ?? [cleaning]).first.id]!;
    }

    void page(String text, {int status = 200, String? on}) => cloud.on(
      on ?? host,
      (call) => call.url.path == '/robots.txt'
          ? textReply('', status: 404)
          : textReply(
              '<p>$text</p><p>${'More about the program. ' * 20}</p>',
              status: status,
              url: call.url,
            ),
    );

    void outage() =>
        cloud.on(host, (_) => throw HttpProblem(HttpProblemKind.timeout, host));

    test(
      'marks a program open only on evidence, and stamps the time',
      () async {
        page('Apply now for a free cleaning.');
        final state = await sweep();
        expect(state.status, LiveStatus.open);
        expect(state.lastCheckedAt, _monday);
        expect(github.issues, isEmpty, reason: 'a first look is not news');
      },
    );

    test('a closed page flips the card and opens one issue', () async {
      page('Apply now.');
      await sweep();
      page('We are not accepting new applications.');
      now = now.add(const Duration(days: 7));
      expect((await sweep()).status, LiveStatus.paused);
      expect(github.titled('grant-status-change'), [
        'Cleaning for a Reason went from Open to Paused',
      ]);
      expect(github.issues.single.body, contains(cleaning.url));
      expect(github.issues.single.body, contains('not accepting new'));
      now = now.add(const Duration(days: 7));
      await sweep();
      expect(github.issues, hasLength(1));
    });

    test('a program that reopens becomes a story for the next drop', () async {
      page('Applications are closed.');
      await sweep();
      page('Good news. We are now accepting applications.');
      now = now.add(const Duration(days: 7));
      expect((await sweep()).status, LiveStatus.open);
      final story = (await store.stories(CandidateStatus.pending)).single;
      expect(story.kind, SourceKind.grant);
      expect(
        story.title,
        'Cleaning for a Reason is taking requests again, January 2027',
      );
      expect(story.url, cleaning.url);
      expect(story.text, contains('now accepting applications'));
      expect(
        SourceRules.check(story, today: now),
        isEmpty,
        reason: 'it must pass the first gate',
      );
    });

    test('a reopening story uses the UTC calendar month and day', () async {
      page('Applications are closed.');
      await sweep();
      page('Good news. We are now accepting applications.');
      now = DateTime.utc(2027, 2, 1, 0, 15).toLocal();
      expect(now.isUtc, isFalse);
      expect((await sweep()).status, LiveStatus.open);
      final story = (await store.stories(CandidateStatus.pending)).single;
      expect(
        story.title,
        'Cleaning for a Reason is taking requests again, February 2027',
      );
      expect(story.publishedOn, DateTime.utc(2027, 2, 1));
    });

    test('a guarded site is quietly left to the reader', () async {
      page('', status: 403);
      final state = await sweep();
      expect(state.status, LiveStatus.verifyOnSite);
      expect(state.failures, 0);
      expect(github.issues, isEmpty);
    });

    test('robots.txt is respected without opening the page', () async {
      int? robotsMaxBytes;
      cloud.on(host, (call) {
        if (call.url.path == '/robots.txt') {
          robotsMaxBytes = call.maxBytes;
          return textReply('User-agent: *\nDisallow: /');
        }
        fail('the page must not be opened');
      });
      expect((await sweep()).status, LiveStatus.verifyOnSite);
      expect(robotsMaxBytes, 500 * 1024);
      expect(github.issues, isEmpty);
    });

    test('one dead link keeps the last good answer, two do not', () async {
      page('Apply now.');
      await sweep();
      page('', status: 404);
      now = now.add(const Duration(days: 7));
      final once = await sweep();
      expect((once.status, once.failures), (LiveStatus.open, 1));
      expect(github.issues, isEmpty);
      now = now.add(const Duration(days: 7));
      final twice = await sweep();
      expect((twice.status, twice.failures), (LiveStatus.verifyOnSite, 2));
      expect(github.titled('broken-lifeline'), [
        'Broken link: Cleaning for a Reason',
      ]);
      page('Apply now.');
      expect((await sweep()).failures, 0);
    });

    test('an outage changes nothing for three weeks', () async {
      page('Apply now.');
      await sweep();
      outage();
      now = now.add(const Duration(days: 21));
      expect((await sweep()).status, LiveStatus.open);
      now = now.add(const Duration(days: 1));
      final stale = await sweep();
      expect(stale.status, LiveStatus.verifyOnSite);
      expect(stale.lastCheckedAt, _monday, reason: 'last time we saw it');
      expect(github.issues, isEmpty);
    });

    test('a page of many funds always sends the reader to look', () async {
      page('This fund is closed. Apply now.', on: Uri.parse(pan.url).host);
      final state = await sweep(only: [pan]);
      expect(state.status, LiveStatus.verifyOnSite);
      expect(state.note, contains('each opens on its own'));
      expect(github.issues, isEmpty);
    });

    test('every note a reader can see passes the house rules', () {
      for (final note in WatchNote.values) {
        expect(RuleEngine.checkSentence(note.text), isEmpty, reason: note.text);
        expect(note.text.length, lessThan(120));
      }
    });

    test('the log names programs and verdicts, never page text', () async {
      page('Apply now. A very quotable sentence.');
      await sweep();
      expect(lines.join('\n'), contains('cleaning-for-a-reason'));
      expect(lines.join('\n'), isNot(contains('quotable')));
    });

    test('sweeps 24 distinct hosts concurrently up to the cap in one D1 batch', () async {
      final lifelines = repo.seed.lifelines;
      expect(lifelines, hasLength(24));
      var inFlight = 0;
      var peakConcurrent = 0;
      final inFlightPerHost = <String, int>{};
      var peakPerHost = 0;
      final sleeps = <Duration>[];

      for (final lifeline in lifelines) {
        final targetHost = Uri.parse(lifeline.url).host;
        cloud.on(targetHost, (call) async {
          inFlight++;
          peakConcurrent = max(peakConcurrent, inFlight);
          final hostCount = (inFlightPerHost[targetHost] ?? 0) + 1;
          inFlightPerHost[targetHost] = hostCount;
          peakPerHost = max(peakPerHost, hostCount);
          await Future<void>.delayed(const Duration(milliseconds: 5));
          inFlight--;
          inFlightPerHost[targetHost] = inFlightPerHost[targetHost]! - 1;
          return call.url.path == '/robots.txt'
              ? textReply('', status: 404)
              : textReply(
                  '<p>Apply now.</p><p>${'More about the program. ' * 20}</p>',
                  url: call.url,
                );
        });
      }

      cloud.calls.clear();
      final log = RunLog(lines.add);
      final counts = await GrantWatchdog(
        http: cloud,
        store: store,
        issues: GitHubIssues(
          cloud,
          log,
          repository: 'radiofreelove/steadyish',
          token: 'gh-secret',
        ),
        log: log,
        plans: repo.watchPlans,
        now: () => now,
        sleep: (duration) async => sleeps.add(duration),
        maxConcurrentHosts: 6,
      ).sweep(lifelines);

      expect(peakConcurrent, 6);
      expect(
        peakPerHost,
        1,
        reason: 'never send concurrent requests to the same host',
      );
      expect(
        sleeps,
        hasLength(24),
        reason: 'one 1-second gap per host between robots.txt and page fetch',
      );
      expect(sleeps.every((d) => d == const Duration(seconds: 1)), isTrue);

      final d1Calls = cloud.calls
          .where((c) => c.url.path.contains('/d1/database/'))
          .toList();
      expect(
        d1Calls,
        hasLength(2),
        reason: 'one SELECT for existing states and one batched UPDATE',
      );
      final batchBody =
          jsonDecode(utf8.decode(d1Calls.last.body!)) as Map<String, Object?>;
      expect(batchBody['batch'], hasLength(24));

      final checkedIds = [
        for (final line in lines)
          if (line.startsWith('checked '))
            RegExp(r'id=(\S+)').firstMatch(line)!.group(1)!,
      ];
      expect(checkedIds, lifelines.map((l) => l.id).toList());
      expect(counts.values.reduce((a, b) => a + b), 24);
    });

    test('paces multiple lifelines on the same host sequentially with one robots.txt', () async {
      Lifeline onShared(String id, String path) => Lifeline(
        id: id,
        name: 'Program $id',
        category: LifelineCategory.moneyAndBills,
        kidsOnly: false,
        tagline: 'Help with bills.',
        whatItActuallyIs: 'Pays bills directly.',
        whoReallyQualifies: 'Adults in treatment.',
        theCatch: 'Requires clinic letter.',
        applyMinutes: 10,
        url: 'https://shared.example.org$path',
        liveStatus: LiveStatus.verifyOnSite,
        statusNote: 'Open the link to see.',
        lastCheckedAt: _monday,
      );

      final shared = [
        onShared('shared-a', '/a'),
        onShared('shared-b', '/b'),
        onShared('shared-c', '/c'),
      ];
      await store.seedLifelines(shared, const {});
      cloud.calls.clear();

      final events = <String>[];
      var inFlight = 0;
      var peakInFlight = 0;
      cloud.on('shared.example.org', (call) async {
        inFlight++;
        peakInFlight = max(peakInFlight, inFlight);
        events.add('GET ${call.url.path}');
        await Future<void>.delayed(Duration.zero);
        inFlight--;
        return call.url.path == '/robots.txt'
            ? textReply('', status: 404)
            : textReply(
                '<p>Apply now.</p><p>${'More about the program. ' * 20}</p>',
                url: call.url,
              );
      });

      final log = RunLog(lines.add);
      await GrantWatchdog(
        http: cloud,
        store: store,
        issues: GitHubIssues(
          cloud,
          log,
          repository: 'radiofreelove/steadyish',
          token: 'gh-secret',
        ),
        log: log,
        plans: const {},
        now: () => now,
        sleep: (duration) async {
          expect(duration, const Duration(seconds: 1));
          events.add('sleep');
        },
        maxConcurrentHosts: 6,
      ).sweep(shared);

      expect(peakInFlight, 1);
      expect(events, [
        'GET /robots.txt',
        'sleep',
        'GET /a',
        'sleep',
        'GET /b',
        'sleep',
        'GET /c',
      ]);
    });

    test(
      'a host blocked by robots.txt incurs zero page fetches and zero sleeps',
      () async {
        final sleeps = <Duration>[];
        cloud.on(
          host,
          (call) => call.url.path == '/robots.txt'
              ? textReply('User-agent: *\nDisallow: /')
              : fail('the page must not be opened'),
        );
        cloud.calls.clear();
        final log = RunLog(lines.add);
        await GrantWatchdog(
          http: cloud,
          store: store,
          issues: GitHubIssues(
            cloud,
            log,
            repository: 'radiofreelove/steadyish',
            token: 'gh-secret',
          ),
          log: log,
          plans: repo.watchPlans,
          now: () => now,
          sleep: (d) async => sleeps.add(d),
        ).sweep([cleaning]);

        expect(sleeps, isEmpty);
        expect(cloud.to(host), hasLength(1));
        expect(cloud.to(host).single.url.path, '/robots.txt');
      },
    );

    test(
      'preserves original order and fetches GitHub issues once per label',
      () async {
        final trio = repo.seed.lifelines
            .where((l) => !(repo.watchPlans[l.id]?.manyOffers ?? false))
            .take(3)
            .toList();
        for (final lifeline in trio) {
          page('Apply now.', on: Uri.parse(lifeline.url).host);
        }
        await sweep(only: trio);

        // Now flip all three to closed, forcing host 0 to finish last.
        final slowHost = Uri.parse(trio[0].url).host;
        final fastHost1 = Uri.parse(trio[1].url).host;
        final fastHost2 = Uri.parse(trio[2].url).host;
        final releaseSlow = Completer<void>();
        var fastDone = 0;

        cloud.on(slowHost, (call) async {
          if (call.url.path != '/robots.txt') {
            await releaseSlow.future;
          }
          return call.url.path == '/robots.txt'
              ? textReply('', status: 404)
              : textReply(
                  '<p>Applications are closed.</p>'
                  '<p>${'More about the program. ' * 20}</p>',
                  url: call.url,
                );
        });
        for (final fastHost in [fastHost1, fastHost2]) {
          cloud.on(fastHost, (call) {
            if (call.url.path != '/robots.txt') {
              fastDone++;
              if (fastDone == 2 && !releaseSlow.isCompleted) {
                releaseSlow.complete();
              }
            }
            return call.url.path == '/robots.txt'
                ? textReply('', status: 404)
                : textReply(
                    '<p>Applications are closed.</p>'
                    '<p>${'More about the program. ' * 20}</p>',
                    url: call.url,
                  );
          });
        }

        lines.clear();
        cloud.calls.clear();
        now = now.add(const Duration(days: 7));
        await sweep(only: trio);

        final checkedIds = [
          for (final line in lines)
            if (line.startsWith('checked '))
              RegExp(r'id=(\S+)').firstMatch(line)!.group(1)!,
        ];
        expect(checkedIds, trio.map((l) => l.id).toList());
        expect(github.titled('grant-status-change'), [
          for (final lifeline in trio)
            '${lifeline.name} went from Open to Paused',
        ]);
        expect(
          cloud.to('api.github.com').where((c) => c.method == 'GET'),
          hasLength(1),
          reason: 'open issues for a label are fetched once per sweep',
        );
        expect(
          cloud.to('api.github.com').where((c) => c.method == 'POST'),
          hasLength(3),
        );
      },
    );

    test('rejects non-positive maxConcurrentHosts', () {
      final log = RunLog(lines.add);
      expect(
        () => GrantWatchdog(
          http: cloud,
          store: store,
          issues: GitHubIssues(
            cloud,
            log,
            repository: 'radiofreelove/steadyish',
            token: 'gh-secret',
          ),
          log: log,
          plans: const {},
          now: () => now,
          maxConcurrentHosts: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('citations', () {
    late FakeCloud cloud;
    late FakeGitHub github;
    late StateStore store;

    setUp(() async {
      cloud = await FakeCloud.start();
      github = FakeGitHub(cloud);
      store = StateStore(
        D1Client(cloud, repo.site.cloudflare, token: 't'),
        now: () => _monday,
      );
    });

    Future<void> check() => CitationWatch(
      crossref: CrossrefCheck(cloud, sleep: (_) async {}),
      store: store,
      issues: GitHubIssues(
        cloud,
        RunLog((_) {}),
        repository: 'radiofreelove/steadyish',
        token: 'gh-secret',
      ),
    ).check(resets: repo.seed.resets, cardsSince: '2027-01-12');

    test(
      'a retracted card comes down, a retracted reset gets an issue',
      () async {
        await store.saveCard(
          id: 'card-1',
          editionDate: '2027-01-15',
          card: {
            'id': 'card-1',
            'primary_source': {'url': 'https://doi.org/10.1002/pon.70001'},
          },
          audit: const {},
          status: ItemStatus.active,
        );
        final cited = repo.seed.resets.first.citationUrl;
        cloud.on('api.crossref.org', (call) {
          final bad =
              call.url.path.endsWith('pon.70001') ||
              call.url.path.endsWith(doiIn(cited)!);
          return jsonReply({
            'message': {
              if (bad)
                'updated-by': [
                  {'type': 'retraction'},
                ],
            },
          });
        });
        await check();
        expect(await store.retiredIds(), ['card-1']);
        final sharing = repo.seed.resets.where((r) => r.citationUrl == cited);
        expect(github.titled('retraction'), [
          'Retracted study: card card-1 came down',
          for (final r in sharing)
            'Retracted study: reset ${r.id} needs a new citation',
        ]);
        expect(
          cloud.to('api.crossref.org').map((c) => c.url.path).toSet(),
          hasLength(cloud.to('api.crossref.org').length),
          reason: 'each study is looked up once',
        );
      },
    );

    test('an outage changes nothing', () async {
      cloud.on('api.crossref.org', (_) => jsonReply(null, status: 503));
      await check();
      expect(await store.retiredIds(), isEmpty);
      expect(github.issues, isEmpty);
    });
  });
}
